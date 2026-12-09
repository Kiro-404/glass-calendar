import 'package:flutter/material.dart' hide Text;
import 'package:intl/intl.dart';
import '../models/cal_event.dart';
import '../models/course.dart';
import '../services/academic_store.dart';
import '../services/card_store.dart';
import '../services/course_summary.dart';
import '../services/event_store.dart';
import '../services/focus_store.dart';
import '../services/note_store.dart';
import '../theme/app_theme.dart';
import '../widgets/glass_card.dart';
import '../widgets/text.dart';
import 'course_detail_screen.dart';
import 'course_editor_sheet.dart';
import 'syllabus_flow.dart';

CourseSummary summaryFor(Course c) => CourseSummary.compute(
      courseId: c.id,
      now: DateTime.now(),
      events: EventStore.instance.all,
      notes: NoteStore.instance.all,
      cards: CardStore.instance.all,
      focus: FocusStore.instance.all,
    );

/// Semester view: every semester with its courses, plus courses that have none.
class CoursesScreen extends StatelessWidget {
  const CoursesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        AcademicStore.instance,
        EventStore.instance,
        NoteStore.instance,
        CardStore.instance,
        FocusStore.instance,
      ]),
      builder: (context, _) {
        final store = AcademicStore.instance;
        final now = DateTime.now();
        final current = store.currentSemester(now);
        final loose = store.coursesIn(null);
        final empty = store.courses.isEmpty && store.semesters.isEmpty;
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text('Courses',
                      style: TextStyle(fontSize: 32, fontWeight: FontWeight.w800)),
                ),
                IconButton(
                  tooltip: tr('Scan a syllabus'),
                  onPressed: () => SyllabusFlow.run(context),
                  icon: const Icon(Icons.document_scanner_rounded, color: AppColors.accent),
                ),
                IconButton(
                  tooltip: tr('New semester'),
                  onPressed: () => showSemesterEditor(context),
                  icon: const Icon(Icons.date_range_rounded, color: AppColors.accent),
                ),
                IconButton.filled(
                  tooltip: tr('New course'),
                  style: IconButton.styleFrom(backgroundColor: AppColors.accent),
                  onPressed: () => showCourseEditor(context,
                      semesterId: current?.id),
                  icon: const Icon(Icons.add_rounded, color: Colors.white),
                ),
              ],
            ),
            if (empty) ...[
              const SizedBox(height: 40),
              const Icon(Icons.school_rounded, size: 56, color: AppColors.faint),
              const SizedBox(height: 12),
              const Text(
                'Add your courses to see lectures, exams, assignments and notes for each one in a single place.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted, height: 1.4),
              ),
              const SizedBox(height: 16),
              Center(
                child: FilledButton.icon(
                  onPressed: () => showCourseEditor(context),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('New course'),
                ),
              ),
              const SizedBox(height: 8),
              Center(
                child: TextButton.icon(
                  onPressed: () => SyllabusFlow.run(context),
                  icon: const Icon(Icons.document_scanner_rounded),
                  label: const Text('Scan a syllabus'),
                ),
              ),
            ],
            for (final s in store.semesters) ...[
              _SemesterHeader(s: s, isCurrent: s.id == current?.id),
              for (final c in store.coursesIn(s.id)) _CourseCard(course: c),
              if (store.coursesIn(s.id).isEmpty)
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 8),
                  child: TextButton.icon(
                    onPressed: () => showCourseEditor(context, semesterId: s.id),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Add a course to this semester'),
                  ),
                ),
            ],
            if (loose.isNotEmpty) ...[
              if (store.semesters.isNotEmpty)
                const Padding(
                  padding: EdgeInsets.fromLTRB(4, 18, 4, 8),
                  child: Text('No semester',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                ),
              for (final c in loose) _CourseCard(course: c),
            ],
            if (store.courses.any((c) => c.archived)) ...[
              const Padding(
                padding: EdgeInsets.fromLTRB(4, 18, 4, 8),
                child: Text('Archived',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              ),
              for (final c in store.courses.where((c) => c.archived))
                _CourseCard(course: c),
            ],
          ],
        );
      },
    );
  }
}

class _SemesterHeader extends StatelessWidget {
  final Semester s;
  final bool isCurrent;
  const _SemesterHeader({required this.s, required this.isCurrent});

  @override
  Widget build(BuildContext context) {
    final f = DateFormat('d MMM');
    final p = s.progressAt(DateTime.now());
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
      child: InkWell(
        onTap: () => showSemesterEditor(context, semester: s),
        borderRadius: BorderRadius.circular(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(s.title,
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                ),
                if (isCurrent)
                  const Chip(
                    label: Text('Current'),
                    visualDensity: VisualDensity.compact,
                    side: BorderSide.none,
                    backgroundColor: AppColors.accentSoft,
                  ),
              ],
            ),
            Text(
              '${f.format(s.start)} - ${f.format(s.end)}'
              '${s.academicYear.isEmpty ? '' : '  ·  ${s.academicYear}'}',
              style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: p,
                minHeight: 6,
                backgroundColor: AppColors.accentSoft,
                color: AppColors.accent,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CourseCard extends StatelessWidget {
  final Course course;
  const _CourseCard({required this.course});

  @override
  Widget build(BuildContext context) {
    final sum = summaryFor(course);
    final next = sum.nextExam;
    final color = Color(course.colorValue);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassCard(
        radius: 22,
        padding: const EdgeInsets.all(14),
        onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => CourseDetailScreen(courseId: course.id))),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 8,
              height: 64,
              decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(6)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(course.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                  if (course.instructor.isNotEmpty)
                    Text(course.instructor,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12.5, color: AppColors.muted)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 12,
                    runSpacing: 2,
                    children: [
                      if (next != null)
                        _Mini(Icons.flag_rounded,
                            'Exam ${DateFormat('d MMM').format(next.start)}', AppColors.high),
                      if (sum.pendingAssignments.isNotEmpty)
                        _Mini(Icons.assignment_rounded,
                            '${sum.pendingAssignments.length} due', AppColors.gold),
                      if (sum.noteCount > 0)
                        _Mini(Icons.sticky_note_2_rounded, '${sum.noteCount}', AppColors.accent),
                      if (sum.dueCards > 0)
                        _Mini(Icons.style_rounded, '${sum.dueCards} cards due', AppColors.mint),
                    ],
                  ),
                  if (sum.tasksTotal > 0) ...[
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: sum.progress,
                        minHeight: 5,
                        backgroundColor: color.withOpacity(0.15),
                        color: color,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: AppColors.faint),
          ],
        ),
      ),
    );
  }
}

class _Mini extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color color;
  const _Mini(this.icon, this.text, this.color);
  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Text(text, style: const TextStyle(fontSize: 12.5, color: AppColors.muted)),
        ],
      );
}
