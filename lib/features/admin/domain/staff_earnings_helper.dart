// Gene - Dec, 25, 2026: practitioner commission, tips, and payout calculator for My Day workspace
import '../../../models/booking.dart';
import '../../../models/business_staff.dart';

class StaffEarningsSummary {
  final int completedCount;
  final int upcomingCount;
  final double completedRevenue;
  final double upcomingRevenue;
  final double commissionRate;
  final double earnedCommission;
  final double projectedCommission;
  final double tipsTotal;

  const StaffEarningsSummary({
    required this.completedCount,
    required this.upcomingCount,
    required this.completedRevenue,
    required this.upcomingRevenue,
    required this.commissionRate,
    required this.earnedCommission,
    required this.projectedCommission,
    required this.tipsTotal,
  });

  double get totalPayout =>
      double.parse((earnedCommission + tipsTotal).toStringAsFixed(2));
}

class StaffEarningsHelper {
  StaffEarningsHelper._();

  static StaffEarningsSummary summarize({
    required BusinessStaff staff,
    required List<Booking> bookings,
  }) {
    final rate = staff.commissionRate.clamp(0.0, 100.0);
    int completedCount = 0;
    int upcomingCount = 0;
    double completedRev = 0.0;
    double upcomingRev = 0.0;
    double tips = 0.0;

    for (final b in bookings) {
      if (b.staffId != staff.id) continue;
      if (b.status == 'cancelled' ||
          b.status == 'rejected' ||
          b.status == 'no_show') {
        continue;
      }
      if (b.status == 'completed') {
        completedCount++;
        completedRev += b.totalPrice;
        tips += b.tipAmount;
      } else {
        upcomingCount++;
        upcomingRev += b.totalPrice;
      }
    }

    final earnedComm = double.parse(
      (completedRev * (rate / 100.0)).toStringAsFixed(2),
    );
    final projectedComm = double.parse(
      (upcomingRev * (rate / 100.0)).toStringAsFixed(2),
    );

    return StaffEarningsSummary(
      completedCount: completedCount,
      upcomingCount: upcomingCount,
      completedRevenue: double.parse(completedRev.toStringAsFixed(2)),
      upcomingRevenue: double.parse(upcomingRev.toStringAsFixed(2)),
      commissionRate: rate,
      earnedCommission: earnedComm,
      projectedCommission: projectedComm,
      tipsTotal: double.parse(tips.toStringAsFixed(2)),
    );
  }
}
