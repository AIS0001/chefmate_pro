import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/reports_service.dart';
import '../services/storage_service.dart';
import '../utils/setup_date_utils.dart';

const Color _dBg     = Color(0xFFF5F6FA);
const Color _dBorder = Color(0xFFE8EAED);
const Color _dText   = Color(0xFF1A202C);
const Color _dSub    = Color(0xFF718096);
const Color _dOrange = Color(0xFFFF8008);
const Color _dGreen  = Color(0xFF38A169);
const Color _dBlue   = Color(0xFF1890FF);
const Color _dRed    = Color(0xFFE53E3E);
const Color _dPurple = Color(0xFF722ED1);
const String _dCurr  = '฿';

class AccountDashboardScreen extends StatefulWidget {
  const AccountDashboardScreen({super.key});
  @override
  State<AccountDashboardScreen> createState() => _AccountDashboardState();
}

class _AccountDashboardState extends State<AccountDashboardScreen> {
  Map<String, dynamic>? _metrics;
  List<Map<String, dynamic>> _trend = [];
  Map<String, dynamic>? _foodLiquor;
  bool _loading = true;
  String _shopName   = 'NightPulse';
  String _setupDate  = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final prefs = await SharedPreferences.getInstance();
    final results = await Future.wait([
      ReportsService.instance.fetchDashboardMetrics(),
      ReportsService.instance.fetchDailySalesTrend(),
      ReportsService.instance.fetchFoodLiquorSale(),
    ]);
    if (!mounted) return;
    final date = await getNextSetupDate();
    if (!mounted) return;
    setState(() {
      _shopName   = prefs.getString('shop_name') ?? 'NightPulse';
      _setupDate  = date;
      _metrics    = results[0] as Map<String, dynamic>?;
      _trend      = results[1] as List<Map<String, dynamic>>;
      _foodLiquor = results[2] as Map<String, dynamic>?;
      _loading    = false;
    });
  }

  double _val(String key) =>
      double.tryParse(_metrics?[key]?.toString() ?? '0') ?? 0;

  int _ival(String key) =>
      int.tryParse(_metrics?[key]?.toString() ?? '0') ?? 0;

  // ── Logout ────────────────────────────────────────────────────────────

  Future<void> _handleLogout() async {
    final confirmed = await _showLogoutDialog();
    if (!confirmed || !mounted) return;
    await StorageService.instance.logout();
    if (!mounted) return;
    Navigator.pushReplacementNamed(context, '/login');
  }

  Future<bool> _showLogoutDialog() async {
    return await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(children: [
          Icon(Icons.logout_rounded, color: _dRed, size: 20),
          SizedBox(width: 8),
          Text('Logout', style: TextStyle(color: _dText, fontWeight: FontWeight.w700)),
        ]),
        content: const Text(
          'Are you sure you want to logout?',
          style: TextStyle(color: _dSub, fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel', style: TextStyle(color: _dSub)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: _dRed,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              elevation: 0,
            ),
            child: const Text('Logout', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    ) ?? false;
  }

  // ── Build ─────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
    ));
    return Scaffold(
      backgroundColor: _dBg,
      body: RefreshIndicator(
        color: _dOrange,
        onRefresh: _load,
        child: _loading
            ? _buildSkeleton()
            : CustomScrollView(
                slivers: [
                  _buildAppBar(),
                  SliverPadding(
                    padding: const EdgeInsets.all(16),
                    sliver: SliverList(
                      delegate: SliverChildListDelegate([
                        _buildStatGrid(),
                        const SizedBox(height: 16),
                        _buildTrendCard(),
                        const SizedBox(height: 16),
                        if (_foodLiquor != null) ...[
                          _buildFoodLiquorCard(),
                          const SizedBox(height: 16),
                        ],
                        _buildReportLinks(),
                        const SizedBox(height: 24),
                      ]),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildSkeleton() => const Center(
        child: CircularProgressIndicator(color: _dOrange),
      );

  // ── App Bar ───────────────────────────────────────────────────────────
  Widget _buildAppBar() => SliverAppBar(
        expandedHeight: 120,
        pinned: true,
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        automaticallyImplyLeading: false,
        actions: [
          PopupMenuButton<String>(
            icon: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: _dOrange.withValues(alpha: 0.10),
                shape: BoxShape.circle,
                border: Border.all(color: _dOrange.withValues(alpha: 0.30)),
              ),
              child: const Icon(Icons.person_rounded, color: _dOrange, size: 18),
            ),
            offset: const Offset(0, 44),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            onSelected: (val) {
              if (val == 'password') {
                Navigator.pushNamed(context, '/profile/edit');
              } else if (val == 'logout') {
                _handleLogout();
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem<String>(
                value: 'password',
                child: Row(children: [
                  Icon(Icons.lock_outline_rounded, size: 18, color: _dOrange),
                  SizedBox(width: 10),
                  Text('Change Password',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                ]),
              ),
              const PopupMenuDivider(),
              const PopupMenuItem<String>(
                value: 'logout',
                child: Row(children: [
                  Icon(Icons.logout_rounded, size: 18, color: _dRed),
                  SizedBox(width: 10),
                  Text('Logout',
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: _dRed)),
                ]),
              ),
            ],
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: _dOrange),
            onPressed: _load,
          ),
        ],
        flexibleSpace: FlexibleSpaceBar(
          background: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Colors.white, Color(0xFFFFF8F0)],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 50, 20, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Row(
                      children: [
                        Text(_shopName,
                            style: const TextStyle(
                                color: _dSub, fontSize: 12, fontWeight: FontWeight.w500)),
                        if (_setupDate.isNotEmpty) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: _dOrange.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: _dOrange.withValues(alpha: 0.35)),
                            ),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              const Icon(Icons.calendar_today_rounded,
                                  size: 10, color: _dOrange),
                              const SizedBox(width: 4),
                              Text(_setupDate,
                                  style: const TextStyle(
                                      color: _dOrange,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700)),
                            ]),
                          ),
                        ],
                      ],
                    ),
                    const Text('Account Dashboard',
                        style: TextStyle(
                            color: _dText, fontSize: 22, fontWeight: FontWeight.w800)),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

  // ── Stat Grid ─────────────────────────────────────────────────────────
  Widget _buildStatGrid() {
    final avgOrder = _ival('totalOrders') > 0
        ? _val('todaySales') / _ival('totalOrders')
        : 0.0;

    final stats = [
      _StatData("Today's Sales", _val('todaySales'), _dGreen, Icons.trending_up_rounded, isCurr: true),
      _StatData("Total Orders", _ival('totalOrders').toDouble(), _dBlue, Icons.receipt_long_rounded),
      _StatData("Avg Order", avgOrder, _dOrange, Icons.analytics_rounded, isCurr: true),
      _StatData("Yesterday", _val('yesterdaySales'), _dPurple, Icons.history_rounded, isCurr: true),
      _StatData("Discount", _val('todayDiscount'), _dRed, Icons.discount_outlined, isCurr: true),
      _StatData("Entertainment", _val('entertainmentTotal'), Color(0xFFFF7A45), Icons.nightlife_rounded, isCurr: true),
      _StatData("Cancelled", _ival('cancelledBills').toDouble(), _dRed, Icons.cancel_outlined),
      _StatData("Monthly Sales", _val('todaySales'), _dTeal, Icons.calendar_month_rounded, isCurr: true),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Overview',
            style: TextStyle(color: _dText, fontSize: 16, fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: 2.0,
          ),
          itemCount: stats.length,
          itemBuilder: (_, i) => _buildStatCard(stats[i]),
        ),
      ],
    );
  }

  Widget _buildStatCard(_StatData s) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              Colors.white,
              s.color.withValues(alpha: 0.05),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: s.color.withValues(alpha: 0.15)),
          boxShadow: [
            BoxShadow(
              color: s.color.withValues(alpha: 0.08),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [s.color.withValues(alpha: 0.2), s.color.withValues(alpha: 0.08)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(s.icon, color: s.color, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(s.label,
                    style: TextStyle(color: _dSub, fontSize: 10, fontWeight: FontWeight.w600),
                    overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text(
                  s.isCurr
                      ? '$_dCurr ${s.value.toStringAsFixed(0)}'
                      : s.value.toStringAsFixed(0),
                  style: TextStyle(
                      color: s.color, fontSize: 16, fontWeight: FontWeight.w800),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ]),
      );

  // ── 7-Day Trend Chart ─────────────────────────────────────────────────
  Widget _buildTrendCard() {
    final values  = _trend.map((d) => double.tryParse(d['sales']?.toString() ?? '0') ?? 0).toList();
    final labels  = _trend.map((d) => d['day']?.toString() ?? '').toList();
    final maxVal  = values.isEmpty ? 1.0 : values.reduce((a, b) => a > b ? a : b).clamp(1.0, double.infinity);
    final totalSales = values.fold(0.0, (a, b) => a + b);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Colors.white, Color(0xFFFFF9F0)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _dOrange.withValues(alpha: 0.15)),
        boxShadow: [
          BoxShadow(
            color: _dOrange.withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          const Text('7-Day Sales Trend',
              style: TextStyle(color: _dText, fontSize: 15, fontWeight: FontWeight.w800)),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: _dOrange.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: _dOrange.withValues(alpha: 0.2)),
            ),
            child: Text('$_dCurr ${totalSales.toStringAsFixed(0)}',
                style: const TextStyle(color: _dOrange, fontSize: 13, fontWeight: FontWeight.w700)),
          ),
        ]),
        const SizedBox(height: 4),
        const Text('Daily revenue for the past 7 days',
            style: TextStyle(color: _dSub, fontSize: 11)),
        const SizedBox(height: 16),
        if (_trend.isEmpty)
          const Center(child: Padding(
            padding: EdgeInsets.all(24),
            child: Text('No sales data', style: TextStyle(color: _dSub)),
          ))
        else
          SizedBox(
            height: 130,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: List.generate(values.length, (i) {
                final ratio = values[i] / maxVal;
                final isMax = values[i] == maxVal;
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        if (values[i] > 0)
                          Tooltip(
                            message: '$_dCurr ${values[i].toStringAsFixed(0)}',
                            child: Container(
                              height: (100 * ratio).clamp(4.0, 100.0),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: isMax
                                      ? [_dOrange, Color(0xFFFFA500)]
                                      : [_dOrange.withValues(alpha: 0.7), _dOrange.withValues(alpha: 0.4)],
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                ),
                                borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                                boxShadow: [
                                  BoxShadow(
                                    color: _dOrange.withValues(alpha: 0.2),
                                    blurRadius: 6,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                            ),
                          )
                        else
                          Container(
                            height: 4,
                            decoration: BoxDecoration(
                              color: _dBorder,
                              borderRadius: const BorderRadius.vertical(top: Radius.circular(5)),
                            ),
                          ),
                        const SizedBox(height: 6),
                        Text(labels[i],
                            style: TextStyle(
                                fontSize: 9,
                                color: isMax ? _dOrange : _dSub,
                                fontWeight: isMax ? FontWeight.w700 : FontWeight.w400)),
                      ],
                    ),
                  ),
                );
              }),
            ),
          ),
      ]),
    );
  }

  // ── Food / Liquor Breakdown ───────────────────────────────────────────
  Widget _buildFoodLiquorCard() {
    final fl = _foodLiquor!;
    final food   = double.tryParse(fl['total_food_sale']?.toString() ?? '0') ?? 0;
    final bar    = double.tryParse(fl['total_bar_sale']?.toString() ?? fl['total_drink_sale']?.toString() ?? '0') ?? 0;
    final shisha = double.tryParse(fl['total_shisha_sale']?.toString() ?? '0') ?? 0;
    final total  = food + bar + shisha;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Colors.white, Color(0xFFFAF7F2)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _dPurple.withValues(alpha: 0.15)),
        boxShadow: [
          BoxShadow(
            color: _dPurple.withValues(alpha: 0.06),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text("Today's Category Breakdown",
            style: TextStyle(color: _dText, fontSize: 15, fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        _breakdownRow('Food', food, total, _dGreen, Icons.restaurant_rounded),
        const SizedBox(height: 10),
        _breakdownRow('Bar / Drinks', bar, total, _dBlue, Icons.local_bar_rounded),
        const SizedBox(height: 10),
        _breakdownRow('Shisha', shisha, total, _dPurple, Icons.smoking_rooms_rounded),
      ]),
    );
  }

  Widget _breakdownRow(String label, double val, double total, Color color, IconData icon) {
    final pct = total > 0 ? val / total : 0.0;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.1)),
      ),
      child: Row(children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: color, size: 14),
        ),
        const SizedBox(width: 8),
        SizedBox(width: 85, child: Text(label, style: TextStyle(color: _dText, fontSize: 12, fontWeight: FontWeight.w600))),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: pct,
              backgroundColor: color.withValues(alpha: 0.1),
              valueColor: AlwaysStoppedAnimation(color),
              minHeight: 7,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Text('$_dCurr ${val.toStringAsFixed(0)}',
            style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w700)),
      ]),
    );
  }

  // ── Quick Report Links ────────────────────────────────────────────────
  Widget _buildReportLinks() {
    final links = [
      _LinkData('Bill History', Icons.receipt_long_rounded, _dBlue, '/reports/billhistory'),
      _LinkData('Day Close', Icons.lock_clock_rounded, _dGreen, '/reports/dayclose'),
      _LinkData('Kyotee\nCommission', Icons.percent_rounded, _dOrange, '/reports/kyotee'),
      _LinkData('Item Wise\nSummary', Icons.inventory_2_rounded, _dPurple, '/reports/itemwise'),
      _LinkData('Sales\nReports', Icons.bar_chart_rounded, _dRed, '/reports/sales'),
      _LinkData('POS', Icons.point_of_sale_rounded, _dTeal, '/sale/pos-ant'),
      _LinkData('Manage\nItems', Icons.category_rounded, _dOrange, '/inventory/items'),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Quick Links',
            style: TextStyle(color: _dText, fontSize: 16, fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: 0.95,
          ),
          itemCount: links.length,
          itemBuilder: (_, i) => _buildLinkCard(links[i]),
        ),
      ],
    );
  }

  Widget _buildLinkCard(_LinkData l) => GestureDetector(
        onTap: () => Navigator.pushNamed(context, l.route),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                Colors.white,
                l.color.withValues(alpha: 0.06),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: l.color.withValues(alpha: 0.15)),
            boxShadow: [
              BoxShadow(
                color: l.color.withValues(alpha: 0.08),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [l.color.withValues(alpha: 0.2), l.color.withValues(alpha: 0.08)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(l.icon, color: l.color, size: 22),
              ),
              const SizedBox(height: 8),
              Text(l.label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      color: _dText, fontSize: 11, fontWeight: FontWeight.w700),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
      );

}

// ── Data classes ──────────────────────────────────────────────────────────
const Color _dTeal = Color(0xFF13C2C2);

class _StatData {
  final String label;
  final double value;
  final Color color;
  final IconData icon;
  final bool isCurr;
  const _StatData(this.label, this.value, this.color, this.icon, {this.isCurr = false});
}

class _LinkData {
  final String label;
  final IconData icon;
  final Color color;
  final String route;
  const _LinkData(this.label, this.icon, this.color, this.route);
}
