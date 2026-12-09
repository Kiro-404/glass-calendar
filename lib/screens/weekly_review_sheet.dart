import 'package:flutter/material.dart' hide Text;
import '../services/gemini_service.dart';
import '../services/l10n.dart';
import '../services/settings_store.dart';
import '../services/weekly_stats.dart';
import '../theme/app_theme.dart';
import '../widgets/chips.dart';
import '../widgets/glass_card.dart';
import '../widgets/text.dart';

Future<void> showWeeklyReview(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _WeeklySheet(),
  );
}

class _WeeklySheet extends StatefulWidget {
  const _WeeklySheet();

  @override
  State<_WeeklySheet> createState() => _WeeklySheetState();
}

class _WeeklySheetState extends State<_WeeklySheet> {
  late final WeeklyStats _s = WeeklyStats.compute(DateTime.now());
  String? _insight;
  String? _error;
  bool _busy = false;

  Future<void> _ask() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final t = await WeeklyAi.insight(_s);
      if (mounted) setState(() => _insight = t);
    } on GeminiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = tr('Something went wrong. Check your connection and try again.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    return Padding(
      padding: const EdgeInsets.all(12),
      child: GlassCard(
        radius: 30,
        padding: const EdgeInsets.all(20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Weekly review',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              const Text('The last 7 days',
                  style: TextStyle(color: AppColors.muted)),
              const SizedBox(height: 16),
              Row(
                children: [
                  _Stat(
                      value: '${s.completed.length}',
                      label: 'Completed',
                      color: AppColors.mint,
                      icon: Icons.check_circle_rounded),
                  const SizedBox(width: 10),
                  _Stat(
                      value: '${s.overdue.length}',
                      label: 'Overdue',
                      color: AppColors.high,
                      icon: Icons.warning_amber_rounded),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  _Stat(
                      value: '${s.focusMinutes}',
                      label: 'Focus minutes',
                      color: AppColors.accent,
                      icon: Icons.timer_rounded),
                  const SizedBox(width: 10),
                  _Stat(
                      value: '${s.notesAdded}',
                      label: 'Notes added',
                      color: AppColors.gold,
                      icon: Icons.sticky_note_2_rounded),
                ],
              ),
              if (s.upcomingExams.isNotEmpty) ...[
                const SizedBox(height: 18),
                const SectionLabel('EXAMS THIS WEEK'),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final e in s.upcomingExams)
                      InfoChip(
                          icon: Icons.school_rounded,
                          label: e.title.length > 28
                              ? '${e.title.substring(0, 28)}…'
                              : e.title,
                          color: AppColors.high),
                  ],
                ),
              ],
              const SizedBox(height: 18),
              if (_insight != null)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.accentSoft,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.auto_awesome_rounded,
                          size: 18, color: AppColors.accent),
                      const SizedBox(width: 10),
                      Expanded(
                          child: Text(_insight!,
                              style: const TextStyle(height: 1.4, fontSize: 14.5))),
                    ],
                  ),
                )
              else if (SettingsStore.instance.hasAi)
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _busy ? null : _ask,
                    icon: _busy
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.auto_awesome_rounded, size: 18),
                    label: const Text('Get an AI summary'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.accent,
                      side: const BorderSide(color: AppColors.accent),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16)),
                    ),
                  ),
                ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(_error!,
                    style: const TextStyle(color: AppColors.high, fontSize: 13)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String value;
  final String label;
  final Color color;
  final IconData icon;
  const _Stat({
    required this.value,
    required this.label,
    required this.color,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: color.withOpacity(0.10),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(height: 8),
            Text(value,
                style: TextStyle(
                    fontSize: 28, fontWeight: FontWeight.w800, color: color)),
            Text(label,
                style: const TextStyle(fontSize: 12.5, color: AppColors.muted)),
          ],
        ),
      ),
    );
  }
}
