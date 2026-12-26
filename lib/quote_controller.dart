import 'dart:convert';

import 'package:flutter/material.dart';

import 'calculator.dart';
import 'models.dart';
import 'utils.dart';

class LineRowControllers {
  final TextEditingController name;
  final TextEditingController qty;
  final TextEditingController rate;

  /// qty/rate are nullable: null means "no real value yet" so the field
  /// starts empty and shows its hint text, matching how the currency field
  /// shows "USD" as a hint rather than a real pre-filled value. Passing an
  /// actual number (e.g. when reusing a saved quote) fills in a real value.
  LineRowControllers({String name = '', double? qty, double? rate})
      : name = TextEditingController(text: name),
        qty = TextEditingController(text: qty == null ? '' : formatQty(qty)),
        rate = TextEditingController(text: rate == null ? '' : formatQty(rate));

  double get qtyValue => parseAmount(qty.text);
  double get rateValue => parseAmount(rate.text);
  double get amount => qtyValue * rateValue;
  bool get isBlank => name.text.trim().isEmpty && amount == 0;

  void dispose() {
    name.dispose();
    qty.dispose();
    rate.dispose();
  }
}

class QuoteController extends ChangeNotifier {
  final List<LineRowControllers> rows = [];
  final TextEditingController serviceCtrl = TextEditingController();
  final TextEditingController grandCtrl = TextEditingController(text: '0');
  String dealType = 'sale';
  bool noCharges = false;
  bool isEditingGrand = false;
  bool _reverseUpdate = false;
  String _grandAtEditStart = '';

  /// What was saved last (and its id), so Save then Preview & Share — or
  /// opening the preview twice — doesn't store the same quote again.
  String? _lastSavedSignature;
  int? lastSavedId;

  /// When multiple currency lines exist, editing "Total Payable" needs to
  /// know which line should absorb the difference. Null means "none picked
  /// yet" (editing is disabled) unless there's exactly one row, in which
  /// case that row is used implicitly.
  int? selectedRowIndex;

  QuoteTotals totals = QuoteTotals.empty;

  QuoteController() {
    serviceCtrl.addListener(recalculate);
    addRow();
  }

  void addRow({String name = '', double? qty, double? rate}) {
    final row = LineRowControllers(name: name, qty: qty, rate: rate);
    row.name.addListener(recalculate);
    row.qty.addListener(recalculate);
    row.rate.addListener(recalculate);
    rows.add(row);
    // Once a second line shows up, default selection to the line that was
    // just added — that's the one most likely being filled in next.
    if (rows.length > 1) {
      selectedRowIndex = rows.length - 1;
    }
    recalculate();
  }

  /// Text fields may still be attached to a row's controllers during the
  /// frame that removes them, so they are disposed after that frame.
  void _retire(LineRowControllers row) {
    row.name.removeListener(recalculate);
    row.qty.removeListener(recalculate);
    row.rate.removeListener(recalculate);
    try {
      WidgetsBinding.instance.addPostFrameCallback((_) => row.dispose());
    } catch (_) {
      row.dispose(); // no Flutter binding (plain unit tests)
    }
  }

  void _retireAll() {
    for (final r in rows) {
      _retire(r);
    }
    rows.clear();
  }

  void selectRow(int index) {
    selectedRowIndex = index;
    notifyListeners();
  }

  void removeRow(int index) {
    if (index < 0 || index >= rows.length) return;
    _retire(rows.removeAt(index));
    if (rows.isEmpty) {
      selectedRowIndex = null;
      addRow();
      return;
    }

    if (selectedRowIndex != null) {
      if (selectedRowIndex == index) {
        selectedRowIndex = null;
      } else if (selectedRowIndex! > index) {
        selectedRowIndex = selectedRowIndex! - 1;
      }
    }
    if (rows.length <= 1) selectedRowIndex = null;
    recalculate();
  }

  void setDealType(String type) {
    dealType = type == 'purchase' ? 'purchase' : 'sale';
    recalculate();
  }

  void setNoCharges(bool value) {
    noCharges = value;
    recalculate();
  }

  void beginGrandEdit() {
    if (isEditingGrand) return;
    isEditingGrand = true;
    _grandAtEditStart = grandCtrl.text;
  }

