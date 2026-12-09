import 'package:flutter/material.dart' hide Text;
import '../widgets/text.dart';
import '../services/l10n.dart';
import 'package:intl/intl.dart';
import '../models/cal_event.dart';
import '../models/note.dart';
import '../services/card_store.dart';
import '../services/event_store.dart';
import '../services/note_store.dart';
import '../theme/app_theme.dart';
import '../widgets/chips.dart';
import '../widgets/glass_card.dart';
import 'note_editor_sheet.dart';
import 'study_screen.dart';

class NotesScreen extends StatefulWidget {
  const NotesScreen({super.key});

  @override
  State<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends State<NotesScreen> {
  final _store = NoteStore.instance;
  final _search = TextEditingController();
  String _q = '';

  @override
  void initState() {
    super.initState();
    _store.addListener(_refresh);
    EventStore.instance.addListener(_refresh);
    CardStore.instance.addListener(_refresh);
  }

  @override
  void dispose() {
    _store.removeListener(_refresh);
    EventStore.instance.removeListener(_refresh);
    CardStore.instance.removeListener(_refresh);
    _search.dispose();
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final notes = _q.isEmpty ? _store.all : _store.search(_q);
    return Stack(
      children: [
        ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 140),
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text('Notes',
                      style: TextStyle(fontSize: 32, fontWeight: FontWeight.w800)),
                ),
                FilledButton.tonalIcon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const StudyScreen()),
                  ),
                  icon: const Icon(Icons.style_rounded, size: 18),
                  label: Text(() {
                    final due = CardStore.instance.due(DateTime.now()).length;
                    return due > 0 ? '$due cards due' : 'Study';
                  }()),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.accentSoft,
                    foregroundColor: AppColors.accent,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _search,
              onChanged: (v) => setState(() => _q = v),
              decoration: InputDecoration(
                hintText: tr('Search notes'),
                prefixIcon: Icon(Icons.search_rounded, color: AppColors.faint),
              ),
            ),
            const SizedBox(height: 16),
            if (notes.isEmpty)
              GlassCard(
                padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 24),
                child: Center(
                  child: Column(
                    children: [
                      const Icon(Icons.sticky_note_2_rounded,
                          size: 44, color: AppColors.accent),
                      const SizedBox(height: 12),
                      Text(_q.isEmpty ? 'No notes yet' : 'No matching notes',
                          style: const TextStyle(
                              fontSize: 18, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 4),
                      const Text(
                        'Save what a teacher says or anything to remember. The AI links it to the right exam and reminds you in time.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppColors.muted),
                      ),
                    ],
                  ),
                ),
              ),
            for (final n in notes) _NoteCard(note: n),
          ],
        ),
        PositionedDirectional(
          end: 20,
          bottom: 100,
          child: FloatingActionButton(
            heroTag: null,
            onPressed: () => showNoteEditor(context),
            backgroundColor: AppColors.accent,
            foregroundColor: Colors.white,
            elevation: 3,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            child: const Icon(Icons.edit_rounded),
          ),
        ),
      ],
    );
  }
}

class _NoteCard extends StatelessWidget {
  final Note note;
  const _NoteCard({required this.note});

  @override
  Widget build(BuildContext context) {
    final messenger = ScaffoldMessenger.of(context);
    final now = DateTime.now();
    final analyzing = NoteStore.instance.isAnalyzing(note.id);
    final events = note.eventIds
        .map(EventStore.instance.byId)
        .whereType<CalEvent>()
        .toList();

    String clip(String t) => t.length > 26 ? '${t.substring(0, 26)}…' : t;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Dismissible(
        key: ValueKey('note-${note.id}'),
        direction: DismissDirection.endToStart,
        onDismissed: (_) {
          final removed = note;
          NoteStore.instance.remove(removed.id);
          messenger.showSnackBar(SnackBar(
            content: const Text('Note deleted'),
            action: SnackBarAction(
              label: tr('Undo'),
              textColor: Colors.white,
              onPressed: () => NoteStore.instance.upsert(removed),
            ),
          ));
        },
        background: Container(
          alignment: AlignmentDirectional.centerEnd,
          padding: const EdgeInsetsDirectional.only(end: 24),
          child: const Icon(Icons.delete_outline_rounded, color: AppColors.high),
        ),
        child: GlassCard(
          radius: 24,
          padding: const EdgeInsets.all(16),
          onTap: () => showNoteEditor(context, note: note),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(note.displayTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 16.5, fontWeight: FontWeight.w700)),
                  ),
                  if (analyzing)
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: AppColors.accent),
                    )
                  else if (note.important)
                    const Icon(Icons.flag_rounded, size: 20, color: AppColors.high),
                ],
              ),
              if (note.body.trim().isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(note.body.trim(),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: AppColors.muted, height: 1.35, fontSize: 14)),
              ],
              if (note.hasSummary) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.accentSoft,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.auto_awesome_rounded,
                          size: 16, color: AppColors.accent),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(note.summary!.trim(),
                            style: const TextStyle(
                                fontSize: 13.5, color: AppColors.ink, height: 1.3)),
                      ),
                    ],
                  ),
                ),
              ],
              if (events.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final e in events)
                      InfoChip(
                        icon: categoryIcon(e.category),
                        label:
                            '${clip(e.title)} · ${DateFormat('d MMM').format(e.nextStart(now) ?? e.start)}',
                        color: categoryColor(e.category),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
