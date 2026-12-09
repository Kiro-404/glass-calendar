import 'dart:async';
import 'package:flutter/cupertino.dart' show CupertinoTimerPicker, CupertinoTimerPickerMode;
import 'package:flutter/material.dart' hide Text;
import '../widgets/text.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/notification_service.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/femto_clock.dart';
import '../widgets/glass_card.dart';
import 'focus_pane.dart';
import 'stopwatch_pane.dart';
import '../widgets/ring_painter.dart';

class TimerPane extends StatefulWidget {
  const TimerPane({super.key});

  @override
  State<TimerPane> createState() => _TimerPaneState();
}

class _TimerPaneState extends State<TimerPane> {
  Duration _total = const Duration(minutes: 5);
  Duration _remaining = const Duration(minutes: 5);
  DateTime? _endAt;
  Timer? _ticker;
  bool _finished = false;

  static const _presets = [1, 5, 10, 15, 25, 45];

  bool get _running => _endAt != null;

  @override
  void initState() {
    super.initState();
    _restore();
  }

  /// The timer survives the app being killed: only the end time, the total
  /// and the paused remainder are stored; the display is recomputed from the
  /// clock. (The completion alert is a scheduled notification.)
  Future<void> _persist() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setInt('timer_total_ms', _total.inMilliseconds);
      await p.setInt('timer_remaining_ms', _remaining.inMilliseconds);
      await p.setInt('timer_end_ms', _endAt?.millisecondsSinceEpoch ?? 0);
    } catch (_) {}
  }

  Future<void> _restore() async {
    try {
      final p = await SharedPreferences.getInstance();
      final total = p.getInt('timer_total_ms');
      if (total == null || total <= 0) return;
      final remaining = p.getInt('timer_remaining_ms') ?? total;
      final endMs = p.getInt('timer_end_ms') ?? 0;
      if (!mounted) return;
      setState(() {
        _total = Duration(milliseconds: total);
        _remaining = Duration(milliseconds: remaining.clamp(0, total));
      });
      if (endMs > 0) {
        final end = DateTime.fromMillisecondsSinceEpoch(endMs);
        final left = end.difference(DateTime.now());
        if (left > Duration.zero) {
          _endAt = end;
          _ticker?.cancel();
          _ticker =
              Timer.periodic(const Duration(milliseconds: 16), (_) => _tick());
          setState(() => _remaining = left);
        } else {
          setState(() {
            _endAt = null;
            _remaining = Duration.zero;
            _finished = true;
          });
          _persist();
        }
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  void _start() {
    if (_remaining <= Duration.zero) _remaining = _total;
    _finished = false;
    _endAt = DateTime.now().add(_remaining);
    NotificationService.instance.scheduleTimer(_endAt!);
    _ticker?.cancel();
    // Femtosecond digits keep moving, so redraw ~60 times a second.
    _ticker = Timer.periodic(const Duration(milliseconds: 16), (_) => _tick());
    _persist();
    setState(() {});
  }

  void _tick() {
    final end = _endAt;
    if (end == null) return;
    final left = end.difference(DateTime.now());
    if (left <= Duration.zero) {
      _finish();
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

  void _reset() {
    _ticker?.cancel();
    _endAt = null;
    _finished = false;
    _remaining = _total;
    NotificationService.instance.cancelTimer();
    _persist();
    setState(() {});
  }

  void _finish() {
    _ticker?.cancel();
    _endAt = null;
    _remaining = Duration.zero;
    _finished = true;
    HapticFeedback.heavyImpact();
    _persist();
    setState(() {});
  }

  void _setTotal(Duration d) {
    if (d <= Duration.zero) return;
    _ticker?.cancel();
    _endAt = null;
    _finished = false;
    NotificationService.instance.cancelTimer();
    setState(() {
      _total = d;
      _remaining = d;
    });
    _persist();
  }

  Future<void> _custom() async {
    var picked = _total;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(12),
        child: GlassCard(
          radius: 28,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: 200,
                child: CupertinoTimerPicker(
                  mode: CupertinoTimerPickerMode.hms,
                  initialTimerDuration: _total,
                  onTimerDurationChanged: (d) => picked = d,
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.accent,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16)),
                  ),
                  child: const Text('Set'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (ok == true) _setTotal(picked);
  }

  @override
  Widget build(BuildContext context) {
    final progress = _total.inMilliseconds == 0
        ? 0.0
        : (_remaining.inMilliseconds / _total.inMilliseconds).clamp(0.0, 1.0);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 130),
      children: [
        GlassCard(
          radius: 36,
          padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
          child: Column(
            children: [
              SizedBox(
                width: 250,
                height: 250,
                child: CustomPaint(
                  painter: RingPainter(progress, _finished),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        FemtoClock(
                          femtoPartsFromDuration(_remaining, hours: true),
                          mainSize: 40,
                          fractionSize: 13,
                        ),
                        Text(
                          _finished
                              ? "Time's up"
                              : (_running ? 'Running' : 'Ready'),
                          style: TextStyle(
                              color: _finished ? AppColors.high : AppColors.muted,
                              fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton.filledTonal(
                    onPressed: _reset,
                    iconSize: 26,
                    style: IconButton.styleFrom(
                      backgroundColor: AppColors.accentSoft,
                      foregroundColor: AppColors.accent,
                      padding: const EdgeInsets.all(16),
                    ),
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                  const SizedBox(width: 24),
                  IconButton.filled(
                    onPressed: _running ? _pause : _start,
                    iconSize: 34,
                    style: IconButton.styleFrom(
                      backgroundColor: AppColors.accent,
                      padding: const EdgeInsets.all(22),
                    ),
                    icon: Icon(
                      _running ? Icons.pause_rounded : Icons.play_arrow_rounded,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final m in _presets)
              ChoiceChip(
                label: Text('$m min'),
                selected: _total == Duration(minutes: m),
                showCheckmark: false,
                selectedColor: AppColors.accentSoft,
                backgroundColor: Theme.of(context).colorScheme.surface.withOpacity(0.82),
                side: BorderSide.none,
                onSelected: (_) => _setTotal(Duration(minutes: m)),
              ),
            ActionChip(
              avatar: const Icon(Icons.edit_rounded, size: 16),
              label: const Text('Custom'),
              backgroundColor: Theme.of(context).colorScheme.surface.withOpacity(0.82),
              side: BorderSide.none,
              onPressed: _custom,
            ),
          ],
        ),
      ],
    );
  }
}

class TimerScreen extends StatefulWidget {
  const TimerScreen({super.key});

  @override
  State<TimerScreen> createState() => _TimerScreenState();
}

class _TimerScreenState extends State<TimerScreen> {
  int _mode = 0; // 0 = timer, 1 = stopwatch, 2 = focus (Pomodoro)

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Row(
            children: [
              const Expanded(
                child: Text('Timer',
                    style: TextStyle(fontSize: 32, fontWeight: FontWeight.w800)),
              ),
              SegmentedButton<int>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: 0, label: Text('Timer')),
                  ButtonSegment(value: 1, label: Text('Stopwatch')),
                  ButtonSegment(value: 2, label: Text('Focus')),
                ],
                selected: {_mode},
                onSelectionChanged: (v) => setState(() => _mode = v.first),
                style: SegmentedButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.surface.withOpacity(0.72),
                  selectedBackgroundColor: AppColors.accentSoft,
                  selectedForegroundColor: AppColors.accent,
                  foregroundColor: AppColors.muted,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: IndexedStack(
            index: _mode,
            children: const [TimerPane(), StopwatchPane(), FocusPane()],
          ),
        ),
      ],
    );
  }
}