  void endGrandEdit() {
    if (!isEditingGrand) return;
    isEditingGrand = false;
    // Only work the qty out again if the total was actually changed —
    // tapping in and out used to nudge the qty by rounding.
    if (grandCtrl.text.trim() == _grandAtEditStart.trim()) {
      recalculate();
    } else {
      _calculateFromGrand();
    }
  }

  void _calculateFromGrand() {
    if (_reverseUpdate) return;

    final targetIndex = rows.length == 1 ? 0 : selectedRowIndex;
    if (targetIndex == null || targetIndex >= rows.length) {
      recalculate();
      return;
    }

    final rate = rows[targetIndex].rateValue;
    if (rate == 0) {
      recalculate();
      return;
    }

    // The GST/charges formula always applies to the combined CN total across
    // every line, never per-line — solveCnTotalForGrand already gives us
    // that combined total for the requested grand total. The other lines'
    // amounts are already "spent", so only the remainder is this line's job.
    double fixedAmount = 0;
    for (int i = 0; i < rows.length; i += 1) {
      if (i != targetIndex) fixedAmount += rows[i].amount;
    }

    final targetGrand = parseAmount(grandCtrl.text);
    final service = parseAmount(serviceCtrl.text);
    final cnTotal = solveCnTotalForGrand(targetGrand, service, dealType, noCharges: noCharges);
    final qty = (cnTotal - fixedAmount) / rate;

    _reverseUpdate = true;
    rows[targetIndex].qty.text = formatQty(qty.isFinite && qty > 0 ? qty : 0);
    _reverseUpdate = false;
    recalculate();
  }

  void recalculate() {
    final cnTotal = rows.fold<double>(0, (sum, r) => sum + r.amount);
    final service = parseAmount(serviceCtrl.text);

    totals = computeTotals(cnTotal: cnTotal, service: service, dealType: dealType, noCharges: noCharges);

    if (!isEditingGrand) {
      grandCtrl.text = totals.overLimit ? '' : formatMoneyPlain(totals.grand);
    }

    notifyListeners();
  }

  bool get grandEditable => rows.length == 1 || (selectedRowIndex != null && selectedRowIndex! < rows.length);

  /// Why the quote can't be saved/shared yet, or null when it can.
  String? get saveProblem {
    if (totals.overLimit) return 'CN value exceeds ₹10,00,000.';
    if (totals.cnTotal <= 0) return 'Enter a currency line with a qty and rate first.';
    return null;
  }

  void clear() {
    _retireAll();
    serviceCtrl.text = '';
    dealType = 'sale';
    noCharges = false;
    selectedRowIndex = null;
    addRow();
  }

  void loadExchange(Exchange exchange) {
    _retireAll();
    selectedRowIndex = null;

    if (exchange.items.isEmpty) {
      addRow();
    } else {
      for (final item in exchange.items) {
        addRow(name: item.name, qty: item.qty, rate: item.rate);
      }
    }

    selectedRowIndex = null;
    serviceCtrl.text = exchange.service == 0 ? '' : formatQty(exchange.service);
    dealType = exchange.dealType;
    noCharges = exchange.noCharges; // was always reset, so charges came back
    recalculate();
  }

  List<ExchangeItem> get _items => rows
      .where((r) => !r.isBlank) // blank lines aren't worth storing
      .map((r) => ExchangeItem(name: r.name.text.trim(), qty: r.qtyValue, rate: r.rateValue))
      .toList();

  Exchange buildExchangeForSave() {
    return Exchange(
      createdAt: DateTime.now(),
      dealType: dealType,
      noCharges: noCharges,
      cnTotal: totals.cnTotal,
      service: totals.service,
      gstExchange: totals.cnGST,
      gstService: totals.serviceGST,
      grandTotal: totals.grand,
      items: _items,
    );
  }

  String get _signature => jsonEncode({
        'd': dealType,
        'n': noCharges,
        's': totals.service,
        'i': [for (final i in _items) [i.name, i.qty, i.rate]],
      });

  /// True when exactly this quote was the last one saved.
  bool get isAlreadySaved => _lastSavedSignature == _signature;

  void markSaved(int id) {
    _lastSavedSignature = _signature;
    lastSavedId = id;
  }

  @override
  void dispose() {
    serviceCtrl.dispose();
    grandCtrl.dispose();
    for (final r in rows) {
      r.dispose();
    }
    super.dispose();
  }
}
