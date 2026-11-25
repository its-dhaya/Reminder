import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../home/home_screen.dart';

/// Shows the app icon for one second, then fades into the home page.
/// The swap happens in place, so an alarm page pushed on top (cold start from
/// an alarm) is not disturbed.
class SplashGate extends StatefulWidget {
  const SplashGate({super.key});

  @override
  State<SplashGate> createState() => _SplashGateState();
}

class _SplashGateState extends State<SplashGate> {
  bool _ready = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(seconds: 1), () {
      if (mounted) setState(() => _ready = true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 350),
      child: _ready
          ? const HomeScreen(key: ValueKey('home'))
          : const _Splash(key: ValueKey('splash')),
    );
  }
}

class _Splash extends StatelessWidget {
  const _Splash({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.pal.bg,
      body: Center(
        child: Image.asset('assets/icon/icon.png', width: 128, height: 128),
      ),
    );
  }
}
