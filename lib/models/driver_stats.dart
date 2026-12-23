import 'json_utils.dart';

/// Earnings/home view-model composed from two endpoints:
/// `GET driver/dashboard/` (wallet + today + counts) and
/// `GET driver/performance-metrics/` (period performance + lifetime).
/// Build with [DriverStats.fromDashboard], then [withPerformance] to merge.
/// Money fields are display strings.
class DriverStats {
  // from dashboard
  final String driverName;
  final String codInHand;
  final String availableCredit;
  final String pendingEarnings;
  final double walletUsagePct;
  final bool isWalletWarning;
  final bool isWalletBlocked;
  final int todayTotal;
  final int todayCompleted;
  final int todayInProgress;
  final int todayPending;
  final int pendingCodCount;
  final int unreadNotifications;
  // from performance-metrics
  final String period;
  final int totalDeliveries;
  final int completedDeliveries;
  final int failedDeliveries;
  final double successRate;
  final double customerRating;
  final int ratingCount;
  final String earningsThisPeriod;
  final String pendingSettlementAmount;
  final String totalLifetimeEarnings;

  /// Finished jobs only, as the driver PWA counts them: [totalDeliveries] also
  /// holds jobs still open, which would drag the success rate down.
  int get finishedDeliveries => completedDeliveries + failedDeliveries;
  double get finishedSuccessRate =>
      finishedDeliveries == 0 ? 0.0 : completedDeliveries * 100 / finishedDeliveries;

  const DriverStats({
    this.driverName = '',
    this.codInHand = '0',
    this.availableCredit = '0',
    this.pendingEarnings = '0',
    this.walletUsagePct = 0.0,
    this.isWalletWarning = false,
    this.isWalletBlocked = false,
    this.todayTotal = 0,
    this.todayCompleted = 0,
    this.todayInProgress = 0,
    this.todayPending = 0,
    this.pendingCodCount = 0,
    this.unreadNotifications = 0,
    this.period = '',
    this.totalDeliveries = 0,
    this.completedDeliveries = 0,
    this.failedDeliveries = 0,
    this.successRate = 0.0,
    this.customerRating = 0.0,
    this.ratingCount = 0,
    this.earningsThisPeriod = '0',
    this.pendingSettlementAmount = '0',
    this.totalLifetimeEarnings = '0',
  });

  factory DriverStats.fromDashboard(Map<String, dynamic> j) {
    final wallet = jmap(j['wallet']);
    final today = jmap(j['today_stats']);
    final driver = jmap(j['driver']);
    return DriverStats(
      driverName: jstr(driver['driver_name']),
      codInHand: jmoney(wallet['cod_in_hand']),
      availableCredit: jmoney(wallet['available_credit']),
      pendingEarnings: jmoney(wallet['pending_earnings']),
      walletUsagePct: jdouble(wallet['wallet_usage_pct']),
      isWalletWarning: jbool(wallet['is_wallet_warning']),
      isWalletBlocked: jbool(wallet['is_wallet_blocked']),
      todayTotal: jint(today['total']),
      todayCompleted: jint(today['completed']),
      todayInProgress: jint(today['in_progress']),
      todayPending: jint(today['pending']),
      pendingCodCount: jint(j['pending_cod_count']),
      unreadNotifications: jint(j['unread_notifications']),
    );
  }

  /// Returns a copy with the performance-metrics fields filled, keeping all
  /// dashboard fields from `this`.
  DriverStats withPerformance(Map<String, dynamic> j) => DriverStats(
        driverName: driverName,
        codInHand: codInHand,
        availableCredit: availableCredit,
        pendingEarnings: pendingEarnings,
        walletUsagePct: walletUsagePct,
        isWalletWarning: isWalletWarning,
        isWalletBlocked: isWalletBlocked,
        todayTotal: todayTotal,
        todayCompleted: todayCompleted,
        todayInProgress: todayInProgress,
        todayPending: todayPending,
        pendingCodCount: pendingCodCount,
        unreadNotifications: unreadNotifications,
        period: jstr(j['period']),
        totalDeliveries: jint(j['total_deliveries']),
        completedDeliveries: jint(j['completed_deliveries']),
        failedDeliveries: jint(j['failed_deliveries']),
        successRate: jdouble(j['success_rate']),
        customerRating: jdouble(j['customer_rating']),
        ratingCount: jint(j['rating_count']),
        earningsThisPeriod: jmoney(j['earnings_this_period']),
        pendingSettlementAmount: jmoney(j['pending_settlement_amount']),
        totalLifetimeEarnings: jmoney(j['total_lifetime_earnings']),
      );
}
