import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../services/native_usage_service.dart';

class UsagePermissionWrapper extends StatefulWidget {
  final Widget child;

  const UsagePermissionWrapper({super.key, required this.child});

  @override
  State<UsagePermissionWrapper> createState() => _UsagePermissionWrapperState();
}

class _UsagePermissionWrapperState extends State<UsagePermissionWrapper>
    with WidgetsBindingObserver {
  bool _hasPermission = false;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkPermission();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkPermission();
    }
  }

  Future<void> _checkPermission() async {
    if (!_hasPermission && mounted) {
      setState(() => _isLoading = true);
    }
    final granted = await NativeUsageService.instance.hasUsagePermission();
    if (mounted) {
      setState(() {
        _hasPermission = granted;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: AppTheme.darkTheme,
      child: Builder(
        builder: (context) {
          if (_isLoading) {
            return const Scaffold(
              backgroundColor: AppColors.canvasBase,
              body: Center(
                child: CircularProgressIndicator(color: AppColors.glowTealPrimary),
              ),
            );
          }

          if (_hasPermission) {
            return widget.child;
          }

          return Scaffold(
            backgroundColor: AppColors.canvasBase,
            appBar: AppBar(
              backgroundColor: AppColors.canvasBase,
              title: const Text('Usage Census'),
            ),
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: AppColors.canvasSurface,
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(color: AppColors.glassBorderGlow),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 68,
                        height: 68,
                        decoration: BoxDecoration(
                          color: AppColors.glowTealPrimary.withOpacity(0.14),
                          shape: BoxShape.circle,
                          border: Border.all(color: AppColors.glassBorderActive),
                        ),
                        child: const Icon(
                          Icons.analytics_rounded,
                          size: 34,
                          color: AppColors.glowTealPrimary,
                        ),
                      ),
                      const SizedBox(height: 20),
                      const Text(
                        'Whole-Phone Usage Access Required',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppColors.textWhiteHeading,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Grant Usage Access permission so Personal Hub can read live screen time, app launches, and unlocks across every app on your mobile device.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppColors.textTealBody,
                          fontSize: 13,
                          height: 1.45,
                        ),
                      ),
                      const SizedBox(height: 24),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: () async {
                            if (kIsWeb) return;
                            await NativeUsageService.instance.openUsageAccessSettings();
                          },
                          icon: const Icon(Icons.security_rounded, size: 18),
                          label: const Text('Grant Usage Access'),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextButton(
                        onPressed: _checkPermission,
                        child: const Text('Check Permission Status'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
