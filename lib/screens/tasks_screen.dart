import 'dart:async';
import 'package:flutter/material.dart' hide Text;
import '../widgets/text.dart';
import 'package:intl/intl.dart';
import '../models/cal_event.dart';
import '../services/card_store.dart';
import '../services/chat_bridge.dart';
import '../services/l10n.dart';
import '../services/event_store.dart';
import '../services/note_store.dart';
import '../services/task_ranking.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/chips.dart';
import '../widgets/event_tile.dart';
import '../widgets/glass_card.dart';
import '../widgets/star_button.dart';
import 'event_editor_sheet.dart';
import 'study_screen.dart';
import 'weekly_review_sheet.dart';

class TasksScreen extends StatefulWidget {
  const TasksScreen({super.key});

  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  final _store = EventStore.instance;
  int _mode = 0; // 0 = focus queue, 1 = list
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    _store.addListener(_refresh);
    NoteStore.instance.addListener(_refresh);
    _clock = Timer.periodic(const Duration(seconds: 30), (_) => _refresh());
  }

  @override
  void dispose() {
    _clock?.cancel();
    _store.removeListener(_refresh);
    NoteStore.instance.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final ranked = rankTasks(_store.all, now);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(
            children: [
              const Expanded(
                child: Text('Tasks',
                    style: TextStyle(fontSize: 32, fontWeight: FontWeight.w800)),
              ),
              IconButton(
                tooltip: tr('Weekly review'),
                onPressed: () => showWeeklyReview(context),
                icon: const Icon(Icons.insights_rounded, color: AppColors.muted),
              ),
              SegmentedButton<int>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: 0, label: Text('Focus')),
                  ButtonSegment(value: 1, label: Text('List')),
                ],
                selected: {_mode},
                onSelectionChanged: (s) => setState(() => _mode = s.first),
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
        Expanded(child: _mode == 0 ? _focus(ranked, now) : _list(now)),
      ],
    );
  }

  Widget _empty() => ListView(
        padding: const EdgeInsets.fromLTRB(16, 40, 16, 120),
        children: const [
          GlassCard(
            padding: EdgeInsets.symmetric(vertical: 36, horizontal: 24),
            child: Column(
              children: [
                Icon(Icons.task_alt_rounded, size: 44, color: AppColors.mint),
                SizedBox(height: 12),
                Text('All clear',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                SizedBox(height: 4),
                Text('Exams, assignments and tasks you add will line up here.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.muted)),
              ],
            ),
          ),
        ],
      );

  Widget _focus(List<CalEvent> ranked, DateTime now) {
    if (ranked.isEmpty) return _empty();
    final first = ranked.first;
    final rest = ranked.skip(1).take(12).toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 130),
      children: [
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 300),
          child: KeyedSubtree(
            key: ValueKey(first.id),
            child: _Hero(event: first, now: now),
          ),
        ),
        if (rest.isNotEmpty) ...[
          const SizedBox(height: 24),
          const SectionLabel('UP NEXT'),
          const SizedBox(height: 10),
          for (var i = 0; i < rest.length; i++)
            _QueueTile(index: i + 2, event: rest[i], now: now),
        ],
      ],
    );
  }

  Widget _list(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final open = _store.all
        .where((e) => e.needsCompletion && !e.done && e.repeat == Repeat.none)
        .toList()
      ..sort((a, b) => a.start.compareTo(b.start));
    final done = _store.all.where((e) => e.needsCompletion && e.done).toList()
      ..sort((a, b) => b.start.compareTo(a.start));

    final pinned = open.where((e) => e.pinned).toList();
    final rest = open.where((e) => !e.pinned).toList();

    final groups = <String, List<CalEvent>>{
      'OVERDUE': [],
      'TODAY': [],
      'TOMORROW': [],
      'THIS WEEK': [],
      'LATER': [],
    };
    for (final e in rest) {
      final d = DateTime(e.start.year, e.start.month, e.start.day);
      final diff = d.difference(today).inDays;
      if (e.start.isBefore(now) && diff <= 0 && e.start.isBefore(now)) {
        groups['OVERDUE']!.add(e);
      } else if (diff <= 0) {
        groups['TODAY']!.add(e);
      } else if (diff == 1) {
        groups['TOMORROW']!.add(e);
      } else if (diff < 7) {
        groups['THIS WEEK']!.add(e);
      } else {
        groups['LATER']!.add(e);
      }
    }

    if (open.isEmpty && done.isEmpty) return _empty();

    Widget section(String title, List<CalEvent> items, {bool showDate = true}) {
      if (items.isEmpty) return const SizedBox.shrink();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 8),
          SectionLabel(title),
          const SizedBox(height: 10),
          for (final e in items) EventTile(event: e, showDate: showDate),
        ],
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 130),
      children: [
        section('PINNED', pinned),
        for (final entry in groups.entries) section(entry.key, entry.value),
        section('COMPLETED', done.take(10).toList()),
      ],
    );
  }
}

