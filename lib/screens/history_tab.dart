import 'dart:async';

import 'package:flutter/material.dart';

import '../database.dart';
import '../models.dart';
import '../quote_controller.dart';
import '../theme.dart';
import '../utils.dart';

class HistoryTab extends StatefulWidget {
  final QuoteController controller;
  final ValueChanged<Exchange> onLoad;

  const HistoryTab({super.key, required this.controller, required this.onLoad});

  @override
  State<HistoryTab> createState() => HistoryTabState();
}

class HistoryTabState extends State<HistoryTab> {
  static const _pageSize = 50;

  List<Exchange> _history = [];
  bool _loading = true;
  String? _error;
  int _limit = _pageSize;
  final TextEditingController _search = TextEditingController();
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    refresh();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> refresh() async {
    if (!mounted) return;
    setState(() {
      _loading = _history.isEmpty;
      _error = null;
    });
    try {
      final history = await AppDatabase.instance.loadHistory(limit: _limit, query: _search.text);
      if (!mounted) return;
      setState(() {
        _history = history;
        _loading = false;
      });
    } catch (e) {
      // used to leave the spinner running forever
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'History could not be loaded.';
      });
    }
  }

  void _onSearchChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      _limit = _pageSize;
      refresh();
    });
  }

  Future<void> _delete(Exchange exchange) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete quote #${exchange.id}?'),
        content: const Text("This can't be undone."),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await AppDatabase.instance.deleteExchange(exchange.id!);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not delete the quote.')));
      }
    }
    refresh();
  }

  @override
  Widget build(BuildContext context) {
    final searching = _search.text.trim().isNotEmpty;
    final Widget body;
    if (_loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_error != null) {
      body = Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(_error!, style: const TextStyle(color: AppColors.danger)),
          TextButton(onPressed: refresh, child: const Text('Try again')),
        ]),
      );
    } else if (_history.isEmpty) {
      body = Center(
        child: Text(searching ? 'No quotes match that search.' : 'No history yet',
            style: const TextStyle(color: AppColors.muted)),
      );
    } else {
      final more = _history.length >= _limit;
      body = RefreshIndicator(
        onRefresh: refresh,
        child: ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          itemCount: _history.length + (more ? 1 : 0),
          itemBuilder: (context, index) {
            if (index == _history.length) {
              return OutlinedButton(
                onPressed: () {
                  _limit += _pageSize;
                  refresh();
                },
                child: const Text('Show more'),
              );
            }
            return _HistoryCard(
              exchange: _history[index],
              onLoad: () => widget.onLoad(_history[index]),
              onDelete: () => _delete(_history[index]),
            );
          },
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('History')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              controller: _search,
              onChanged: _onSearchChanged,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Search currency, amount, quote no., sale/purchase',
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
                suffixIcon: searching
                    ? IconButton(
                        tooltip: 'Clear search',
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () {
                          _search.clear();
                          _onSearchChanged('');
                        },
                      )
                    : null,
              ),
            ),
          ),
          Expanded(child: body),
        ],
      ),
    );
  }
}

class _HistoryCard extends StatelessWidget {
  final Exchange exchange;
  final VoidCallback onLoad;
  final VoidCallback onDelete;

  const _HistoryCard({required this.exchange, required this.onLoad, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('₹${formatMoney(exchange.grandTotal)}',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: exchange.dealType == 'purchase' ? const Color(0xFFFFF7ED) : const Color(0xFFECFDF3),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  exchange.dealType.toUpperCase(),
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                    color: exchange.dealType == 'purchase' ? const Color(0xFF9A3412) : AppColors.receiptTotalText,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            [
              if (exchange.id != null) '#${exchange.id}',
              formatDateTime(exchange.createdAt),
              if (exchange.noCharges) 'No charges',
            ].join(' · '),
            style: const TextStyle(fontSize: 12, color: AppColors.muted),
          ),
          if (exchange.items.isNotEmpty) ...[
            const SizedBox(height: 10),
            ...exchange.items.map((item) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: Text(item.name.isEmpty ? '—' : item.name,
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                      ),
                      Expanded(
                        flex: 3,
                        child: Text('${formatQtyGrouped(item.qty)} × ${formatQty(item.rate)}',
                            style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                      ),
                      Expanded(
                        flex: 2,
                        child: Text('₹${formatMoney(item.amount)}',
                            textAlign: TextAlign.right, style: const TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                )),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              TextButton.icon(
                onPressed: onLoad,
                icon: const Icon(Icons.replay_rounded, size: 16),
                label: const Text('Reuse'),
                style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 32)),
              ),
              const SizedBox(width: 16),
              TextButton.icon(
                onPressed: onDelete,
                icon: const Icon(Icons.delete_outline_rounded, size: 16, color: AppColors.danger),
                label: const Text('Delete', style: TextStyle(color: AppColors.danger)),
                style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 32)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
