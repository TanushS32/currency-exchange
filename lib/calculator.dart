/// The GST/pricing rules, kept identical to the desktop app
/// (static/app.js: computeCnGst / computeGrandForCn / solveCnTotalForGrand,
/// app.py: compute_cn_gst). Dart's double.round() rounds .5 up for positive
/// numbers, same as JavaScript's Math.round.
library;

const double cnLimit = 1000000;

double computeCnGst(double cnTotal) {
  // Nothing exchanged, no GST (an empty quote used to show ₹45).
  if (cnTotal.isNaN || !cnTotal.isFinite || cnTotal <= 0) return 0;

  if (cnTotal <= 25000) {
    return 45;
  }
  if (cnTotal <= 100000) {
    return 45 + (cnTotal - 25000) * 0.0018;
  }
  return 45 + (100000 - 25000) * 0.0018 + (cnTotal - 100000) * 0.0009;
}

double computeGrandForCn(double cnTotal, double service, String dealType, {bool noCharges = false}) {
  if (noCharges) return cnTotal;

  final cnGST = computeCnGst(cnTotal);
  final serviceGST = service * 0.18;
  final chargesRounded = (cnGST + service + serviceGST).round();
  return dealType == 'purchase' ? cnTotal - chargesRounded : cnTotal + chargesRounded;
}

double solveCnTotalForGrand(double targetGrand, double service, String dealType, {bool noCharges = false}) {
  if (targetGrand.isNaN || !targetGrand.isFinite || targetGrand <= 0) return 0;

  if (noCharges) return targetGrand;

  final minGrand = computeGrandForCn(0, service, dealType);
  if (dealType == 'sale' && targetGrand <= minGrand) return 0;

  double low = 0;
  double high = targetGrand > 1 ? targetGrand : 1;

  // computeGrandForCn increases with cnTotal for both deal types (charges
  // grow far slower than cnTotal), so a plain bisection finds it.
  for (int guard = 0; computeGrandForCn(high, service, dealType) < targetGrand && guard < 60; guard += 1) {
    high *= 2;
  }

  for (int i = 0; i < 50; i += 1) {
    final mid = (low + high) / 2;
    if (computeGrandForCn(mid, service, dealType) >= targetGrand) {
      high = mid;
    } else {
      low = mid;
    }
  }

  return high;
}

class QuoteTotals {
  final double cnTotal;
  final double cnGST;
  final double service;
  final double serviceGST;
  final int chargesRounded;
  final double grand;
  final bool overLimit;

  const QuoteTotals({
    required this.cnTotal,
    required this.cnGST,
    required this.service,
    required this.serviceGST,
    required this.chargesRounded,
    required this.grand,
    required this.overLimit,
  });

  static const empty = QuoteTotals(
    cnTotal: 0,
    cnGST: 0,
    service: 0,
    serviceGST: 0,
    chargesRounded: 0,
    grand: 0,
    overLimit: false,
  );

  /// Charges are shown (banner, GST rows) whenever any were applied.
  bool get hasCharges => chargesRounded != 0 || cnGST > 0;
}

QuoteTotals computeTotals({
  required double cnTotal,
  required double service,
  required String dealType,
  bool noCharges = false,
}) {
  // The ₹10 lakh cap is for the charges table; with no charges there is no cap.
  if (noCharges) {
    return QuoteTotals(
      cnTotal: cnTotal,
      cnGST: 0,
      service: 0,
      serviceGST: 0,
      chargesRounded: 0,
      grand: cnTotal,
      overLimit: false,
    );
  }

  if (cnTotal > cnLimit) {
    return QuoteTotals(
      cnTotal: cnTotal,
      cnGST: 0,
      service: service,
      serviceGST: 0,
      chargesRounded: 0,
      grand: 0,
      overLimit: true,
    );
  }

  final cnGST = computeCnGst(cnTotal);
  final serviceGST = service * 0.18;
  final chargesRounded = (cnGST + service + serviceGST).round();
  final grand = dealType == 'purchase' ? cnTotal - chargesRounded : cnTotal + chargesRounded;

  return QuoteTotals(
    cnTotal: cnTotal,
    cnGST: cnGST,
    service: service,
    serviceGST: serviceGST,
    chargesRounded: chargesRounded,
    grand: grand,
    overLimit: false,
  );
}
