import 'package:flutter/material.dart';

import '../../core/haptics.dart';
import '../../core/theme.dart';
import '../add_task/add_task_screen.dart';
import '../calendar/calendar_screen.dart';
import '../events/add_event_screen.dart';
import '../events/events_screen.dart';
import '../habits/habits_screen.dart';
import '../home/home_screen.dart';

/// Four tabs (Tasks, Calendar, Events, Habits) and a round + button in the middle
/// of the bar. Each tab keeps its own state.
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;

  static const _pages = [
    HomeScreen(),
    CalendarScreen(),
    EventsScreen(),
    HabitsScreen(),
  ];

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
        // + adds an event on the Events tab and a task everywhere else.
        onAdd: () {
          Haptics.tap();
          Navigator.of(context).push(MaterialPageRoute(
            builder: (_) =>
                _index == 2 ? const AddEventScreen() : const AddTaskScreen(),
          ));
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
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        child: AnimatedSlide(
          offset: active ? Offset.zero : const Offset(0, 0.02),
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          // Own layer: the page is not repainted while it fades or slides.
          child: RepaintBoundary(
            child: TickerMode(enabled: active, child: child),
          ),
        ),
      ),
    );
  }
}

/// A rounded bar that floats above the bottom edge and follows the theme.
/// Two tabs, a round + button, two more tabs.
class _FloatingNavBar extends StatelessWidget {
  const _FloatingNavBar({
    required this.index,
    required this.onSelect,
    required this.onAdd,
  });

  final int index;
  final ValueChanged<int> onSelect;
  final VoidCallback onAdd;

  static const _items = [
    (Icons.checklist_outlined, Icons.checklist, 'Tasks'),
    (Icons.calendar_month_outlined, Icons.calendar_month, 'Calendar'),
    (Icons.cake_outlined, Icons.cake, 'Events'),
    (Icons.insights_outlined, Icons.insights, 'Habits'),
  ];

  Widget _tab(int i) => Expanded(
        child: _NavItem(
          icon: index == i ? _items[i].$2 : _items[i].$1,
          label: _items[i].$3,
          selected: index == i,
          onTap: () => onSelect(i),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final scheme = Theme.of(context).colorScheme;
    final dark = pal.brightness == Brightness.dark;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
        child: Container(
          height: 72,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: pal.surface,
            borderRadius: BorderRadius.circular(36),
            border: Border.all(color: pal.muted.withAlpha(dark ? 40 : 16)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withAlpha(dark ? 100 : 28),
                blurRadius: 22,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            children: [
              _tab(0),
              _tab(1),
              // The big round "new" button, exactly in the middle.
              GestureDetector(
                onTap: onAdd,
                child: Container(
                  width: 54,
                  height: 54,
                  margin: const EdgeInsets.symmetric(horizontal: 6),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: scheme.onSurface,
                    boxShadow: [
                      BoxShadow(
                        color: scheme.onSurface.withAlpha(dark ? 50 : 70),
                        blurRadius: 14,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  child: Icon(Icons.add, size: 30, color: scheme.surface),
                ),
              ),
              _tab(2),
              _tab(3),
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
    final color = selected ? pal.accent : pal.muted;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOutCubic,
            padding: EdgeInsets.symmetric(horizontal: selected ? 14 : 8, vertical: 4),
            decoration: BoxDecoration(
              color: selected ? pal.accentSoft : Colors.transparent,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(icon, size: 24, color: color),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
