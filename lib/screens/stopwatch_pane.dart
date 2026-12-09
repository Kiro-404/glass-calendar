import 'dart:async';
import 'dart:ui' show FontFeature;
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/widgets.dart' as w show Text;
import '../widgets/text.dart';
import 'package:flutter/services.dart';
import '../services/l10n.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/femto_clock.dart';
import '../widgets/glass_card.dart';

/// Counts up from zero the moment you press start: seconds plus a
/// femtosecond (10^-15 s) fraction. The reading comes straight from the
/// platform's raw monotonic ticks (1 ns per tick on Android), so the digits
/// below one tick are zero — the display format is femtoseconds, the real
/// resolution is the phone's clock.
class StopwatchPane extends StatefulWidget {
  const StopwatchPane({super.key});

  @override
  State<StopwatchPane> createState() => _StopwatchPaneState();
}

class _StopwatchPaneState extends State<StopwatchPane> {
  final Stopwatch _sw = Stopwatch();
  Timer? _ticker;
  final List<int> _laps = []; // raw ticks

  bool get _running => _sw.isRunning;

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  void _toggle() {
    if (_sw.isRunning) {
      _sw.stop();
      _ticker?.cancel();
    } else {
      HapticFeedback.lightImpact();
      _sw.start();
      // A fast redraw (~60 times a second) so the digits keep moving
      // smoothly instead of jumping in visible steps.
      _ticker = Timer.periodic(
          const Duration(milliseconds: 16), (_) => setState(() {}));
    }
    setState(() {});
  }

  void _reset() {
    _ticker?.cancel();
    _sw.reset();
    _laps.clear();
    setState(() {});
  }

  void _lap() {
    if (!_running) return;
    HapticFeedback.selectionClick();
    setState(() => _laps.insert(0, _sw.elapsedTicks));
  }

  @override
  Widget build(BuildContext context) {
    final ticks = _sw.elapsedTicks;
    final idle = !_running && ticks == 0;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 130),
      children: [
        GlassCard(
          radius: 36,
          padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
          child: Column(
            children: [
              FemtoClock(
                femtoPartsFromTicks(ticks, Stopwatch.frequency, hours: true),
                mainSize: 54,
                fractionSize: 17,
              ),
              Text(
                _running ? 'Running' : (idle ? 'Ready' : 'Paused'),
                style: const TextStyle(
                    color: AppColors.muted, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton.filledTonal(
                    onPressed: _running ? _lap : (idle ? null : _reset),
                    iconSize: 26,
                    style: IconButton.styleFrom(
                      backgroundColor: AppColors.accentSoft,
                      foregroundColor: AppColors.accent,
                      padding: const EdgeInsets.all(16),
                    ),
                    icon: Icon(
                        _running ? Icons.flag_rounded : Icons.refresh_rounded),
                  ),
                  const SizedBox(width: 24),
                  IconButton.filled(
                    onPressed: _toggle,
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
        if (_laps.isNotEmpty) ...[
          const SizedBox(height: 20),
          GlassCard(
            radius: 24,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < _laps.length; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        Text('${tr('Lap')} ${_laps.length - i}',
                            style: const TextStyle(color: AppColors.muted)),
                        const Spacer(),
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: w.Text(
                            femtoPartsFromTicks(_laps[i], Stopwatch.frequency,
                                    hours: true)
                                .toString(),
                            style: const TextStyle(
                                fontSize: 13,
                                fontFeatures: [FontFeature.tabularFigures()]),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
