package com.personal.app.personal_hub

import android.Manifest
import android.app.AppOpsManager
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.BitmapDrawable
import android.graphics.drawable.Drawable
import android.net.Uri
import android.os.Build
import android.os.Process
import android.provider.Settings
import android.util.Base64
import androidx.core.content.FileProvider
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.Calendar
import java.util.concurrent.Executors

class MainActivity : AudioServiceActivity() {
    private val UPDATER_CHANNEL = "com.personal.app.personal_hub/updater"
    private val USAGE_CHANNEL = "com.personal.app.personal_hub/usage"
    private val usageExecutor = Executors.newSingleThreadExecutor()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, UPDATER_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "getAppVersion" -> {
                    try {
                        val pInfo = packageManager.getPackageInfo(packageName, 0)
                        val versionCode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                            pInfo.longVersionCode
                        } else {
                            @Suppress("DEPRECATION")
                            pInfo.versionCode.toLong()
                        }
                        val versionName = pInfo.versionName ?: "1.0.0"
                        result.success(mapOf(
                            "versionName" to versionName,
                            "versionCode" to versionCode
                        ))
                    } catch (e: Exception) {
                        result.error("VERSION_ERROR", e.localizedMessage, null)
                    }
                }
                "installApk" -> {
                    val filePath = call.argument<String>("filePath")
                    if (filePath != null) {
                        try {
                            val success = installApkDirectly(filePath)
                            result.success(success)
                        } catch (e: Exception) {
                            result.error("INSTALL_ERROR", e.localizedMessage, null)
                        }
                    } else {
                        result.error("INVALID_PATH", "APK file path was null", null)
                    }
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, USAGE_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "hasUsagePermission" -> {
                    result.success(hasUsageStatsPermission())
                }
                "openUsageAccessSettings" -> {
                    try {
                        openUsageSettingsScreen()
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("SETTINGS_ERROR", e.localizedMessage, null)
                    }
                }
                "getPhoneUsageCensus" -> {
                    val startMs = (call.argument<Number>("startMs"))?.toLong()
                        ?: (System.currentTimeMillis() - 86400_000L)
                    val endMs = (call.argument<Number>("endMs"))?.toLong()
                        ?: System.currentTimeMillis()
                    val includeIcons = call.argument<Boolean>("includeIcons") ?: false

                    usageExecutor.execute {
                        try {
                            val data = collectPhoneUsageCensus(startMs, endMs, includeIcons)
                            runOnUiThread { result.success(data) }
                        } catch (e: Exception) {
                            runOnUiThread {
                                result.error("USAGE_CENSUS_ERROR", e.localizedMessage ?: "Failed to read usage census", null)
                            }
                        }
                    }
                }
                "getInstalledAppsCount" -> {
                    usageExecutor.execute {
                        try {
                            val apps = packageManager.getInstalledApplications(PackageManager.GET_META_DATA)
                            runOnUiThread { result.success(apps.size) }
                        } catch (e: Exception) {
                            runOnUiThread { result.success(0) }
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun hasUsageStatsPermission(): Boolean {
        val appOps = getSystemService(Context.APP_OPS_SERVICE) as AppOpsManager
        val mode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            appOps.unsafeCheckOpNoThrow(
                AppOpsManager.OPSTR_GET_USAGE_STATS,
                Process.myUid(),
                packageName
            )
        } else {
            @Suppress("DEPRECATION")
            appOps.checkOpNoThrow(
                AppOpsManager.OPSTR_GET_USAGE_STATS,
                Process.myUid(),
                packageName
            )
        }

        val grantedByOp = if (mode == AppOpsManager.MODE_DEFAULT) {
            checkCallingOrSelfPermission(Manifest.permission.PACKAGE_USAGE_STATS) == PackageManager.PERMISSION_GRANTED
        } else {
            mode == AppOpsManager.MODE_ALLOWED
        }

        if (grantedByOp) return true

        // Some OEMs still grant queries even if AppOps reports non-standard; verify with short event check
        return try {
            val usm = getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
            val now = System.currentTimeMillis()
            val stats = usm.queryUsageStats(UsageStatsManager.INTERVAL_DAILY, now - 60_000L * 60L * 24L, now)
            stats != null && stats.isNotEmpty()
        } catch (_: Exception) {
            false
        }
    }

    private fun openUsageSettingsScreen() {
        val packageSpecific = Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS).apply {
            data = Uri.parse("package:$packageName")
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        try {
            startActivity(packageSpecific)
        } catch (_: Exception) {
            val generic = Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(generic)
        }
    }

    private fun collectPhoneUsageCensus(
        rawStartMs: Long,
        rawEndMs: Long,
        includeIcons: Boolean
    ): Map<String, Any> {
        val now = System.currentTimeMillis()
        val startMs = rawStartMs
        val endMs = minOf(rawEndMs, now)

        val usm = getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
        val pm = packageManager

        val durationMap = mutableMapOf<String, Long>()
        val launchCountMap = mutableMapOf<String, Int>()
        val hourlySeconds = LongArray(24)
        val hourlyUnlocks = IntArray(24)
        var totalUnlocks = 0

        if (endMs > startMs) {
            // Walk exact OS foreground/background events across the entire phone
            val events = usm.queryEvents(startMs, endMs)
            val activeStarts = mutableMapOf<String, Long>()
            val event = UsageEvents.Event()
            var hasAnyForegroundEvent = false

            while (events.hasNextEvent()) {
                events.getNextEvent(event)
                val pkg = event.packageName ?: continue
                val ts = event.timeStamp

                when (event.eventType) {
                    UsageEvents.Event.ACTIVITY_RESUMED -> {
                        hasAnyForegroundEvent = true
                        if (!activeStarts.containsKey(pkg)) {
                            activeStarts[pkg] = ts
                        }
                        launchCountMap[pkg] = (launchCountMap[pkg] ?: 0) + 1
                    }
                    UsageEvents.Event.ACTIVITY_PAUSED,
                    UsageEvents.Event.ACTIVITY_STOPPED -> {
                        val startedAt = activeStarts.remove(pkg)
                        if (startedAt != null && ts > startedAt) {
                            val clampedStart = maxOf(startedAt, startMs)
                            val clampedEnd = minOf(ts, endMs)
                            if (clampedEnd > clampedStart) {
                                val deltaMs = clampedEnd - clampedStart
                                durationMap[pkg] = (durationMap[pkg] ?: 0L) + deltaMs
                                accumulateHourlyUsage(clampedStart, clampedEnd, hourlySeconds)
                            }
                        }
                    }
                    UsageEvents.Event.KEYGUARD_HIDDEN -> {
                        totalUnlocks += 1
                        val h = hourOfTimestamp(ts)
                        if (h in 0..23) hourlyUnlocks[h] += 1
                    }
                }
            }

            // Close any app still in foreground at endMs (e.g. currently open app or Personal Hub itself)
            for ((pkg, startedAt) in activeStarts) {
                val clampedStart = maxOf(startedAt, startMs)
                if (endMs > clampedStart) {
                    val deltaMs = endMs - clampedStart
                    durationMap[pkg] = (durationMap[pkg] ?: 0L) + deltaMs
                    accumulateHourlyUsage(clampedStart, endMs, hourlySeconds)
                }
            }

            // Fallback for older dates (>7-10 days ago) where Android OS purged detailed UsageEvents
            if (!hasAnyForegroundEvent || durationMap.values.sum() == 0L) {
                val aggregated = usm.queryAndAggregateUsageStats(startMs, endMs)
                for ((pkg, stat) in aggregated) {
                    val fgMs = stat.totalTimeInForeground
                    if (fgMs > 0L) {
                        durationMap[pkg] = (durationMap[pkg] ?: 0L) + fgMs
                    }
                }
            }
        }

        // Gather installed apps census metadata across the entire phone
        val installedApps = try {
            pm.getInstalledApplications(PackageManager.GET_META_DATA)
        } catch (_: Exception) {
            emptyList<ApplicationInfo>()
        }
        val installedMap = installedApps.associateBy { it.packageName }

        val totalUsageMs = durationMap.values.sum()
        val appItems = mutableListOf<Map<String, Any?>>()

        val sortedEntries = durationMap.entries
            .filter { it.value >= 1000L } // >= 1 second foreground
            .sortedByDescending { it.value }

        for ((pkg, usageMs) in sortedEntries) {
            val appInfo = installedMap[pkg] ?: try {
                pm.getApplicationInfo(pkg, 0)
            } catch (_: Exception) {
                null
            }

            val appName = if (appInfo != null) {
                try {
                    pm.getApplicationLabel(appInfo).toString()
                } catch (_: Exception) {
                    formatFallbackPackageName(pkg)
                }
            } else {
                formatFallbackPackageName(pkg)
            }

            val isSystemApp = if (appInfo != null) {
                (appInfo.flags and ApplicationInfo.FLAG_SYSTEM) != 0
            } else {
                false
            }

            var iconBase64: String? = null
            if (includeIcons && appInfo != null) {
                iconBase64 = try {
                    val drawable = pm.getApplicationIcon(appInfo)
                    drawableToBase64(drawable)
                } catch (_: Exception) {
                    null
                }
            }

            appItems.add(mapOf(
                "packageName" to pkg,
                "appName" to appName,
                "usageMs" to usageMs,
                "launchCount" to (launchCountMap[pkg] ?: 0),
                "isSystemApp" to isSystemApp,
                "iconBase64" to iconBase64
            ))
        }

        val hourlyList = (0..23).map { hour ->
            mapOf(
                "hour" to hour,
                "seconds" to hourlySeconds[hour],
                "unlocks" to hourlyUnlocks[hour]
            )
        }

        return mapOf(
            "totalUsageMs" to totalUsageMs,
            "totalUnlocks" to totalUnlocks,
            "totalLaunches" to launchCountMap.values.sum(),
            "installedAppsCount" to installedApps.size,
            "activeAppsCount" to appItems.size,
            "apps" to appItems,
            "hourly" to hourlyList,
            "queriedAtMs" to now
        )
    }

    private fun accumulateHourlyUsage(startMs: Long, endMs: Long, hourlySeconds: LongArray) {
        val cal = Calendar.getInstance()
        var cursor = startMs
        while (cursor < endMs) {
            cal.timeInMillis = cursor
            val hour = cal.get(Calendar.HOUR_OF_DAY)
            cal.set(Calendar.MINUTE, 59)
            cal.set(Calendar.SECOND, 59)
            cal.set(Calendar.MILLISECOND, 999)
            val hourEnd = minOf(endMs, cal.timeInMillis + 1L)
            val secs = maxOf(0L, (hourEnd - cursor) / 1000L)
            if (hour in 0..23) {
                hourlySeconds[hour] += secs
            }
            cursor = hourEnd
        }
    }

    private fun hourOfTimestamp(ts: Long): Int {
        val cal = Calendar.getInstance()
        cal.timeInMillis = ts
        return cal.get(Calendar.HOUR_OF_DAY)
    }

    private fun formatFallbackPackageName(pkg: String): String {
        val parts = pkg.split('.')
        val raw = parts.lastOrNull { it.isNotBlank() } ?: pkg
        return raw.replaceFirstChar { if (it.isLowerCase()) it.titlecase() else it.toString() }
    }

    private fun drawableToBase64(drawable: Drawable): String? {
        return try {
            val bitmap = if (drawable is BitmapDrawable && drawable.bitmap != null) {
                drawable.bitmap
            } else {
                val width = if (drawable.intrinsicWidth > 0) drawable.intrinsicWidth else 72
                val height = if (drawable.intrinsicHeight > 0) drawable.intrinsicHeight else 72
                val bmp = Bitmap.createBitmap(width.coerceAtMost(96), height.coerceAtMost(96), Bitmap.Config.ARGB_8888)
                val canvas = Canvas(bmp)
                drawable.setBounds(0, 0, canvas.width, canvas.height)
                drawable.draw(canvas)
                bmp
            }
            val scaled = Bitmap.createScaledBitmap(bitmap, 72, 72, true)
            val out = ByteArrayOutputStream()
            scaled.compress(Bitmap.CompressFormat.PNG, 85, out)
            Base64.encodeToString(out.toByteArray(), Base64.NO_WRAP)
        } catch (_: Exception) {
            null
        }
    }

    private fun installApkDirectly(filePath: String): Boolean {
        val file = File(filePath)
        if (!file.exists()) {
            return false
        }

        val context = applicationContext
        val apkUri: Uri = FileProvider.getUriForFile(
            context,
            "${context.packageName}.fileprovider",
            file
        )

        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(apkUri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }

        context.startActivity(intent)
        return true
    }
}
