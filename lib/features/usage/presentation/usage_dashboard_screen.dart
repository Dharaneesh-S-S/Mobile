import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../models/usage_models.dart';
import '../providers/usage_providers.dart';
import '../services/app_categorizer.dart';
import '../services/native_usage_service.dart';
import 'app_usage_detail_sheet.dart';
import 'usage_limits_screen.dart';
import 'usage_permission_wrapper.dart';
import 'usage_reports_screen.dart';
import 'usage_web_view.dart';

/// UsageDashboardScreen renders ZenPulse on Web, and full live whole-device
/// Android UsageStatsManager census on mobile devices — always in Obsidian dark mode
/// with zero settings/theme toggles.
class UsageDashboardScreen extends ConsumerWidget {
  const UsageDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (kIsWeb) {
      return Theme(
        data: AppTheme.darkTheme,
        child: const Scaffold(
          backgroundColor: AppColors.canvasBase,
          body: SafeArea(
            child: ZenPulseUsageWebView(),
          ),
        ),
      );
    }

    return Theme(
      data: AppTheme.darkTheme,
      child: const UsagePermissionWrapper(
        child: _UsageDashboardContent(),
      ),
    );
  }
}

class _UsageDashboardContent extends ConsumerStatefulWidget {
  const _UsageDashboardContent();

  @override
  ConsumerState<_UsageDashboardContent> createState() =>
      _UsageDashboardContentState();
}

