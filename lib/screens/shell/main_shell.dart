import 'package:flutter/material.dart';

import '../../core/haptics.dart';
import '../../core/theme.dart';
import '../calendar/calendar_screen.dart';
import '../events/events_screen.dart';
import '../home/home_screen.dart';

/// Three tabs: Tasks, Calendar, Events. Each tab keeps its own state.
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;

  static const _pages = [HomeScreen(), CalendarScreen(), EventsScreen()];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // All tabs stay alive (so each keeps its state); the active one fades in.
      body: Stack(
        fit: StackFit.expand,
        children: [
          for (var i = 0; i < _pages.length; i++)
            _TabPage(active: i == _index, child: _pages[i]),
        ],
      ),
      bottomNavigationBar: _FloatingNavBar(
        index: _index,
        onSelect: (i) {
          if (i != _index) Haptics.tap();
          setState(() => _index = i);
        },
      ),
    );
  }
}

/// Fades and slides a tab in when it becomes active; inactive tabs are
/// invisible, not clickable and do not run animations.
class _TabPage extends StatelessWidget {
  const _TabPage({required this.active, required this.child});

  final bool active;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // The fade runs on the outer widgets; only the page itself has its tickers
    // paused, so the fade-out can finish before the page goes quiet.
    return IgnorePointer(
      ignoring: !active,
      child: AnimatedOpacity(
        opacity: active ? 1 : 0,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
        child: AnimatedSlide(
          offset: active ? Offset.zero : const Offset(0, 0.02),
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOutCubic,
          child: TickerMode(enabled: active, child: child),
        ),
      ),
    );
  }
}

/// A rounded bar that floats above the bottom edge and follows the theme.
/// The selected tab gets an accent pill that shows its label.
class _FloatingNavBar extends StatelessWidget {
  const _FloatingNavBar({required this.index, required this.onSelect});

  final int index;
  final ValueChanged<int> onSelect;

  static const _items = [
    (Icons.checklist_outlined, Icons.checklist, 'Tasks'),
    (Icons.calendar_month_outlined, Icons.calendar_month, 'Calendar'),
    (Icons.cake_outlined, Icons.cake, 'Events'),
  ];

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
        child: Container(
          height: 64,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: pal.surface,
            borderRadius: BorderRadius.circular(32),
            border: Border.all(color: pal.muted.withAlpha(46)),
            boxShadow: [
              BoxShadow(
                color: Colors.black
                    .withAlpha(pal.brightness == Brightness.dark ? 90 : 30),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              for (var i = 0; i < _items.length; i++)
                _NavItem(
                  icon: index == i ? _items[i].$2 : _items[i].$1,
                  label: _items[i].$3,
                  selected: index == i,
                  onTap: () => onSelect(i),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutCubic,
        padding:
            EdgeInsets.symmetric(horizontal: selected ? 18 : 14, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? pal.accentSoft : Colors.transparent,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: selected ? pal.accent : pal.muted),
            AnimatedSize(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOutCubic,
              child: selected
                  ? Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: Text(
                        label,
                        style: TextStyle(
                          color: pal.accent,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }
}
