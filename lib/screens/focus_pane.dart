import 'dart:async';
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import '../models/cal_event.dart';
import '../services/event_store.dart';
import '../services/focus_session.dart';
import '../services/focus_store.dart';
import '../services/l10n.dart';
import '../services/notification_service.dart';
import '../services/task_ranking.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/femto_clock.dart';
import '../widgets/glass_card.dart';
import '../widgets/ring_painter.dart';
import '../widgets/text.dart';


/// Pomodoro: 25 min focus, 5 min break, a 15 min break after every 4th
/// session. Each finished focus session is logged against the chosen task.
class FocusPane extends StatefulWidget {
  const FocusPane({super.key});

  @override
  State<FocusPane> createState() => _FocusPaneState();
}

class _FocusPaneState extends State<FocusPane> {
  static const _focusMin = 25;
  static const _shortMin = 5;
  static const _longMin = 15;

  FocusPhase _phase = FocusPhase.focus;
  Duration _remaining = const Duration(minutes: _focusMin);
  DateTime? _endAt;
  Timer? _ticker;
  int? _eventId;
  // Identifies the session in progress; also the key of its log row.
  int _sessionId = DateTime.now().microsecondsSinceEpoch;
  DateTime _startedAt = DateTime.now();

  bool get _running => _endAt != null;

