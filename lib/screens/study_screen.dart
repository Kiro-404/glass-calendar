import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../models/flashcard.dart';
import '../services/card_store.dart';
import '../services/l10n.dart';
import '../services/study_plan.dart';
import '../theme/app_theme.dart';
import '../widgets/chips.dart';
import '../widgets/glass_background.dart';
import '../widgets/glass_card.dart';
import '../widgets/text.dart';

/// Flashcard review (simple spaced repetition) plus the study plan.
class StudyScreen extends StatefulWidget {
  /// Only cards that belong to notes linked to this event.
  final int? eventId;
  const StudyScreen({super.key, this.eventId});

  @override
  State<StudyScreen> createState() => _StudyScreenState();
}

class _StudyScreenState extends State<StudyScreen> {
  late final List<Flashcard> _queue;
  int _index = 0;
  bool _showAnswer = false;
  int _known = 0;
  int _missed = 0;

  @override
  void initState() {
    super.initState();
    _queue = CardStore.instance.due(DateTime.now(), eventId: widget.eventId);
  }

  Future<void> _answer(bool correct) async {
    final card = _queue[_index];
    HapticFeedback.selectionClick();
    await CardStore.instance.record(card.id, correct);
    setState(() {
      if (correct) {
        _known++;
      } else {
        _missed++;
        _queue.add(card); // see it again before the session ends
      }
      _index++;
      _showAnswer = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final total = _queue.length;
    final finished = _index >= total;
    final plan = StudyPlan.upcoming(DateTime.now()).take(8).toList();

    return GlassBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          title: const Text('Study', style: TextStyle(fontWeight: FontWeight.w800)),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
          children: [
            if (total == 0)
              const GlassCard(
                padding: EdgeInsets.symmetric(vertical: 32, horizontal: 22),
                child: Column(
                  children: [
                    Icon(Icons.style_rounded, size: 44, color: AppColors.accent),
                    SizedBox(height: 12),
                    Text('No cards due',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                    SizedBox(height: 6),
                    Text(
                      'Open a note and tap "Make flashcards". Cards you miss come back sooner.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.muted),
                    ),
                  ],
                ),
              )
            else if (!finished) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: _index / total,
                  minHeight: 8,
                  color: AppColors.accent,
                  backgroundColor: AppColors.accentSoft,
                ),
              ),
              const SizedBox(height: 6),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Text('${_index + 1} / $total',
                    style: const TextStyle(color: AppColors.muted)),
              ),
              const SizedBox(height: 8),
              GlassCard(
                radius: 32,
                padding: const EdgeInsets.all(26),
                onTap: () => setState(() => _showAnswer = !_showAnswer),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 220),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    child: Column(
                      key: ValueKey('${_queue[_index].id}-$_showAnswer'),
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SectionLabel(_showAnswer ? 'ANSWER' : 'QUESTION'),
                        const SizedBox(height: 14),
                        Text(
                          _showAnswer ? _queue[_index].a : _queue[_index].q,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: _showAnswer ? 22 : 24,
                            fontWeight: FontWeight.w700,
                            height: 1.3,
                            color: _showAnswer ? AppColors.accent : AppColors.ink,
                          ),
                        ),
                        if (!_showAnswer) ...[
                          const SizedBox(height: 18),
                          const Text('Tap to reveal',
                              style: TextStyle(color: AppColors.faint, fontSize: 13)),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (_showAnswer)
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.tonalIcon(
                        onPressed: () => _answer(false),
                        icon: const Icon(Icons.close_rounded),
                        label: const Text("Didn't know"),
                        style: FilledButton.styleFrom(
                          backgroundColor: Theme.of(context).colorScheme.errorContainer,
                          foregroundColor: Theme.of(context).colorScheme.onErrorContainer,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(18)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () => _answer(true),
                        icon: const Icon(Icons.check_rounded),
                        label: const Text('Knew it'),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.mint,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(18)),
                        ),
                      ),
                    ),
                  ],
                ),
            ] else
              GlassCard(
                radius: 32,
                padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 22),
                child: Column(
                  children: [
                    const Icon(Icons.emoji_events_rounded,
                        size: 48, color: AppColors.gold),
                    const SizedBox(height: 12),
                    const Text('Session complete',
                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    Text(
                      L10n.isAr
                          ? 'عرفت $_known، ونسيت $_missed'
                          : 'Knew $_known · Missed $_missed',
                      style: const TextStyle(color: AppColors.muted),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 28),
            const SectionLabel('STUDY PLAN'),
            const SizedBox(height: 10),
            if (plan.isEmpty)
              const GlassCard(
                child: Text(
                  'Link notes to an exam and your revision sessions appear here.',
                  style: TextStyle(color: AppColors.muted),
                ),
              ),
            for (final s in plan)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: GlassCard(
                  radius: 22,
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: AppColors.accentSoft,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Icon(Icons.event_note_rounded,
                            color: AppColors.accent),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(s.event.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700, fontSize: 15.5)),
                            const SizedBox(height: 2),
                            Text(
                              '${DateFormat('EEE d MMM · HH:mm').format(s.when)} · ${StudyPlan.bodyFor(s)}',
                              style: const TextStyle(
                                  fontSize: 12.5, color: AppColors.muted),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
