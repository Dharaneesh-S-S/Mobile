import 'dart:convert';
import 'dart:io';

import 'package:app_usage/app_usage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class HourlyCensusBucket {
  final int hour;
  final int seconds;
  final int unlocks;

  const HourlyCensusBucket({
    required this.hour,
    required this.seconds,
    required this.unlocks,
  });

  int get minutes => (seconds / 60).round();
}

class NativeAppCensusItem {
  final String packageName;
  final String appName;
  final Duration usage;
  final int launchCount;
  final bool isSystemApp;
  final Uint8List? iconBytes;

  const NativeAppCensusItem({
    required this.packageName,
    required this.appName,
    required this.usage,
    required this.launchCount,
    required this.isSystemApp,
    this.iconBytes,
  });
}

class PhoneUsageCensus {
  final Duration totalUsage;
  final int totalUnlocks;
  final int totalLaunches;
  final int installedAppsCount;
  final int activeAppsCount;
  final List<NativeAppCensusItem> apps;
  final List<HourlyCensusBucket> hourly;
  final DateTime queriedAt;

  const PhoneUsageCensus({
    required this.totalUsage,
    required this.totalUnlocks,
    required this.totalLaunches,
    required this.installedAppsCount,
    required this.activeAppsCount,
    required this.apps,
    required this.hourly,
    required this.queriedAt,
  });

  static PhoneUsageCensus empty() {
    return PhoneUsageCensus(
      totalUsage: Duration.zero,
      totalUnlocks: 0,
      totalLaunches: 0,
      installedAppsCount: 0,
      activeAppsCount: 0,
      apps: const [],
      hourly: List.generate(
        24,
        (h) => HourlyCensusBucket(hour: h, seconds: 0, unlocks: 0),
      ),
      queriedAt: DateTime.now(),
    );
  }
}

/// Bridges directly to Android's native UsageStatsManager & UsageEvents
/// to provide a real-time, whole-device phone usage census.
class NativeUsageService {
  NativeUsageService._();
  static final NativeUsageService instance = NativeUsageService._();

  static const MethodChannel _channel = MethodChannel('com.personal.app.personal_hub/usage');

  // Cache decoded app icons across refreshes so list updates stay fast
  final Map<String, Uint8List> _iconCache = {};

  bool get _isAndroidNative => !kIsWeb && Platform.isAndroid;

  Future<bool> hasUsagePermission() async {
    if (!_isAndroidNative) return true;
    try {
      final granted = await _channel.invokeMethod<bool>('hasUsagePermission');
      return granted ?? false;
    } catch (e) {
      debugPrint('[NativeUsageService] hasUsagePermission error: $e');
      try {
        final now = DateTime.now();
        await AppUsage().getAppUsage(now.subtract(const Duration(minutes: 1)), now);
        return true;
      } catch (_) {
        return false;
      }
    }
  }

  Future<void> openUsageAccessSettings() async {
    if (!_isAndroidNative) return;
    try {
      await _channel.invokeMethod<bool>('openUsageAccessSettings');
    } catch (e) {
      debugPrint('[NativeUsageService] openUsageAccessSettings error: $e');
    }
  }

  Future<int> getInstalledAppsCount() async {
    if (!_isAndroidNative) return 0;
    try {
      final count = await _channel.invokeMethod<int>('getInstalledAppsCount');
      return count ?? 0;
    } catch (_) {
      return 0;
    }
  }

