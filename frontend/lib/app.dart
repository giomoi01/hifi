import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'app_dependencies.dart';
import 'app_router.dart';
import 'data/services/auto_lock_guard.dart';
import 'ui/core/theme/app_theme.dart';

/// Root widget of the application.
class HifiApp extends StatefulWidget {
  final AppDependencies? dependencies;
  final String initialLocation;
  final String nextRouteAfterSplash;

  const HifiApp({
    super.key,
    this.dependencies,
    this.initialLocation = AppRoutes.calculator,
    this.nextRouteAfterSplash = AppRoutes.calculator,
  });

  @override
  State<HifiApp> createState() => _HifiAppState();
}

class _HifiAppState extends State<HifiApp> with WidgetsBindingObserver {
  late final AppDependencies _dependencies;
  late final GoRouter _router;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _dependencies = widget.dependencies ?? AppDependencies();
    _router = createAppRouter(
      initialLocation: widget.initialLocation,
      nextRouteAfterSplash: widget.nextRouteAfterSplash,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _lockOnBackgroundIfEnabled();
    }
  }

  void _lockOnBackgroundIfEnabled() {
    if (AutoLockGuard.isSuppressed) return;
    if (_dependencies.authRepository.activeMasterKey == null) return;
    if (!_dependencies.settingsRepository.cachedSettings.autoLockOnBackground) {
      return;
    }
    unawaited(_dependencies.lockVault());
    _router.go(AppRoutes.calculator);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Provider<AppDependencies>.value(
      value: _dependencies,
      child: MaterialApp.router(
        title: 'Máy tính',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        routerConfig: _router,
      ),
    );
  }
}
