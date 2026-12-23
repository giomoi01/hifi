import 'package:flutter/material.dart';

import 'app.dart';
import 'app_dependencies.dart';
import 'app_router.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final dependencies = AppDependencies();
  await dependencies.storageService.clearTransientVaultTempFiles();
  final hasPin = await dependencies.authRepository.hasPinSetup();
  await dependencies.settingsRepository.loadSettings();
  final nextRoute = hasPin
      ? AppRoutes.calculator
      : '${AppRoutes.pinConfig}?mode=initial';

  runApp(
    HifiApp(
      dependencies: dependencies,
      initialLocation: AppRoutes.splash,
      nextRouteAfterSplash: nextRoute,
    ),
  );
}