  Future<PhoneUsageCensus> getPhoneUsageCensus(
    DateTime startDate,
    DateTime endDate, {
    bool includeIcons = true,
  }) async {
    if (!_isAndroidNative) {
      return PhoneUsageCensus.empty();
    }

    final now = DateTime.now();
    final clampedEnd = endDate.isAfter(now) ? now : endDate;
    if (!clampedEnd.isAfter(startDate)) {
      return PhoneUsageCensus.empty();
    }

    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>('getPhoneUsageCensus', {
        'startMs': startDate.millisecondsSinceEpoch,
        'endMs': clampedEnd.millisecondsSinceEpoch,
        'includeIcons': includeIcons,
      });

      if (raw == null) {
        return _fallbackViaAppUsagePlugin(startDate, clampedEnd);
      }

      final totalMs = (raw['totalUsageMs'] as num?)?.toInt() ?? 0;
      final totalUnlocks = (raw['totalUnlocks'] as num?)?.toInt() ?? 0;
      final totalLaunches = (raw['totalLaunches'] as num?)?.toInt() ?? 0;
      final installedAppsCount = (raw['installedAppsCount'] as num?)?.toInt() ?? 0;
      final activeAppsCount = (raw['activeAppsCount'] as num?)?.toInt() ?? 0;
      final queriedAtMs = (raw['queriedAtMs'] as num?)?.toInt() ?? now.millisecondsSinceEpoch;

      final rawApps = (raw['apps'] as List?) ?? const [];
      final apps = <NativeAppCensusItem>[];

      for (final entry in rawApps) {
        if (entry is! Map) continue;
        final pkg = entry['packageName']?.toString() ?? '';
        if (pkg.isEmpty) continue;
        final appName = entry['appName']?.toString() ?? pkg;
        final usageMs = (entry['usageMs'] as num?)?.toInt() ?? 0;
        if (usageMs <= 0) continue;
        final launchCount = (entry['launchCount'] as num?)?.toInt() ?? 0;
        final isSystemApp = entry['isSystemApp'] == true;

        Uint8List? iconBytes = _iconCache[pkg];
        if (iconBytes == null) {
          final b64 = entry['iconBase64']?.toString();
          if (b64 != null && b64.isNotEmpty) {
            try {
              iconBytes = base64Decode(b64);
              _iconCache[pkg] = iconBytes;
            } catch (_) {}
          }
        }

        apps.add(NativeAppCensusItem(
          packageName: pkg,
          appName: appName,
          usage: Duration(milliseconds: usageMs),
          launchCount: launchCount,
          isSystemApp: isSystemApp,
          iconBytes: iconBytes,
        ));
      }

      final rawHourly = (raw['hourly'] as List?) ?? const [];
      final hourly = <HourlyCensusBucket>[];
      for (final hEntry in rawHourly) {
        if (hEntry is! Map) continue;
        hourly.add(HourlyCensusBucket(
          hour: (hEntry['hour'] as num?)?.toInt() ?? 0,
          seconds: (hEntry['seconds'] as num?)?.toInt() ?? 0,
          unlocks: (hEntry['unlocks'] as num?)?.toInt() ?? 0,
        ));
      }

      return PhoneUsageCensus(
        totalUsage: Duration(milliseconds: totalMs),
        totalUnlocks: totalUnlocks,
        totalLaunches: totalLaunches,
        installedAppsCount: installedAppsCount,
        activeAppsCount: activeAppsCount,
        apps: apps,
        hourly: hourly.length == 24
            ? hourly
            : List.generate(24, (h) => HourlyCensusBucket(hour: h, seconds: 0, unlocks: 0)),
        queriedAt: DateTime.fromMillisecondsSinceEpoch(queriedAtMs),
      );
    } catch (e) {
      debugPrint('[NativeUsageService] getPhoneUsageCensus native channel error: $e');
      return _fallbackViaAppUsagePlugin(startDate, clampedEnd);
    }
  }

  Future<PhoneUsageCensus> _fallbackViaAppUsagePlugin(
    DateTime startDate,
    DateTime endDate,
  ) async {
    try {
      final hasPerm = await hasUsagePermission();
      if (!hasPerm) return PhoneUsageCensus.empty();

      final infoList = await AppUsage().getAppUsage(startDate, endDate);
      Duration total = Duration.zero;
      final apps = <NativeAppCensusItem>[];

      for (final info in infoList) {
        if (info.usage.inSeconds <= 0) continue;
        total += info.usage;
        apps.add(NativeAppCensusItem(
          packageName: info.packageName,
          appName: info.appName,
          usage: info.usage,
          launchCount: 0,
          isSystemApp: false,
        ));
      }
      apps.sort((a, b) => b.usage.compareTo(a.usage));

      return PhoneUsageCensus(
        totalUsage: total,
        totalUnlocks: 0,
        totalLaunches: 0,
        installedAppsCount: apps.length,
        activeAppsCount: apps.length,
        apps: apps,
        hourly: List.generate(24, (h) => HourlyCensusBucket(hour: h, seconds: 0, unlocks: 0)),
        queriedAt: DateTime.now(),
      );
    } catch (_) {
      return PhoneUsageCensus.empty();
    }
  }
}
