import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../providers/services_provider.dart';
import '../../providers/task_provider.dart';
import '../shell/main_shell.dart';
import '../welcome/welcome_screen.dart';

/// Shows the app icon for one second, then fades into the home page.
/// The swap happens in place, so an alarm page pushed on top (cold start from
/// an alarm) is not disturbed.
class SplashGate extends ConsumerStatefulWidget {
  const SplashGate({super.key});

  @override
  ConsumerState<SplashGate> createState() => _SplashGateState();
}

class _SplashGateState extends ConsumerState<SplashGate> {
  bool _ready = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(seconds: 1), () {
      if (!mounted) return;
      setState(() => _ready = true);
      _maybeWelcome();
    });
  }

  /// First run on a fresh install (no tasks yet): show the short welcome tour once.
  void _maybeWelcome() {
    final storage = ref.read(storageProvider);
    if (storage.welcomeDone) return;
    if (ref.read(tasksProvider).isNotEmpty) {
      storage.setWelcomeDone(); // existing user: never show it
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const WelcomeScreen()),
    );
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
          ? const MainShell(key: ValueKey('home'))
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
