import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:speech_to_text/speech_to_text.dart';
import '../models/cal_event.dart';
import '../models/course.dart';
import '../models/inbox_item.dart';
import '../models/note.dart';
import '../services/academic_store.dart';
import '../services/event_store.dart';
import '../services/gemini_service.dart';
import '../services/inbox_ai.dart';
import '../services/inbox_store.dart';
import '../services/l10n.dart';
import '../services/note_store.dart';
import '../services/settings_store.dart';
import '../theme/app_theme.dart';
import '../widgets/glass_card.dart';
import '../widgets/text.dart';

/// Quick capture. Drop in text, a photo, a PDF or a voice note now; file it
/// later. The AI only PROPOSES; nothing is created until the person approves.
class InboxScreen extends StatefulWidget {
  const InboxScreen({super.key});
  @override
  State<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends State<InboxScreen> {
  final _input = TextEditingController();
  final _stt = SpeechToText();
  bool _listening = false;
  final _busy = <int>{};

  @override
  void dispose() {
    _stt.cancel();
    _input.dispose();
    super.dispose();
  }

  void _snack(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _addText() async {
    final t = _input.text.trim();
    if (t.isEmpty) return;
    _input.clear();
    await InboxStore.instance.addText(t);
  }

  Future<void> _pickImage(ImageSource s) async {
    try {
      final x = await ImagePicker().pickImage(source: s, maxWidth: 2000, imageQuality: 85);
      if (x == null) return;
      final p = x.path.toLowerCase();
      await InboxStore.instance.addFile(
        bytes: await x.readAsBytes(),
        name: x.name,
        mime: p.endsWith('.png') ? 'image/png' : (p.endsWith('.webp') ? 'image/webp' : 'image/jpeg'),
        kind: InboxKind.image,
      );
    } catch (_) {
      if (mounted) _snack('Could not open the camera or gallery.');
    }
  }

  Future<void> _pickPdf() async {
    try {
      final r = await FilePicker.platform
          .pickFiles(type: FileType.custom, allowedExtensions: ['pdf'], withData: true);
      final f = r?.files.single;
      if (f == null || f.bytes == null) return;
      if (f.bytes!.length > GeminiService.maxInlineBytes) {
        if (mounted) _snack('That file is too large to scan.');
        return;
      }
      await InboxStore.instance.addFile(
          bytes: f.bytes!, name: f.name, mime: 'application/pdf', kind: InboxKind.pdf);
    } catch (_) {
      if (mounted) _snack('Could not open that file.');
    }
  }

  Future<void> _toggleMic() async {
    if (_listening) {
      await _stt.stop();
      if (mounted) setState(() => _listening = false);
      return;
    }
    bool ok = false;
    try {
      ok = await _stt.initialize(
        onStatus: (s) {
          if ((s == 'done' || s == 'notListening') && mounted) {
            setState(() => _listening = false);
          }
        },
        onError: (_) {
          if (mounted) setState(() => _listening = false);
        },
      );
    } catch (_) {}
    if (!ok) {
      if (mounted) _snack('Voice input is not available on this device.');
      return;
    }
    String? localeId;
    try {
      final want = L10n.isAr ? 'ar' : 'en';
      final m = (await _stt.locales())
          .where((l) => l.localeId.toLowerCase().startsWith(want))
          .toList();
      if (m.isNotEmpty) localeId = m.first.localeId;
    } catch (_) {}
    if (!mounted) return;
    setState(() => _listening = true);
    await _stt.listen(
      localeId: localeId,
      listenFor: const Duration(seconds: 60),
      pauseFor: const Duration(seconds: 4),
      onResult: (r) async {
        if (!r.finalResult) return;
        final t = r.recognizedWords.trim();
        if (t.isNotEmpty) {
          await InboxStore.instance.addText(t, kind: InboxKind.voice);
        }
        if (mounted) setState(() => _listening = false);
      },
    );
  }

  Future<void> _organize(InboxItem item) async {
    if (!SettingsStore.instance.hasAi) {
      _snack('Add an AI key in Settings first.');
      return;
    }
    setState(() => _busy.add(item.id));
    try {
      final sug = await InboxAi.suggest(item);
      await InboxStore.instance.update(item.copyWith(suggestions: sug));
      if (!mounted) return;
      if (sug.isEmpty) {
        _snack('Nothing to file from this item.');
      } else {
        await _review(InboxStore.instance.byId(item.id) ?? item);
      }
    } catch (e) {
      if (mounted) {
        _snack(e is GeminiException
            ? e.message
            : 'Something went wrong. Check your connection and try again.');
      }
    } finally {
      if (mounted) setState(() => _busy.remove(item.id));
    }
  }

  Future<void> _review(InboxItem item) async {
    final applied = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ReviewSheet(item: item),
    );
    if (applied == true && mounted) _snack('Filed');
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: ListenableBuilder(
            listenable: InboxStore.instance,
            builder: (context, _) {
              final items = InboxStore.instance.all
                  .where((i) => i.status != InboxStatus.dismissed)
                  .toList();
              if (items.isEmpty) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(32),
                    child: Text(
                      'Your inbox is empty. Capture anything now (text, photo, PDF or voice) and file it later.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.muted, height: 1.4),
                    ),
                  ),
                );
              }
              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                itemCount: items.length,
                itemBuilder: (_, i) => _tile(items[i]),
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
          child: GlassCard(
            radius: 28,
            padding: const EdgeInsets.fromLTRB(12, 2, 4, 2),
            child: Row(
              children: [
                PopupMenuButton<String>(
                  tooltip: tr('Attach'),
                  icon: const Icon(Icons.attach_file_rounded, color: AppColors.muted),
                  onSelected: (v) {
                    if (v == 'camera') _pickImage(ImageSource.camera);
                    if (v == 'gallery') _pickImage(ImageSource.gallery);
                    if (v == 'pdf') _pickPdf();
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'camera', child: Text('Take a photo')),
                    PopupMenuItem(value: 'gallery', child: Text('Choose from gallery')),
                    PopupMenuItem(value: 'pdf', child: Text('Choose a PDF')),
                  ],
                ),
                Expanded(
                  child: TextField(
                    controller: _input,
                    minLines: 1,
                    maxLines: 4,
                    onSubmitted: (_) => _addText(),
                    decoration: InputDecoration(
                      hintText: tr('Capture something...'),
                      filled: false,
                      border: InputBorder.none,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: tr('Voice input'),
                  onPressed: _toggleMic,
                  icon: Icon(_listening ? Icons.mic_rounded : Icons.mic_none_rounded,
                      color: _listening ? AppColors.high : AppColors.muted),
                ),
                IconButton.filled(
                  onPressed: _addText,
                  style: IconButton.styleFrom(backgroundColor: AppColors.accent),
                  icon: const Icon(Icons.add_rounded, color: Colors.white),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  IconData _icon(InboxKind k) => switch (k) {
        InboxKind.text => Icons.notes_rounded,
        InboxKind.image => Icons.image_rounded,
        InboxKind.pdf => Icons.picture_as_pdf_rounded,
        InboxKind.voice => Icons.mic_rounded,
        InboxKind.document => Icons.description_rounded,
      };

  Widget _tile(InboxItem i) {
    final done = i.status == InboxStatus.processed;
    final label = i.text.isNotEmpty
        ? i.text
        : (i.filePath?.split('/').last.replaceFirst(RegExp(r'^\d+_'), '') ?? '');
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassCard(
        radius: 20,
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(done ? Icons.check_circle_rounded : _icon(i.kind),
                  color: done ? AppColors.mint : AppColors.accent),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600, height: 1.3)),
                  const SizedBox(height: 2),
                  Text(DateFormat('d MMM · HH:mm').format(i.createdAt),
                      style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                  if (!done)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: _busy.contains(i.id)
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2.5))
                          : Wrap(
                              spacing: 8,
                              children: [
                                ActionChip(
                                  avatar: const Icon(Icons.auto_awesome_rounded, size: 16),
                                  label: const Text('Organize with AI'),
                                  onPressed: () => _organize(i),
                                ),
                                if (i.suggestions.isNotEmpty)
                                  ActionChip(
                                    label: const Text('Review suggestions'),
                                    onPressed: () => _review(i),
                                  ),
                                ActionChip(
                                  label: const Text('Mark as filed'),
                                  onPressed: () => InboxStore.instance.markProcessed(i.id),
                                ),
                              ],
                            ),
                    ),
                ],
              ),
            ),
            IconButton(
              tooltip: tr('Delete'),
              onPressed: () => InboxStore.instance.remove(i.id),
              icon: const Icon(Icons.close_rounded, color: AppColors.faint),
            ),
          ],
        ),
      ),
    );
  }
}

