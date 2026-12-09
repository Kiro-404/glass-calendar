import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/alarm_store.dart';
import '../services/chat_bridge.dart';
import '../services/event_store.dart';
import '../services/note_store.dart';
import '../services/notification_service.dart';
import '../services/settings_store.dart';
import '../services/study_plan.dart';
import '../services/widget_sync.dart';
import '../widgets/glass_background.dart';
import '../widgets/glass_nav_bar.dart';
import 'calendar_screen.dart';
import 'chat_screen.dart';
import 'courses_screen.dart';
import 'more_screen.dart';
import 'tasks_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  int _index = 0;
  int _seenAsks = 0;
  static const int _aiTab = 3;

  late final AnimationController _fade = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
    value: 1,
  );

  static const _items = [
    GlassNavItem(Icons.calendar_month_rounded, 'Calendar'),
    GlassNavItem(Icons.checklist_rounded, 'Tasks'),
    GlassNavItem(Icons.school_rounded, 'Courses'),
    GlassNavItem(Icons.auto_awesome_rounded, 'AI'),
    GlassNavItem(Icons.grid_view_rounded, 'More'),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ChatBridge.instance.addListener(_onAsk);
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrap());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    ChatBridge.instance.removeListener(_onAsk);
    _fade.dispose();
    super.dispose();
  }

  void _onAsk() {
    if (ChatBridge.instance.askCount != _seenAsks && mounted) {
      _seenAsks = ChatBridge.instance.askCount;
      _select(_aiTab, haptic: false);
    }
  }

  void _select(int i, {bool haptic = true}) {
    if (i == _index) return;
    if (haptic) HapticFeedback.selectionClick();
    setState(() => _index = i);
    _fade.forward(from: 0);
  }

  Future<void> _bootstrap() async {
    await NotificationService.instance.requestPermissions();
    await EventStore.instance.rescheduleAll();
    await AlarmStore.instance.rescheduleAll();
    await NoteStore.instance.rescheduleAll();
    await NotificationService.instance
        .setWeeklyReview(SettingsStore.instance.weeklyReview);
    await StudyPlan.instance.reschedule();
    await NoteStore.instance.retryPending();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _onResume();
  }

  /// Notification buttons may have changed data while the app was closed.
  DateTime? _lastTopUp;

  Future<void> _onResume() async {
    // A new time zone (travel, DST region) or a permission change makes
    // scheduled reminders wrong. Repeat rules that are scheduled one
    // occurrence at a time also need topping up now and then.
    final tzChanged = await NotificationService.instance.refreshTimezone();
    await NotificationService.instance.health();
    final stale = _lastTopUp == null ||
        DateTime.now().difference(_lastTopUp!) > const Duration(hours: 12);
    if (tzChanged || stale) {
      _lastTopUp = DateTime.now();
      await EventStore.instance.rescheduleAll();
      await AlarmStore.instance.rescheduleAll();
      await NoteStore.instance.rescheduleAll();
      await StudyPlan.instance.reschedule();
    }
    await EventStore.instance.load();
    await AlarmStore.instance.load();
    await NoteStore.instance.retryPending();
    await WidgetSync.instance.update();
  }

  @override
  Widget build(BuildContext context) {
    final keyboardOpen = MediaQuery.of(context).viewInsets.bottom > 0;
    return GlassBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        extendBody: true,
        body: SafeArea(
          bottom: false,
          child: FadeTransition(
            opacity: _fade,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.015),
                end: Offset.zero,
              ).animate(CurvedAnimation(parent: _fade, curve: Curves.easeOut)),
              child: IndexedStack(
                index: _index,
                children: const [
                  CalendarScreen(),
                  TasksScreen(),
                  CoursesScreen(),
                  ChatScreen(),
                  MoreScreen(),
                ],
              ),
            ),
          ),
        ),
        bottomNavigationBar: keyboardOpen
            ? null
            : GlassNavBar(
                index: _index,
                items: _items,
                onChanged: _select,
              ),
      ),
    );
  }
}
