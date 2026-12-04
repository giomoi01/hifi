import 'dart:async';

import 'package:flutter/material.dart';

import 'splash_styles.dart';

/// Full-screen splash view displaying the enlarged app logo before routing.
class SplashScreen extends StatefulWidget {
  const SplashScreen({
    super.key,
    required this.onFinished,
    this.delay = const Duration(milliseconds: 650),
  });

  final VoidCallback onFinished;
  final Duration delay;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(widget.delay, _handleFinish);
  }

  void _handleFinish() {
    if (!mounted) return;
    widget.onFinished();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: SplashStyles.backgroundColor,
      body: Center(
        child: Image.asset(
          SplashStyles.logoAssetPath,
          width: SplashStyles.logoSize,
          height: SplashStyles.logoSize,
          fit: BoxFit.contain,
        ),
      ),
    );
  }
}