  DateTime get _dayStart {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  /// Computed from the log, so it survives restarts.
  int get _doneToday => FocusStore.instance.sessionsSince(_dayStart);

  @override
  void initState() {
    super.initState();
    final ranked = rankTasks(EventStore.instance.all, DateTime.now());
    if (ranked.isNotEmpty) _eventId = ranked.first.id;
    _restore();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Duration _len(FocusPhase p) => Duration(
      minutes: switch (p) {
    FocusPhase.focus => _focusMin,
    FocusPhase.shortBreak => _shortMin,
    FocusPhase.longBreak => _longMin,
  });

  CalEvent? get _task => _eventId == null ? null : EventStore.instance.byId(_eventId!);

  FocusSession _snapshot() => FocusSession(
        id: _sessionId,
        phase: _phase,
        status: _running ? FocusSessionStatus.running : FocusSessionStatus.paused,
        startedAt: _startedAt,
        durationMs: _len(_phase).inMilliseconds,
        endAt: _endAt,
        remainingMs: _remaining.inMilliseconds,
        eventId: _eventId,
      );

  void _persist() => FocusSessionStore.save(_snapshot());

  /// Picks the session up where it was: recomputed from the saved end time,
  /// not from a counter. A focus session that ended while the app was closed
  /// is logged once (idempotent, at its real end time).
  Future<void> _restore() async {
    final saved = await FocusSessionStore.load();
    if (saved == null || !mounted) return;
    final now = DateTime.now();
    _sessionId = saved.id;
    _startedAt = saved.startedAt;
    _phase = saved.phase;
    if (saved.eventId != null && EventStore.instance.byId(saved.eventId!) != null) {
      _eventId = saved.eventId;
    }
    if (saved.isExpiredAt(now)) {
      if (saved.phase == FocusPhase.focus) {
        await FocusStore.instance.add(_focusMin,
            eventId: _eventId, sessionId: saved.id, at: saved.endAt);
      }
      if (!mounted) return;
      _afterPhase(saved.phase);
      return;
    }
    setState(() {
      _remaining = saved.remainingAt(now);
      _endAt = saved.isRunning ? saved.endAt : null;
    });
    if (saved.isRunning) _startTicker();
  }

  void _startTicker() {
    _ticker?.cancel();
    // Femtosecond digits keep moving, so redraw ~60 times a second.
    _ticker = Timer.periodic(const Duration(milliseconds: 16), (_) => _tick());
  }

  void _start() {
    _endAt = DateTime.now().add(_remaining);
    if (_remaining >= _len(_phase)) {
      // A fresh start gets a fresh session id.
      _sessionId = DateTime.now().microsecondsSinceEpoch;
      _startedAt = DateTime.now();
    }
    NotificationService.instance.scheduleTimer(
      _endAt!,
      title: _phase == FocusPhase.focus ? tr('Focus session done') : tr('Break is over'),
      body: _phase == FocusPhase.focus ? tr('Time for a break.') : tr('Ready for the next session?'),
    );
    _startTicker();
    _persist();
    setState(() {});
  }

  void _tick() {
    final end = _endAt;
    if (end == null) return;
    final left = end.difference(DateTime.now());
    if (left <= Duration.zero) {
      _phaseDone();
    } else {
      setState(() => _remaining = left);
    }
  }

  void _pause() {
    final end = _endAt;
    if (end == null) return;
    _ticker?.cancel();
    _remaining = end.difference(DateTime.now());
    _endAt = null;
    NotificationService.instance.cancelTimer();
    _persist();
    setState(() {});
  }

  void _phaseDone() {
    _ticker?.cancel();
    HapticFeedback.heavyImpact();
    final finished = _phase;
    if (finished == FocusPhase.focus) {
      // Same session id every time -> never logged twice.
      FocusStore.instance.add(_focusMin, eventId: _eventId, sessionId: _sessionId);
    }
    _afterPhase(finished);
  }

  void _afterPhase(FocusPhase finished) {
    if (finished == FocusPhase.focus) {
      _goTo((_doneToday % 4 == 0 && _doneToday > 0) ? FocusPhase.longBreak : FocusPhase.shortBreak);
    } else {
      _goTo(FocusPhase.focus);
    }
  }

  void _goTo(FocusPhase p) {
    _ticker?.cancel();
    _endAt = null;
    NotificationService.instance.cancelTimer();
    setState(() {
      _phase = p;
      _remaining = _len(p);
      _sessionId = DateTime.now().microsecondsSinceEpoch;
      _startedAt = DateTime.now();
    });
    _persist();
  }

  Future<void> _pickTask() async {
    final ranked = rankTasks(EventStore.instance.all, DateTime.now()).take(12).toList();
    final picked = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(12),
        child: GlassCard(
          radius: 28,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Work on...',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.timer_outlined),
                      title: const Text('No specific task'),
                      onTap: () => Navigator.pop(ctx, -1),
                    ),
                    for (final e in ranked)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(categoryIcon(e.category),
                            color: categoryColor(e.category)),
                        title: Text(e.title,
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text(dueLabel(e.start, DateTime.now())),
                        onTap: () => Navigator.pop(ctx, e.id),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (picked != null) {
      setState(() => _eventId = picked == -1 ? null : picked);
      _persist();
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = _len(_phase);
    final progress = (_remaining.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0);
    final isFocus = _phase == FocusPhase.focus;
    final color = isFocus ? AppColors.accent : AppColors.mint;
    final task = _task;
    final label = switch (_phase) {
      FocusPhase.focus => 'Focus',
      FocusPhase.shortBreak => 'Short break',
      FocusPhase.longBreak => 'Long break',
    };

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 130),
      children: [
        GlassCard(
          radius: 22,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          onTap: _running ? null : _pickTask,
          child: Row(
            children: [
              Icon(task == null ? Icons.timer_outlined : categoryIcon(task.category),
                  color: AppColors.accent),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Working on',
                        style: TextStyle(fontSize: 12, color: AppColors.muted)),
                    Text(task?.title ?? tr('No specific task'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 15.5, fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
              if (!_running)
                const Icon(Icons.unfold_more_rounded, color: AppColors.faint),
            ],
          ),
        ),
        const SizedBox(height: 16),
        GlassCard(
          radius: 36,
          padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
          child: Column(
            children: [
              SizedBox(
                width: 250,
                height: 250,
                child: CustomPaint(
                  painter: RingPainter(progress, false, color: color),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        FemtoClock(
                          femtoPartsFromDuration(_remaining),
                          mainSize: 40,
                          fractionSize: 13,
                        ),
                        Text(label,
                            style: TextStyle(
                                color: color, fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 22),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton.filledTonal(
                    onPressed: () => _goTo(FocusPhase.focus),
                    iconSize: 26,
                    style: IconButton.styleFrom(
                      backgroundColor: AppColors.accentSoft,
                      foregroundColor: AppColors.accent,
                      padding: const EdgeInsets.all(16),
                    ),
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                  const SizedBox(width: 22),
                  IconButton.filled(
                    onPressed: _running ? _pause : _start,
                    iconSize: 34,
                    style: IconButton.styleFrom(
                      backgroundColor: color,
                      padding: const EdgeInsets.all(22),
                    ),
                    icon: Icon(
                      _running ? Icons.pause_rounded : Icons.play_arrow_rounded,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 22),
                  IconButton.filledTonal(
                    onPressed: () => _goTo(isFocus
                        ? FocusPhase.shortBreak
                        : FocusPhase.focus),
                    iconSize: 26,
                    style: IconButton.styleFrom(
                      backgroundColor: AppColors.accentSoft,
                      foregroundColor: AppColors.accent,
                      padding: const EdgeInsets.all(16),
                    ),
                    icon: const Icon(Icons.skip_next_rounded),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Center(
          child: Text(
            L10n.isAr
                ? 'جلسات اليوم: $_doneToday  ·  تركيز الأسبوع: ${FocusStore.instance.minutesSince(DateTime.now().subtract(const Duration(days: 7)))} د'
                : 'Sessions today: $_doneToday  ·  Focus this week: ${FocusStore.instance.minutesSince(DateTime.now().subtract(const Duration(days: 7)))} min',
            style: const TextStyle(color: AppColors.muted, fontSize: 13),
          ),
        ),
      ],
    );
  }
}