class _Hero extends StatelessWidget {
  final CalEvent event;
  final DateTime now;
  const _Hero({required this.event, required this.now});

  @override
  Widget build(BuildContext context) {
    final overdue = event.start.isBefore(now);
    final notes = NoteStore.instance.forEvent(event.id);
    final cards = CardStore.instance.forEvent(event.id);
    return GlassCard(
      radius: 32,
      padding: const EdgeInsets.fromLTRB(22, 18, 14, 20),
      onTap: () => showEventEditor(context, event: event),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const SectionLabel('DO THIS FIRST'),
              const Spacer(),
              StarButton(event: event),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 4),
                Text(event.title,
                    style: const TextStyle(
                        fontSize: 27, fontWeight: FontWeight.w800, height: 1.15)),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    InfoChip(
                      icon: Icons.schedule_rounded,
                      label: dueLabel(event.start, now),
                      color: overdue ? AppColors.high : AppColors.accent,
                    ),
                    PriorityChip(event.priority),
                    InfoChip(
                      icon: categoryIcon(event.category),
                      label: event.category.label,
                      color: AppColors.muted,
                    ),
                    if (event.pinned)
                      const InfoChip(
                          icon: Icons.star_rounded,
                          label: 'Pinned',
                          color: AppColors.gold),
                  ],
                ),
                const SizedBox(height: 10),
                Text(DateFormat('EEE, d MMM · HH:mm').format(event.start),
                    style: const TextStyle(color: AppColors.muted)),
                if (notes.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.accentSoft,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.sticky_note_2_rounded,
                                size: 16, color: AppColors.accent),
                            SizedBox(width: 6),
                            Text('REMEMBER',
                                style: TextStyle(
                                    fontSize: 11.5,
                                    letterSpacing: 1.1,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.accent)),
                          ],
                        ),
                        const SizedBox(height: 8),
                        for (final n in notes.take(3))
                          Padding(
                            padding: const EdgeInsets.only(bottom: 5),
                            child: Text(
                              '${n.important ? '⚑ ' : '• '}${n.gist}',
                              style: const TextStyle(fontSize: 14, height: 1.3),
                            ),
                          ),
                        Wrap(
                          spacing: 16,
                          children: [
                            TextButton.icon(
                              onPressed: () => ChatBridge.instance.ask(L10n.isAr
                                  ? 'ساعدني أذاكر "${event.title}". استخدم ملاحظاتي واسألني.'
                                  : 'Help me prepare for "${event.title}". Use my notes and quiz me.'),
                              icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                              label: const Text('Review with AI'),
                              style: TextButton.styleFrom(
                                foregroundColor: AppColors.accent,
                                padding: EdgeInsets.zero,
                                minimumSize: const Size(0, 32),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                            ),
                            if (cards.isNotEmpty)
                              TextButton.icon(
                                onPressed: () => Navigator.of(context).push(
                                  MaterialPageRoute(
                                      builder: (_) => StudyScreen(eventId: event.id)),
                                ),
                                icon: const Icon(Icons.style_rounded, size: 16),
                                label: const Text('Flashcards'),
                                style: TextButton.styleFrom(
                                  foregroundColor: AppColors.accent,
                                  padding: EdgeInsets.zero,
                                  minimumSize: const Size(0, 32),
                                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () => EventStore.instance.toggleDone(event.id, day: event.occurrenceDay),
                    icon: const Icon(Icons.check_rounded),
                    label: const Text('Mark as done'),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.accent,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18)),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _QueueTile extends StatelessWidget {
  final int index;
  final CalEvent event;
  final DateTime now;
  const _QueueTile({required this.index, required this.event, required this.now});

  @override
  Widget build(BuildContext context) {
    final overdue = event.start.isBefore(now);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassCard(
        radius: 22,
        padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
        onTap: () => showEventEditor(context, event: event),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: priorityColor(event.priority).withOpacity(0.14),
                shape: BoxShape.circle,
              ),
              child: Text('$index',
                  style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: priorityColor(event.priority))),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(event.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style:
                          const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(
                    '${dueLabel(event.start, now)} · ${event.category.label}',
                    style: TextStyle(
                        fontSize: 12.5,
                        color: overdue ? AppColors.high : AppColors.muted),
                  ),
                ],
              ),
            ),
            StarButton(event: event),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: tr('Mark as done'),
              onPressed: () => EventStore.instance.toggleDone(event.id, day: event.occurrenceDay),
              icon: const Icon(Icons.check_circle_outline_rounded,
                  color: AppColors.mint, size: 26),
            ),
          ],
        ),
      ),
    );
  }
}
