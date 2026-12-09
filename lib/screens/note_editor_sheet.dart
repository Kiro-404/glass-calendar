import 'dart:async';
import 'package:flutter/material.dart' hide Text;
import '../widgets/text.dart';
import 'package:intl/intl.dart';
import '../models/cal_event.dart';
import '../models/note.dart';
import '../services/card_store.dart';
import '../services/chat_bridge.dart';
import '../services/event_store.dart';
import '../services/flashcard_ai.dart';
import '../services/gemini_service.dart';
import '../services/l10n.dart';
import '../services/note_store.dart';
import '../services/settings_store.dart';
import '../theme/app_theme.dart';
import '../widgets/course_picker.dart';
import '../widgets/glass_card.dart';

Future<void> showNoteEditor(BuildContext context, {Note? note, int? courseId, String? initialBody}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) =>
        NoteEditorSheet(note: note, courseId: courseId, initialBody: initialBody),
  );
}

class NoteEditorSheet extends StatefulWidget {
  final Note? note;

  /// Preselects the course / starting text for a NEW note.
  final int? courseId;
  final String? initialBody;
  const NoteEditorSheet({super.key, this.note, this.courseId, this.initialBody});

  @override
  State<NoteEditorSheet> createState() => _NoteEditorSheetState();
}

class _NoteEditorSheetState extends State<NoteEditorSheet> {
  late final TextEditingController _title;
  late final TextEditingController _body;
  late Set<int> _eventIds;
  late bool _important;
  late bool _lock;
  int? _courseId;
  bool _cardsBusy = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final n = widget.note;
    _title = TextEditingController(text: n?.title ?? '');
    _body = TextEditingController(text: n?.body ?? widget.initialBody ?? '');
    _courseId = n?.courseId ?? widget.courseId;
    _eventIds = {...?n?.eventIds}
        .where((id) => EventStore.instance.byId(id) != null)
        .toSet();
    _important = n?.important ?? false;
    _lock = n?.lockLinks ?? false;
  }

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _pickEvents() async {
    final now = DateTime.now();
    final cands = <(CalEvent, DateTime)>[];
    for (final e in EventStore.instance.all) {
      if (e.done || e.category == Category.birthday) continue;
      final next = e.nextStart(now);
      if (next != null) cands.add((e, next));
    }
    cands.sort((a, b) => a.$2.compareTo(b.$2));
    final chosen = {..._eventIds};

    final result = await showModalBottomSheet<Set<int>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: const EdgeInsets.all(12),
          child: GlassCard(
            radius: 28,
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Link to...',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                if (cands.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Text('No upcoming events to link yet.',
                        style: TextStyle(color: AppColors.muted)),
                  )
                else
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        for (final c in cands)
                          CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            controlAffinity: ListTileControlAffinity.leading,
                            activeColor: AppColors.accent,
                            value: chosen.contains(c.$1.id),
                            onChanged: (v) => setSheet(() {
                              if (v == true) {
                                if (chosen.length < 5) chosen.add(c.$1.id);
                              } else {
                                chosen.remove(c.$1.id);
                              }
                            }),
                            title: Text(c.$1.title,
                                maxLines: 1, overflow: TextOverflow.ellipsis),
                            subtitle: Text(
                              '${c.$1.category.label} · ${DateFormat('EEE d MMM HH:mm').format(c.$2)}',
                              style: const TextStyle(fontSize: 12.5),
                            ),
                          ),
                      ],
                    ),
                  ),
                const SizedBox(height: 8),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: FilledButton(
                    onPressed: () => Navigator.pop(ctx, chosen),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.accent,
                      padding:
                          const EdgeInsets.symmetric(horizontal: 28, vertical: 12),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16)),
                    ),
                    child: const Text('Done'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (result != null) {
      setState(() {
        _eventIds = result;
        _lock = true; // the user chose; the AI will not change the links
      });
    }
  }

  void _fail() {
    if (!mounted) return;
    setState(() => _busy = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content:
            Text(tr('Something went wrong. Check your connection and try again.'))));
  }

  Future<void> _save({bool askAi = false}) async {
    final title = _title.text.trim();
    final body = _body.text.trim();
    if ((title.isEmpty && body.isEmpty) || _busy) return;
    setState(() => _busy = true);

    try {
      final store = NoteStore.instance;
      final old = widget.note;
      final now = DateTime.now();
      final textChanged = old == null || old.title != title || old.body != body;

      final n = Note(
        id: old?.id ?? store.newId(),
        title: title,
        body: body,
        createdAt: old?.createdAt ?? now,
        updatedAt: textChanged ? now : old!.updatedAt,
        eventIds: _eventIds.toList(),
        courseId: _courseId,
        important: _important,
        lockLinks: _lock,
        summary: textChanged ? '' : old!.summary,
        keyPoints: textChanged ? const [] : old!.keyPoints,
      );
      await store.upsert(n);
      if (textChanged) unawaited(store.analyze(n.id));

      if (!mounted) return;
      Navigator.pop(context);

      if (askAi) {
        final linked = _eventIds
            .map(EventStore.instance.byId)
            .whereType<CalEvent>()
            .map((e) => e.title)
            .join(', ');
        ChatBridge.instance.ask(L10n.isAr
            ? 'دي ملاحظتي "${n.displayTitle}":\n$body\n\n'
                '${linked.isEmpty ? '' : 'مرتبطة بـ: $linked.\n'}'
                'ساعدني أفهمها واسألني فيها.'
            : 'Here is my note "${n.displayTitle}":\n$body\n\n'
                '${linked.isEmpty ? '' : 'It relates to: $linked.\n'}'
                'Help me understand it and quiz me on it.');
      }
    } catch (_) {
      _fail();
    }
  }

  Future<void> _makeCards() async {
    final base = widget.note;
    if (base == null) return;
    setState(() => _cardsBusy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final current = base.copyWith(title: _title.text.trim(), body: _body.text.trim());
      final cards = await FlashcardAi.generate(current);
      if (cards.isEmpty) {
        messenger.showSnackBar(SnackBar(content: Text(tr('Nothing to turn into flashcards yet.'))));
      } else {
        await CardStore.instance.replaceForNote(base.id, cards);
        messenger.showSnackBar(SnackBar(
            content: Text(L10n.isAr
                ? 'تم إنشاء ${cards.length} بطاقة'
                : 'Created ${cards.length} flashcards')));
      }
    } on GeminiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      messenger.showSnackBar(SnackBar(
          content: Text(tr('Something went wrong. Check your connection and try again.'))));
    } finally {
      if (mounted) setState(() => _cardsBusy = false);
    }
  }

  Future<void> _delete() async {
    final old = widget.note;
    if (old == null || _busy) return;
    setState(() => _busy = true);
    try {
      await NoteStore.instance.remove(old.id);
      if (mounted) Navigator.pop(context);
    } catch (_) {
      _fail();
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    final summary = widget.note?.summary;
    final noKey = !SettingsStore.instance.hasAi;

    return Padding(
      padding: EdgeInsets.fromLTRB(12, 12, 12, 12 + bottom),
      child: GlassCard(
        radius: 30,
        padding: const EdgeInsets.all(20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.note == null ? 'New note' : 'Edit note',
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              const SizedBox(height: 14),
              TextField(
                controller: _title,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(hintText: tr('Title (optional)')),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _body,
                autofocus: widget.note == null,
                minLines: 5,
                maxLines: 12,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  hintText: tr('Anything to remember: what the doctor said, formulas, ideas...'),
                ),
              ),
              if (summary != null && summary.trim().isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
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
                      Expanded(child: Text(summary.trim())),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),
              const Text('Linked to',
                  style: TextStyle(fontSize: 12.5, color: AppColors.muted)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final id in _eventIds)
                    if (EventStore.instance.byId(id) != null)
                      InputChip(
                        label: Text(EventStore.instance.byId(id)!.title),
                        backgroundColor: Theme.of(context).colorScheme.surface.withOpacity(0.72),
                        side: BorderSide.none,
                        onDeleted: () => setState(() {
                          _eventIds.remove(id);
                          _lock = true;
                        }),
                      ),
                  ActionChip(
                    avatar: const Icon(Icons.link_rounded, size: 16),
                    label: const Text('Link to event'),
                    backgroundColor: AppColors.accentSoft,
                    side: BorderSide.none,
                    onPressed: _pickEvents,
                  ),
                ],
              ),
              CoursePicker(
                  value: _courseId, onChanged: (v) => setState(() => _courseId = v)),
              const SizedBox(height: 4),
              Text(
                noKey
                    ? 'Add your Gemini key in Settings so the AI can link this note and remind you.'
                    : (_lock
                        ? 'Links are set by you.'
                        : 'The AI links this note to the right exam when you save.'),
                style: const TextStyle(fontSize: 12, color: AppColors.muted),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _important,
                activeColor: AppColors.high,
                onChanged: (v) => setState(() => _important = v),
                title: const Text('High-yield',
                    style: TextStyle(fontWeight: FontWeight.w600)),
                subtitle: const Text(
                    'Reminds you the night before and again just before',
                    style: TextStyle(fontSize: 12.5)),
                secondary: Icon(Icons.flag_rounded,
                    color: _important ? AppColors.high : AppColors.faint),
              ),
              if (widget.note != null && !noKey) ...[
                const SizedBox(height: 4),
                Row(
                  children: [
                    OutlinedButton.icon(
                      onPressed: _cardsBusy ? null : _makeCards,
                      icon: _cardsBusy
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.style_rounded, size: 18),
                      label: Text(CardStore.instance.forNote(widget.note!.id).isEmpty
                          ? 'Make flashcards'
                          : 'Regenerate flashcards'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.accent,
                        side: const BorderSide(color: AppColors.accent),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      '${CardStore.instance.forNote(widget.note!.id).length} ${tr('cards')}',
                      style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 6),
              Row(
                children: [
                  if (widget.note != null)
                    IconButton(
                      onPressed: _busy ? null : _delete,
                      tooltip: tr('Delete'),
                      icon: const Icon(Icons.delete_outline_rounded,
                          color: AppColors.high),
                    ),
                  const Spacer(),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : () => _save(askAi: true),
                    icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                    label: const Text('Ask AI'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.accent,
                      side: const BorderSide(color: AppColors.accent),
                      padding:
                          const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _busy ? null : _save,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.accent,
                      padding:
                          const EdgeInsets.symmetric(horizontal: 26, vertical: 12),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16)),
                    ),
                    child: _busy
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white))
                        : const Text('Save'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