/// The person ticks what to create. Only ticked suggestions are saved.
class _ReviewSheet extends StatefulWidget {
  final InboxItem item;
  const _ReviewSheet({required this.item});
  @override
  State<_ReviewSheet> createState() => _ReviewSheetState();
}

class _ReviewSheetState extends State<_ReviewSheet> {
  late final List<bool> _on = [for (final _ in widget.item.suggestions) true];

  IconData _icon(SuggestionType t) => switch (t) {
        SuggestionType.event => Icons.event_rounded,
        SuggestionType.task => Icons.check_circle_outline_rounded,
        SuggestionType.note => Icons.sticky_note_2_rounded,
        SuggestionType.studyReminder => Icons.alarm_rounded,
        SuggestionType.courseAttachment => Icons.attach_file_rounded,
      };

  String _sub(InboxSuggestion s) {
    final parts = [
      if (s.date != null) s.date!,
      if (s.time != null) s.time!,
      if (s.courseTitle != null && s.courseTitle!.isNotEmpty) s.courseTitle!,
    ];
    return parts.isEmpty ? s.body : parts.join(' · ');
  }

  DateTime _when(InboxSuggestion s) {
    final d = DateTime.tryParse(s.date ?? '') ?? DateTime.now();
    final t = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(s.time ?? '');
    final h = t == null ? 9 : (int.parse(t[1]!)).clamp(0, 23);
    final m = t == null ? 0 : (int.parse(t[2]!)).clamp(0, 59);
    return DateTime(d.year, d.month, d.day, h, m);
  }

