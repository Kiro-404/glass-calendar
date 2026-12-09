import 'package:flutter/material.dart' hide Text;
import '../services/l10n.dart';
import 'package:intl/intl.dart';
import '../models/course.dart';
import '../services/academic_store.dart';
import '../theme/app_theme.dart';
import '../widgets/glass_card.dart';
import '../widgets/text.dart';

const courseColors = <int>[
  0xFF5B73F0, 0xFF4DBF9D, 0xFFF2B33D, 0xFFEE86AC,
  0xFFE5707E, 0xFF9B7BEA, 0xFF3FB6D6, 0xFF8FB339,
];

Future<void> showCourseEditor(BuildContext context,
    {Course? course, int? semesterId}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _CourseEditor(course: course, semesterId: semesterId),
  );
}

Future<void> showSemesterEditor(BuildContext context, {Semester? semester}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _SemesterEditor(semester: semester),
  );
}

class _CourseEditor extends StatefulWidget {
  final Course? course;
  final int? semesterId;
  const _CourseEditor({this.course, this.semesterId});
  @override
  State<_CourseEditor> createState() => _CourseEditorState();
}

class _CourseEditorState extends State<_CourseEditor> {
  late final _title = TextEditingController(text: widget.course?.title ?? '');
  late final _instructor = TextEditingController(text: widget.course?.instructor ?? '');
  late final _desc = TextEditingController(text: widget.course?.description ?? '');
  late int _color = widget.course?.colorValue ?? courseColors.first;
  late int _importance = widget.course?.importance ?? 1;
  late int? _semesterId = widget.course?.semesterId ?? widget.semesterId;

  @override
  void dispose() {
    _title.dispose();
    _instructor.dispose();
    _desc.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty) return;
    final store = AcademicStore.instance;
    final old = widget.course;
    final c = old == null
        ? Course(
            id: store.newCourseId(),
            title: title,
            instructor: _instructor.text.trim(),
            description: _desc.text.trim(),
            colorValue: _color,
            semesterId: _semesterId,
            importance: _importance,
            createdAt: DateTime.now())
        : old.copyWith(
            title: title,
            instructor: _instructor.text.trim(),
            description: _desc.text.trim(),
            colorValue: _color,
            semesterId: _semesterId,
            clearSemester: _semesterId == null,
            importance: _importance);
    await store.upsertCourse(c);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final semesters = AcademicStore.instance.semesters;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: GlassCard(
        radius: 28,
        margin: const EdgeInsets.all(10),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.course == null ? 'New course' : 'Edit course',
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              TextField(
                controller: _title,
                autofocus: widget.course == null,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(labelText: tr('Course name')),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _instructor,
                decoration: InputDecoration(labelText: tr('Instructor (optional)')),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _desc,
                minLines: 1,
                maxLines: 3,
                decoration: InputDecoration(labelText: tr('Description (optional)')),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final c in courseColors)
                    GestureDetector(
                      onTap: () => setState(() => _color = c),
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: Color(c),
                          shape: BoxShape.circle,
                          border: Border.all(
                              color: _color == c ? AppColors.ink : Colors.transparent,
                              width: 3),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Text('Importance', style: const TextStyle(color: AppColors.muted)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                children: [
                  for (final (v, l) in [(1, 'Normal'), (2, 'Important'), (3, 'Critical')])
                    ChoiceChip(
                      label: Text(l),
                      selected: _importance == v,
                      onSelected: (_) => setState(() => _importance = v),
                    ),
                ],
              ),
              if (semesters.isNotEmpty) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<int?>(
                  value: semesters.any((s) => s.id == _semesterId) ? _semesterId : null,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: tr('Semester')),
                  items: [
                    const DropdownMenuItem<int?>(value: null, child: Text('No semester')),
                    for (final s in semesters)
                      DropdownMenuItem<int?>(value: s.id, child: Text(s.title)),
                  ],
                  onChanged: (v) => setState(() => _semesterId = v),
                ),
              ],
              const SizedBox(height: 16),
              Row(
                children: [
                  TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
                  const Spacer(),
                  FilledButton(onPressed: _save, child: const Text('Save')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SemesterEditor extends StatefulWidget {
  final Semester? semester;
  const _SemesterEditor({this.semester});
  @override
  State<_SemesterEditor> createState() => _SemesterEditorState();
}

class _SemesterEditorState extends State<_SemesterEditor> {
  late final _title = TextEditingController(text: widget.semester?.title ?? '');
  late final _year = TextEditingController(text: widget.semester?.academicYear ?? '');
  late DateTime _start = widget.semester?.start ?? DateTime.now();
  late DateTime _end =
      widget.semester?.end ?? DateTime.now().add(const Duration(days: 120));

  @override
  void dispose() {
    _title.dispose();
    _year.dispose();
    super.dispose();
  }

  Future<void> _pick(bool start) async {
    final d = await showDatePicker(
      context: context,
      initialDate: start ? _start : _end,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (d == null) return;
    setState(() {
      if (start) {
        _start = d;
        if (_end.isBefore(_start)) _end = _start;
      } else {
        _end = d.isBefore(_start) ? _start : d;
      }
    });
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty) return;
    final store = AcademicStore.instance;
    final old = widget.semester;
    final s = old == null
        ? Semester(
            id: store.newSemesterId(),
            title: title,
            start: _start,
            end: _end,
            academicYear: _year.text.trim())
        : old.copyWith(
            title: title, start: _start, end: _end, academicYear: _year.text.trim());
    await store.upsertSemester(s);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _delete() async {
    final s = widget.semester;
    if (s == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete this semester?'),
        content: const Text('Its courses are kept and become "No semester".'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    await AcademicStore.instance.removeSemester(s.id);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final f = DateFormat('d MMM yyyy');
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: GlassCard(
        radius: 28,
        margin: const EdgeInsets.all(10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.semester == null ? 'New semester' : 'Edit semester',
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            TextField(
              controller: _title,
              autofocus: widget.semester == null,
              decoration: InputDecoration(labelText: tr('Semester name (e.g. Fall 2026)')),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _year,
              decoration: InputDecoration(labelText: tr('Academic year (optional)')),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _pick(true),
                    icon: const Icon(Icons.event_rounded, size: 18),
                    label: Text(f.format(_start)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _pick(false),
                    icon: const Icon(Icons.event_available_rounded, size: 18),
                    label: Text(f.format(_end)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                if (widget.semester != null)
                  TextButton(
                    onPressed: _delete,
                    child: const Text('Delete', style: TextStyle(color: AppColors.high)),
                  ),
                const Spacer(),
                TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
                const SizedBox(width: 6),
                FilledButton(onPressed: _save, child: const Text('Save')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
