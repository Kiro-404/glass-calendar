import 'package:flutter/material.dart' hide Text;
import 'package:intl/intl.dart';
import '../models/cal_event.dart';
import '../models/note.dart';
import '../services/academic_store.dart';
import '../services/card_store.dart';
import '../services/event_store.dart';
import '../services/focus_store.dart';
import '../services/note_store.dart';
import '../theme/app_theme.dart';
import '../widgets/glass_background.dart';
import '../widgets/glass_card.dart';
import '../widgets/text.dart';
import 'course_editor_sheet.dart';
import 'courses_screen.dart';
import 'event_editor_sheet.dart';
import 'note_editor_sheet.dart';

/// Everything about one course in one place: next exam, assignments,
/// lectures, notes, due flashcards and focus time.
class CourseDetailScreen extends StatelessWidget {
  final int courseId;
  const CourseDetailScreen({super.key, required this.courseId});

  Future<void> _delete(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete this course?'),
        content: const Text(
            'Its events and notes are NOT deleted. They just stop being linked to the course.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    await AcademicStore.instance.removeCourse(courseId);
    if (context.mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return GlassBackground(
      child: ListenableBuilder(
        listenable: Listenable.merge([
          AcademicStore.instance,
          EventStore.instance,
          NoteStore.instance,
          CardStore.instance,
          FocusStore.instance,
        ]),
        builder: (context, _) {
          final course = AcademicStore.instance.courseById(courseId);
          if (course == null) {
            return const Scaffold(
              backgroundColor: Colors.transparent,
              body: Center(child: Text('This course no longer exists.')),
            );
          }
          final sum = summaryFor(course);
          final color = Color(course.colorValue);
          final notes = NoteStore.instance.all
              .where((n) => n.courseId == courseId)
              .toList();
          final f = DateFormat('EEE d MMM · HH:mm');
          return Scaffold(
            backgroundColor: Colors.transparent,
            appBar: AppBar(
              backgroundColor: Colors.transparent,
              elevation: 0,
              scrolledUnderElevation: 0,
              title: Text(course.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w800)),
              actions: [
                IconButton(
                  tooltip: tr('Edit'),
                  onPressed: () => showCourseEditor(context, course: course),
                  icon: const Icon(Icons.edit_rounded),
                ),
                PopupMenuButton<String>(
                  onSelected: (v) async {
                    if (v == 'archive') {
                      await AcademicStore.instance
                          .upsertCourse(course.copyWith(archived: !course.archived));
                    } else if (v == 'delete') {
                      await _delete(context);
                    }
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(
                        value: 'archive',
                        child: Text(course.archived ? 'Unarchive' : 'Archive')),
                    const PopupMenuItem(value: 'delete', child: Text('Delete')),
                  ],
                ),
              ],
            ),
            body: ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
              children: [
                GlassCard(
                  radius: 22,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (course.instructor.isNotEmpty)
                        Text(course.instructor,
                            style: const TextStyle(fontWeight: FontWeight.w700)),
                      if (course.description.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(course.description,
                              style: const TextStyle(color: AppColors.muted, height: 1.35)),
                        ),
                      if (sum.tasksTotal > 0) ...[
                        const SizedBox(height: 10),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                            value: sum.progress,
                            minHeight: 8,
                            backgroundColor: color.withOpacity(0.15),
                            color: color,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text('${sum.tasksDone} / ${sum.tasksTotal}',
                            style: const TextStyle(fontSize: 12.5, color: AppColors.muted)),
                      ],
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 16,
                        runSpacing: 6,
                        children: [
                          _Stat(Icons.timer_rounded, '${sum.focusMinutes} min', AppColors.accent),
                          _Stat(Icons.style_rounded, '${sum.dueCards} cards due', AppColors.mint),
                          _Stat(Icons.sticky_note_2_rounded, '${sum.noteCount}', AppColors.gold),
                        ],
                      ),
                    ],
                  ),
                ),
                _Section(
                  title: 'Exams',
                  onAdd: () => showEventEditor(context,
                      courseId: courseId, category: Category.exam),
                  empty: 'No upcoming exams.',
                  children: [
                    for (final e in sum.upcomingExams)
                      _Row(Icons.flag_rounded, AppColors.high, e.title, f.format(e.start)),
                  ],
                ),
                _Section(
                  title: 'Assignments',
                  onAdd: () => showEventEditor(context,
                      courseId: courseId, category: Category.assignment),
                  empty: 'Nothing due.',
                  children: [
                    for (final e in sum.pendingAssignments)
                      _Row(Icons.assignment_rounded, AppColors.gold, e.title, f.format(e.start)),
                  ],
                ),
                _Section(
                  title: 'Lectures',
                  onAdd: () => showEventEditor(context,
                      courseId: courseId, category: Category.lesson),
                  empty: 'No lectures added.',
                  children: [
                    for (final e in sum.lessons)
                      _Row(Icons.school_rounded, color, e.title,
                          '${e.repeatText ?? ''} ${DateFormat('EEE HH:mm').format(e.start)}'.trim()),
                  ],
                ),
                _Section(
                  title: 'Notes',
                  onAdd: () => showNoteEditor(context, courseId: courseId),
                  empty: 'No notes for this course yet.',
                  children: [
                    for (final n in notes) _NoteRow(n),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color color;
  const _Stat(this.icon, this.text, this.color);
  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 5),
          Text(text, style: const TextStyle(fontWeight: FontWeight.w600)),
        ],
      );
}

class _Section extends StatelessWidget {
  final String title;
  final String empty;
  final VoidCallback onAdd;
  final List<Widget> children;
  const _Section(
      {required this.title, required this.empty, required this.onAdd, required this.children});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(title,
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              ),
              IconButton(
                tooltip: tr('Add'),
                onPressed: onAdd,
                icon: const Icon(Icons.add_circle_rounded, color: AppColors.accent),
              ),
            ],
          ),
          if (children.isEmpty)
            Text(empty, style: const TextStyle(color: AppColors.muted))
          else
            ...children,
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String sub;
  const _Row(this.icon, this.color, this.title, this.sub);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: GlassCard(
          radius: 18,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text(sub, style: const TextStyle(fontSize: 12.5, color: AppColors.muted)),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
}

class _NoteRow extends StatelessWidget {
  final Note n;
  const _NoteRow(this.n);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: GlassCard(
          radius: 18,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          onTap: () => showNoteEditor(context, note: n),
          child: Row(
            children: [
              const Icon(Icons.sticky_note_2_rounded, color: AppColors.gold, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(n.title.isEmpty ? n.body : n.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
              ),
            ],
          ),
        ),
      );
}
