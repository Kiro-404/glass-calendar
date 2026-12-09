import 'package:flutter/material.dart' hide Text;
import '../services/academic_store.dart';
import '../services/l10n.dart';
import '../theme/app_theme.dart';
import 'text.dart';

/// A compact "Course" selector. Hidden when no course exists yet.
class CoursePicker extends StatelessWidget {
  final int? value;
  final ValueChanged<int?> onChanged;
  const CoursePicker({super.key, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final courses = AcademicStore.instance.courses.where((c) => !c.archived).toList();
    if (courses.isEmpty) return const SizedBox.shrink();
    // A linked course that was archived must stay selectable.
    final selected = AcademicStore.instance.courseById(value);
    final items = [
      ...courses,
      if (selected != null && !courses.any((c) => c.id == selected.id)) selected,
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: DropdownButtonFormField<int?>(
        value: items.any((c) => c.id == value) ? value : null,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: tr('Course'),
          prefixIcon: const Icon(Icons.school_rounded, color: AppColors.faint),
        ),
        items: [
          DropdownMenuItem<int?>(value: null, child: Text(tr('No course'))),
          for (final c in items)
            DropdownMenuItem<int?>(
              value: c.id,
              child: Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                        color: Color(c.colorValue), shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                      child: Text(c.title, maxLines: 1, overflow: TextOverflow.ellipsis)),
                ],
              ),
            ),
        ],
        onChanged: onChanged,
      ),
    );
  }
}
