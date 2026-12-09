import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import '../models/cal_event.dart';
import '../models/course.dart';
import '../models/note.dart';
import '../services/academic_store.dart';
import '../services/event_store.dart';
import '../services/gemini_service.dart';
import '../services/import_dedup.dart';
import '../services/note_store.dart';
import '../services/settings_store.dart';
import '../services/syllabus_ai.dart';
import '../services/l10n.dart';
import '../theme/app_theme.dart';
import '../widgets/glass_background.dart';
import '../widgets/glass_card.dart';
import '../widgets/text.dart';
import 'settings_screen.dart';

/// Syllabus scanner: photo / PDF / pasted text -> AI draft -> the person
/// edits and approves -> course + linked events (+ a note with requirements).
/// Nothing is saved before the final "Create" tap.
class SyllabusFlow {
  static Future<void> run(BuildContext context) async {
    if (!SettingsStore.instance.hasAi) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Add an AI key in Settings first.')),
      );
      await Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => const SettingsScreen()));
      return;
    }
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(12),
        child: GlassCard(
          radius: 28,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Scan a syllabus',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              const Text('Photo, PDF or pasted text. You review everything before it is saved.',
                  style: TextStyle(color: AppColors.muted)),
              const SizedBox(height: 10),
              ListTile(
                leading: const Icon(Icons.photo_camera_rounded, color: AppColors.accent),
                title: const Text('Take a photo'),
                onTap: () => Navigator.pop(ctx, 'camera'),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_rounded, color: AppColors.accent),
                title: const Text('Choose from gallery'),
                onTap: () => Navigator.pop(ctx, 'gallery'),
              ),
              ListTile(
                leading: const Icon(Icons.picture_as_pdf_rounded, color: AppColors.accent),
                title: const Text('Choose a PDF'),
                onTap: () => Navigator.pop(ctx, 'pdf'),
              ),
              ListTile(
                leading: const Icon(Icons.notes_rounded, color: AppColors.accent),
                title: const Text('Paste text'),
                onTap: () => Navigator.pop(ctx, 'text'),
              ),
            ],
          ),
        ),
      ),
    );
    if (choice == null || !context.mounted) return;

    Uint8List? bytes;
    String mime = 'image/jpeg';
    String? text;
    try {
      if (choice == 'camera' || choice == 'gallery') {
        final x = await ImagePicker().pickImage(
            source: choice == 'camera' ? ImageSource.camera : ImageSource.gallery,
            maxWidth: 2000,
            imageQuality: 85);
        if (x == null) return;
        bytes = await x.readAsBytes();
        final p = x.path.toLowerCase();
        mime = p.endsWith('.png') ? 'image/png' : (p.endsWith('.webp') ? 'image/webp' : 'image/jpeg');
      } else if (choice == 'pdf') {
        final r = await FilePicker.platform
            .pickFiles(type: FileType.custom, allowedExtensions: ['pdf'], withData: true);
        final f = r?.files.single;
        if (f == null || f.bytes == null) return;
        if (f.bytes!.length > GeminiService.maxInlineBytes) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('That file is too large to scan.')));
          }
          return;
        }
        bytes = f.bytes;
        mime = 'application/pdf';
      } else {
        text = await _askText(context);
        if (text == null || text.trim().isEmpty) return;
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not open that file.')));
      }
      return;
    }
    if (!context.mounted) return;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const PopScope(
        canPop: false,
        child: Center(
          child: GlassCard(
            padding: EdgeInsets.symmetric(horizontal: 28, vertical: 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(color: AppColors.accent),
                SizedBox(height: 16),
                Text('Reading your syllabus...',
                    style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                        decoration: TextDecoration.none,
                        fontSize: 15)),
              ],
            ),
          ),
        ),
      ),
    );

    SyllabusResult result;
    try {
      final newId = EventStore.instance.newId;
      result = bytes != null
          ? await SyllabusAi.fromFile(bytes, mime, newId)
          : await SyllabusAi.fromText(text!, newId);
    } catch (e) {
      if (!context.mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      final msg = e is GeminiException
          ? e.message
          : 'Something went wrong. Check your connection and try again.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      return;
    }
    if (!context.mounted) return;
    Navigator.of(context, rootNavigator: true).pop();
    if (result.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No course information found in that document.')));
      return;
    }
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => SyllabusReview(result: result)));
  }

  static Future<String?> _askText(BuildContext context) {
    final c = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Paste the syllabus'),
        content: TextField(
          controller: c,
          autofocus: true,
          minLines: 6,
          maxLines: 12,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Continue')),
        ],
      ),
    );
  }
}