class _UsageDashboardContentState extends ConsumerState<_UsageDashboardContent>
    with WidgetsBindingObserver {
  final TextEditingController _searchController = TextEditingController();
  Timer? _liveTicker;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Periodically refresh live phone census every 15s while dashboard is open
    _liveTicker = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) {
        _refreshAll(silent: true);
      }
    });
  }

  @override
  void dispose() {
    _liveTicker?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _searchController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Auto-refresh immediately whenever user switches back from another phone app
    if (state == AppLifecycleState.resumed && mounted) {
      _refreshAll(silent: true);
    }
  }

  void _refreshAll({bool silent = false}) {
    ref.read(lastRefreshTimeProvider.notifier).state = DateTime.now();
    if (!silent) {
      ref.invalidate(periodCensusProvider);
      ref.invalidate(periodAppUsageListProvider);
      ref.invalidate(sevenDayTrendProvider);
      ref.invalidate(installedAppsCountProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final selectedDate = ref.watch(usageDateProvider);
    final timeframe = ref.watch(usageTimeframeProvider);
    final lastRefresh = ref.watch(lastRefreshTimeProvider);
    final censusAsync = ref.watch(periodCensusProvider);
    final census = censusAsync.valueOrNull;
    final periodDuration = ref.watch(periodTotalDurationProvider);
    final comparison = ref.watch(screenTimeComparisonProvider);
    final dailyAvg = ref.watch(dailyAverageUsageProvider);
    final streakAsync = ref.watch(usageStreakProvider);
    final categorySummaries = ref.watch(categorySummariesProvider);
    final appUsageListAsync = ref.watch(periodAppUsageListProvider);
    final searchQuery = ref.watch(usageAppSearchQueryProvider);
    final sortCriteria = ref.watch(usageAppSortProvider);
    final installedCountAsync = ref.watch(installedAppsCountProvider);

    final totalUnlocks = census?.totalUnlocks ?? 0;
    final totalLaunches = census?.totalLaunches ?? 0;
    final activeAppsCount = census?.activeAppsCount ?? 0;
    final installedCount =
        (census?.installedAppsCount ?? 0) > 0 ? census!.installedAppsCount : (installedCountAsync.valueOrNull ?? 0);

    return Scaffold(
      backgroundColor: AppColors.canvasBase,
      appBar: AppBar(
        backgroundColor: AppColors.canvasBase,
        title: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: AppColors.glowTealPrimary,
                borderRadius: BorderRadius.circular(11),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.glowTealPrimary.withOpacity(0.35),
                    blurRadius: 12,
                  ),
                ],
              ),
              child: const Icon(Icons.analytics_rounded, color: Color(0xFF030707), size: 20),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Phone Census',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textWhiteHeading,
                  ),
                ),
                Row(
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(
                        color: AppColors.glowTealPrimary,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                    const Text(
                      'LIVE DEVICE TRACKING',
                      style: TextStyle(
                        fontSize: 9,
                        letterSpacing: 0.9,
                        fontWeight: FontWeight.w700,
                        color: AppColors.glowTealPrimary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: AppColors.glowTealPrimary),
            tooltip: 'Sync Live Phone Census',
            onPressed: () => _refreshAll(),
          ),
          IconButton(
            icon: const Icon(Icons.insights_rounded, color: AppColors.textTealBody),
            tooltip: 'Reports & Heatmap',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const UsageReportsScreen()),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.timer_outlined, color: AppColors.textTealBody),
            tooltip: 'Limits & Focus',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const UsageLimitsScreen()),
              );
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        color: AppColors.glowTealPrimary,
        backgroundColor: AppColors.canvasSurface,
        onRefresh: () async {
          _refreshAll();
          await Future.delayed(const Duration(milliseconds: 500));
        },
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            // Top Controls: Day | Week | Month + Date Navigator
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                child: Column(
                  children: [
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<UsageTimeframe>(
                        segments: const [
                          ButtonSegment(value: UsageTimeframe.day, label: Text('Day')),
                          ButtonSegment(value: UsageTimeframe.week, label: Text('Week')),
                          ButtonSegment(value: UsageTimeframe.month, label: Text('Month')),
                        ],
                        selected: {timeframe},
                        onSelectionChanged: (set) {
                          ref.read(usageTimeframeProvider.notifier).state = set.first;
                        },
                      ),
                    ),
                    const SizedBox(height: 12),
                    _buildDateNavigator(selectedDate, timeframe, lastRefresh),
                  ],
                ),
              ),
            ),

            // Hero Screen Time Card
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
                child: Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: AppColors.canvasSurface,
                    borderRadius: BorderRadius.circular(26),
                    border: Border.all(color: AppColors.glassBorderGlow),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.glowTealPrimary.withOpacity(0.08),
                        blurRadius: 24,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            timeframe == UsageTimeframe.day
                                ? 'TOTAL MOBILE SCREEN TIME'
                                : (timeframe == UsageTimeframe.week
                                    ? 'WEEKLY SCREEN TIME'
                                    : 'MONTHLY SCREEN TIME'),
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.0,
                              color: AppColors.textAccentCyan,
                            ),
                          ),
                          streakAsync.when(
                            data: (streak) => streak > 0
                                ? Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: AppColors.glowTealPrimary.withOpacity(0.14),
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(color: AppColors.glassBorderGlow),
                                    ),
                                    child: Text(
                                      '$streak d streak',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: AppColors.glowTealPrimary,
                                      ),
                                    ),
                                  )
                                : const SizedBox(),
                            loading: () => const SizedBox(),
                            error: (_, __) => const SizedBox(),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            formatUsageDuration(periodDuration),
                            style: const TextStyle(
                              fontSize: 38,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textWhiteHeading,
                              letterSpacing: -0.8,
                            ),
                          ),
                          const SizedBox(width: 12),
                          if (timeframe == UsageTimeframe.day &&
                              comparison.yesterday.inSeconds > 0)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: comparison.isIncrease
                                    ? AppColors.accentRose.withOpacity(0.15)
                                    : AppColors.glowTealPrimary.withOpacity(0.15),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: comparison.isIncrease
                                      ? AppColors.accentRose.withOpacity(0.35)
                                      : AppColors.glowTealPrimary.withOpacity(0.35),
                                ),
                              ),
                              child: Text(
                                '${comparison.isIncrease ? '+' : '-'}${comparison.percentageChange.toStringAsFixed(0)}% vs yest',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: comparison.isIncrease
                                      ? AppColors.accentRose
                                      : AppColors.glowTealPrimary,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        timeframe == UsageTimeframe.day
                            ? 'Yesterday: ${formatUsageDuration(comparison.yesterday)}'
                            : 'Daily average: ${formatUsageDuration(dailyAvg)}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textTealBody,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // Whole-Phone Census Summary Tiles (Unlocks, App Launches, Apps Censused)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: _buildCensusTile(
                        label: 'Unlocks',
                        value: '$totalUnlocks',
                        icon: Icons.lock_open_rounded,
                        color: AppColors.accentAmber,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildCensusTile(
                        label: 'Launches',
                        value: '$totalLaunches',
                        icon: Icons.touch_app_rounded,
                        color: AppColors.accentTransfer,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildCensusTile(
                        label: 'Phone Apps',
                        value: installedCount > 0 ? '$activeAppsCount/$installedCount' : '$activeAppsCount',
                        icon: Icons.apps_rounded,
                        color: AppColors.glowTealPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // 24-Hour Activity Strip (Day mode)
            if (timeframe == UsageTimeframe.day && census != null)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                  child: _buildHourlyChartCard(census.hourly),
                ),
              ),

            // Category Breakdown
            if (categorySummaries.isNotEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.canvasSurface,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: AppColors.glassBorderFaint),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'CATEGORY BREAKDOWN',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.9,
                            color: AppColors.textAccentCyan,
                          ),
                        ),
                        const SizedBox(height: 12),
                        ...categorySummaries.take(5).map((cat) {
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Row(
                                      children: [
                                        Icon(
                                          AppCategorizer.getCategoryIcon(cat.categoryName),
                                          size: 15,
                                          color: cat.color,
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          '${cat.categoryName} (${cat.appCount})',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: AppColors.textWhiteHeading,
                                          ),
                                        ),
                                      ],
                                    ),
                                    Text(
                                      '${formatUsageDuration(cat.totalUsage)} · ${cat.percentage.toStringAsFixed(0)}%',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.textTealBody,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 5),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(4),
                                  child: LinearProgressIndicator(
                                    value: (cat.percentage / 100.0).clamp(0.0, 1.0),
                                    minHeight: 6,
                                    backgroundColor: AppColors.canvasElevated,
                                    valueColor: AlwaysStoppedAnimation<Color>(cat.color),
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                ),
              ),

            // Search & Sort Controls for Full Phone App Census
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'ALL MOBILE APPS CENSUS',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.9,
                            color: AppColors.textAccentCyan,
                          ),
                        ),
                        DropdownButton<AppSortCriteria>(
                          value: sortCriteria,
                          dropdownColor: AppColors.canvasSurface,
                          underline: const SizedBox(),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.glowTealPrimary,
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: AppSortCriteria.durationDesc,
                              child: Text('Sort: Usage Time'),
                            ),
                            DropdownMenuItem(
                              value: AppSortCriteria.launchesDesc,
                              child: Text('Sort: Launches'),
                            ),
                            DropdownMenuItem(
                              value: AppSortCriteria.nameAsc,
                              child: Text('Sort: Name'),
                            ),
                            DropdownMenuItem(
                              value: AppSortCriteria.categoryAsc,
                              child: Text('Sort: Category'),
                            ),
                          ],
                          onChanged: (val) {
                            if (val != null) {
                              ref.read(usageAppSortProvider.notifier).state = val;
                            }
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _searchController,
                      style: const TextStyle(color: AppColors.textWhiteHeading, fontSize: 13),
                      decoration: InputDecoration(
                        hintText: 'Search any app or package on your phone...',
                        prefixIcon: const Icon(Icons.search, size: 18, color: AppColors.textTealMuted),
                        suffixIcon: searchQuery.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.close, size: 18),
                                onPressed: () {
                                  _searchController.clear();
                                  ref.read(usageAppSearchQueryProvider.notifier).state = '';
                                },
                              )
                            : null,
                        isDense: true,
                      ),
                      onChanged: (val) =>
                          ref.read(usageAppSearchQueryProvider.notifier).state = val,
                    ),
                  ],
                ),
              ),
            ),

            // Per-App Census List
            appUsageListAsync.when(
              data: (items) {
                var filtered = items.where((item) {
                  if (searchQuery.trim().isEmpty) return true;
                  final q = searchQuery.trim().toLowerCase();
                  return item.appName.toLowerCase().contains(q) ||
                      item.packageName.toLowerCase().contains(q) ||
                      item.category.toLowerCase().contains(q);
                }).toList();

                switch (sortCriteria) {
                  case AppSortCriteria.durationDesc:
                    filtered.sort((a, b) => b.usage.compareTo(a.usage));
                    break;
                  case AppSortCriteria.launchesDesc:
                    filtered.sort((a, b) => (b.launchCount ?? 0).compareTo(a.launchCount ?? 0));
                    break;
                  case AppSortCriteria.nameAsc:
                    filtered.sort((a, b) => a.appName.toLowerCase().compareTo(b.appName.toLowerCase()));
                    break;
                  case AppSortCriteria.categoryAsc:
                    filtered.sort((a, b) => a.category.compareTo(b.category));
                    break;
                }

                if (filtered.isEmpty) {
                  return const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.all(36),
                      child: Center(
                        child: Text(
                          'No matching phone usage recorded in this window yet.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppColors.textTealMuted, fontSize: 13),
                        ),
                      ),
                    ),
                  );
                }

                return SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final item = filtered[index];
                        final catColor = AppCategorizer.getCategoryColor(item.category);
                        return Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          decoration: BoxDecoration(
                            color: AppColors.canvasSurface,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: AppColors.glassBorderFaint),
                          ),
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                            leading: item.iconBytes != null
                                ? ClipRRect(
                                    borderRadius: BorderRadius.circular(12),
                                    child: Image.memory(
                                      item.iconBytes!,
                                      width: 44,
                                      height: 44,
                                      fit: BoxFit.cover,
                                    ),
                                  )
                                : Container(
                                    width: 44,
                                    height: 44,
                                    decoration: BoxDecoration(
                                      color: catColor.withOpacity(0.15),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Icon(
                                      AppCategorizer.getCategoryIcon(item.category),
                                      color: catColor,
                                    ),
                                  ),
                            title: Text(
                              item.appName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppColors.textWhiteHeading,
                                fontWeight: FontWeight.w700,
                                fontSize: 14,
                              ),
                            ),
                            subtitle: Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: Text(
                                '${item.category}${item.launchCount != null && item.launchCount! > 0 ? ' · ${item.launchCount} launches' : ''}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: AppColors.textTealBody,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                            trailing: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  formatUsageDuration(item.usage),
                                  style: const TextStyle(
                                    color: AppColors.glowTealPrimary,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 14,
                                  ),
                                ),
                                Text(
                                  '${item.percentage.toStringAsFixed(1)}%',
                                  style: const TextStyle(
                                    color: AppColors.textTealMuted,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                            onTap: () {
                              showModalBottomSheet(
                                context: context,
                                isScrollControlled: true,
                                backgroundColor: Colors.transparent,
                                builder: (_) => AppUsageDetailSheet(appItem: item),
                              );
                            },
                          ),
                        );
                      },
                      childCount: filtered.length,
                    ),
                  ),
                );
              },
              loading: () => const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.all(40),
                  child: Center(
                    child: CircularProgressIndicator(color: AppColors.glowTealPrimary),
                  ),
                ),
              ),
              error: (err, _) => SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Center(
                    child: Text(
                      'Error reading mobile usage census: $err',
                      style: const TextStyle(color: AppColors.accentRose),
                    ),
                  ),
                ),
              ),
            ),

            const SliverToBoxAdapter(child: SizedBox(height: 36)),
          ],
        ),
      ),
    );
  }

  Widget _buildCensusTile({
    required String label,
    required String value,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.canvasSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.glassBorderFaint),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Icon(icon, size: 16, color: color),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textWhiteHeading,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: AppColors.textTealBody,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHourlyChartCard(List<HourlyCensusBucket> hourly) {
    final maxSec = hourly.fold<int>(60, (acc, b) => b.seconds > acc ? b.seconds : acc);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.canvasSurface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.glassBorderFaint),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '24-HOUR PHONE ACTIVITY',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.9,
                  color: AppColors.textAccentCyan,
                ),
              ),
              Text(
                '00:00 - 23:00',
                style: TextStyle(fontSize: 10, color: AppColors.textTealMuted),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 76,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: hourly.map((b) {
                final ratio = (b.seconds / maxSec).clamp(0.0, 1.0);
                final barHeight = b.seconds > 0 ? (10.0 + ratio * 52.0) : 4.0;
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 1.5),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Container(
                          height: barHeight,
                          decoration: BoxDecoration(
                            color: b.seconds > 0
                                ? AppColors.glowTealPrimary
                                : AppColors.canvasElevated,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 6),
          const Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('12a', style: TextStyle(fontSize: 10, color: AppColors.textTealMuted)),
              Text('6a', style: TextStyle(fontSize: 10, color: AppColors.textTealMuted)),
              Text('12p', style: TextStyle(fontSize: 10, color: AppColors.textTealMuted)),
              Text('6p', style: TextStyle(fontSize: 10, color: AppColors.textTealMuted)),
              Text('11p', style: TextStyle(fontSize: 10, color: AppColors.textTealMuted)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDateNavigator(
      DateTime date, UsageTimeframe timeframe, DateTime lastRefresh) {
    String dateRangeLabel;

    if (timeframe == UsageTimeframe.day) {
      final now = DateTime.now();
      if (date.year == now.year && date.month == now.month && date.day == now.day) {
        dateRangeLabel = 'Today, ${DateFormat('MMM d').format(date)}';
      } else {
        dateRangeLabel = DateFormat('EEE, MMM d, yyyy').format(date);
      }
    } else if (timeframe == UsageTimeframe.week) {
      int weekday = date.weekday;
      final start = date.subtract(Duration(days: weekday - 1));
      final end = start.add(const Duration(days: 6));
      dateRangeLabel =
          '${DateFormat('MMM d').format(start)} - ${DateFormat('MMM d').format(end)}';
    } else {
      dateRangeLabel = DateFormat('MMMM yyyy').format(date);
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        IconButton(
          icon: const Icon(Icons.chevron_left, color: AppColors.textTealBody),
          tooltip: 'Previous Period',
          onPressed: () {
            DateTime newDate;
            if (timeframe == UsageTimeframe.day) {
              newDate = date.subtract(const Duration(days: 1));
            } else if (timeframe == UsageTimeframe.week) {
              newDate = date.subtract(const Duration(days: 7));
            } else {
              newDate = DateTime(date.year, date.month - 1, date.day);
            }
            ref.read(usageDateProvider.notifier).state = newDate;
          },
        ),
        InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () async {
            final picked = await showDatePicker(
              context: context,
              initialDate: date,
              firstDate: DateTime.now().subtract(const Duration(days: 180)),
              lastDate: DateTime.now(),
            );
            if (picked != null) {
              ref.read(usageDateProvider.notifier).state = picked;
            }
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Column(
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      dateRangeLabel,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: AppColors.textWhiteHeading,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(Icons.arrow_drop_down,
                        size: 18, color: AppColors.glowTealPrimary),
                  ],
                ),
                Text(
                  'Updated: ${DateFormat('h:mm:ss a').format(lastRefresh)}',
                  style: const TextStyle(fontSize: 10, color: AppColors.textTealMuted),
                ),
              ],
            ),
          ),
        ),
        IconButton(
          icon: const Icon(Icons.chevron_right, color: AppColors.textTealBody),
          tooltip: 'Next Period',
          onPressed: () {
            DateTime newDate;
            if (timeframe == UsageTimeframe.day) {
              newDate = date.add(const Duration(days: 1));
            } else if (timeframe == UsageTimeframe.week) {
              newDate = date.add(const Duration(days: 7));
            } else {
              newDate = DateTime(date.year, date.month + 1, date.day);
            }
            if (!newDate.isAfter(DateTime.now())) {
              ref.read(usageDateProvider.notifier).state = newDate;
            }
          },
        ),
      ],
    );
  }
}