  Future<void> _apply() async {
    final item = widget.item;
    final store = AcademicStore.instance;
    for (var i = 0; i < item.suggestions.length; i++) {
      if (!_on[i]) continue;
      final s = item.suggestions[i];
      final course = store.findByTitle(s.courseTitle);
      switch (s.type) {
        case SuggestionType.event:
        case SuggestionType.task:
        case SuggestionType.studyReminder:
          final cat = switch (s.category) {
            'exam' => Category.exam,
            'assignment' => Category.assignment,
            'lesson' => Category.lesson,
            _ => Category.general,
          };
          final start = _when(s);
          final ev = CalEvent(
            id: EventStore.instance.newId(),
            title: s.title,
            start: start,
            end: start.add(Duration(minutes: cat == Category.lesson || cat == Category.exam ? 60 : 30)),
            category: cat,
            courseId: course?.id,
            note: s.body.isEmpty ? null : s.body,
            remindMinutes: CalEvent.defaultReminders(cat, TaskPriority.normal),
          );
          await EventStore.instance.add(ev);
        case SuggestionType.note:
          final now = DateTime.now();
          await NoteStore.instance.upsert(Note(
            id: NoteStore.instance.newId(),
            title: s.title,
            body: s.body.isEmpty ? s.title : s.body,
            createdAt: now,
            updatedAt: now,
            courseId: course?.id,
          ));
        case SuggestionType.courseAttachment:
          final path = item.filePath;
          if (course != null && path != null) {
            await store.upsertCourse(course.copyWith(attachments: [
              ...course.attachments,
              CourseAttachment(
                  name: s.title,
                  path: path,
                  mime: item.mime ?? '',
                  addedAt: DateTime.now()),
            ]));
          }
      }
    }
    await InboxStore.instance.markProcessed(item.id);
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final sug = widget.item.suggestions;
    final n = _on.where((x) => x).length;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: GlassCard(
        radius: 28,
        margin: const EdgeInsets.all(10),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.75),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Suggestions',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              const Text('Nothing is saved until you confirm.',
                  style: TextStyle(color: AppColors.muted)),
              const SizedBox(height: 8),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (var i = 0; i < sug.length; i++)
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        value: _on[i],
                        onChanged: (v) => setState(() => _on[i] = v ?? false),
                        secondary: Icon(_icon(sug[i].type), color: AppColors.accent),
                        title: Text(sug[i].title,
                            style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text(_sub(sug[i])),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Cancel')),
                  const Spacer(),
                  FilledButton(
                    onPressed: n == 0 ? null : _apply,
                    child: Text('Add $n'),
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