class SyllabusReview extends StatefulWidget {
  final SyllabusResult result;
  const SyllabusReview({super.key, required this.result});
  @override
  State<SyllabusReview> createState() => _SyllabusReviewState();
}

class _SyllabusReviewState extends State<SyllabusReview> {
  late final _title = TextEditingController(text: widget.result.courseTitle);
  late final _instructor = TextEditingController(text: widget.result.instructor);
  late final List<CalEvent> _events = [...widget.result.events];
  late final List<bool> _keep;
  bool _saveNote = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final existing = EventStore.instance.all;
    // Items already in the calendar start unchecked (no duplicates).
    _keep = [for (final e in _events) !importIsDuplicate(existing, e)];
  }

  @override
  void dispose() {
    _title.dispose();
    _instructor.dispose();
    super.dispose();
  }

  String _when(CalEvent e) => e.repeat == Repeat.weekly
      ? '${e.repeatText} · ${DateFormat('EEE HH:mm').format(e.start)}'
      : DateFormat('EEE d MMM · HH:mm').format(e.start);

  IconData _icon(Category c) => switch (c) {
        Category.exam => Icons.flag_rounded,
        Category.assignment => Icons.assignment_rounded,
        Category.lesson => Icons.school_rounded,
        Category.birthday => Icons.cake_rounded,
        Category.general => Icons.check_circle_outline_rounded,
      };

  Future<void> _create() async {
    final title = _title.text.trim();
    if (title.isEmpty || _busy) return;
    setState(() => _busy = true);
    final store = AcademicStore.instance;
    // Reuse an existing course with the same name instead of duplicating it.
    final existing = store.findByTitle(title);
    final sem = store.currentSemester(DateTime.now());
    final course = existing ??
        Course(
          id: store.newCourseId(),
          title: title,
          instructor: _instructor.text.trim(),
          description: widget.result.description,
          semesterId: sem?.id,
          createdAt: DateTime.now(),
        );
    if (existing == null) await store.upsertCourse(course);
    final chosen = [
      for (var i = 0; i < _events.length; i++)
        if (_keep[i]) _events[i].copyWith(courseId: course.id),
    ];
    if (chosen.isNotEmpty) await EventStore.instance.addAll(chosen);
    final extra = [
      if (widget.result.requirements.isNotEmpty) widget.result.requirements,
      if (widget.result.milestones.isNotEmpty)
        widget.result.milestones.map((m) => '- $m').join('\n'),
    ].join('\n\n');
    if (_saveNote && extra.isNotEmpty) {
      final now = DateTime.now();
      await NoteStore.instance.upsert(Note(
        id: NoteStore.instance.newId(),
        title: '${course.title} - syllabus',
        body: extra,
        createdAt: now,
        updatedAt: now,
        courseId: course.id,
      ));
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('Added ${chosen.length} items')));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final count = _keep.where((k) => k).length;
    final extra = widget.result.requirements.isNotEmpty || widget.result.milestones.isNotEmpty;
    return GlassBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          title: const Text('Review the syllabus',
              style: TextStyle(fontWeight: FontWeight.w800)),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
          children: [
            TextField(
              controller: _title,
              decoration: InputDecoration(labelText: tr('Course name')),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _instructor,
              decoration: InputDecoration(labelText: tr('Instructor (optional)')),
            ),
            const SizedBox(height: 16),
            const Text('Items to add',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            if (_events.isEmpty)
              const Text('No dated items were found.',
                  style: TextStyle(color: AppColors.muted)),
            for (var i = 0; i < _events.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: GlassCard(
                  radius: 18,
                  padding: const EdgeInsets.fromLTRB(6, 6, 6, 6),
                  child: CheckboxListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                    value: _keep[i],
                    onChanged: (v) => setState(() => _keep[i] = v ?? false),
                    secondary: Icon(_icon(_events[i].category), color: AppColors.accent),
                    title: Text(_events[i].title,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(_when(_events[i])),
                  ),
                ),
              ),
            if (extra)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _saveNote,
                onChanged: (v) => setState(() => _saveNote = v),
                title: const Text('Save requirements and milestones as a note'),
              ),
          ],
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: FilledButton(
              onPressed: (_busy || _title.text.trim().isEmpty && count == 0) ? null : _create,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text('Create course and $count items'),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
