import 'package:flutter/material.dart' hide Text;
import '../widgets/text.dart';
import '../services/l10n.dart';
import 'package:intl/intl.dart';
import '../models/cal_event.dart';
import '../services/event_store.dart';
import '../theme/app_theme.dart';
import '../widgets/course_picker.dart';
import '../widgets/glass_card.dart';

Future<void> showEventEditor(BuildContext context,
    {CalEvent? event, DateTime? day, int? courseId, Category? category}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => EventEditorSheet(
        event: event,
        day: day ?? DateTime.now(),
        courseId: courseId,
        category: category),
  );
}

class EventEditorSheet extends StatefulWidget {
  final CalEvent? event;
  final DateTime day;

  /// Preselects the course/category for a NEW item.
  final int? courseId;
  final Category? category;
  const EventEditorSheet(
      {super.key, this.event, required this.day, this.courseId, this.category});

  @override
  State<EventEditorSheet> createState() => _EventEditorSheetState();
}

class _EventEditorSheetState extends State<EventEditorSheet> {
  late final TextEditingController _title;
  late DateTime _date;
  late TimeOfDay _start;
  late TimeOfDay _end;
  late Category _category;
  late TaskPriority _priority;
  late Repeat _repeat;
  int? _courseId;
  int _interval = 1;
  Set<int> _weekdays = {};
  DateTime? _until;
  late bool _pinned;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final e = widget.event;
    _title = TextEditingController(text: e?.title ?? '');
    final base = e?.start ?? widget.day;
    _date = DateTime(base.year, base.month, base.day);
    _start = e != null
        ? TimeOfDay.fromDateTime(e.start)
        : const TimeOfDay(hour: 9, minute: 0);
    _end = e != null
        ? TimeOfDay.fromDateTime(e.end)
        : const TimeOfDay(hour: 10, minute: 0);
    _category = e?.category ?? widget.category ?? Category.general;
    _priority = e?.priority ??
        (_category == Category.exam ? TaskPriority.high : TaskPriority.normal);
    _courseId = e?.courseId ?? widget.courseId;
    _repeat = e?.repeat ?? Repeat.none;
    _interval = e?.interval ?? 1;
    _weekdays = {...?e?.weekdays};
    _until = e?.until;
    _pinned = e?.pinned ?? false;
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  void _pickCategory(Category c) {
    setState(() {
      _category = c;
      if (widget.event == null) {
        _priority = c == Category.exam ? TaskPriority.high : TaskPriority.normal;
      }
      if (c == Category.birthday) {
        _repeat = Repeat.yearly;
        _start = const TimeOfDay(hour: 9, minute: 0);
      } else if (_repeat == Repeat.yearly) {
        _repeat = Repeat.none;
      }
      if (!(c != Category.lesson && c != Category.birthday)) _pinned = false;
    });
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (d != null) setState(() => _date = d);
  }

  Future<void> _pickTime(bool isStart) async {
    final t = await showTimePicker(
        context: context, initialTime: isStart ? _start : _end);
    if (t != null) setState(() => isStart ? _start = t : _end = t);
  }

  void _fail() {
    if (!mounted) return;
    setState(() => _busy = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content:
            Text(tr('Something went wrong. Check your connection and try again.'))));
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      final start = DateTime(
          _date.year, _date.month, _date.day, _start.hour, _start.minute);
      var end =
          DateTime(_date.year, _date.month, _date.day, _end.hour, _end.minute);
      if (!end.isAfter(start)) end = start.add(const Duration(hours: 1));

      final store = EventStore.instance;
      final old = widget.event;
      final ev = CalEvent(
        id: old?.id ?? store.newId(),
        title: title,
        start: start,
        end: end,
        priority: _priority,
        category: _category,
        repeat: _category == Category.birthday ? Repeat.yearly : _repeat,
        interval: _repeat == Repeat.none ? 1 : _interval,
        weekdays: _repeat == Repeat.weekly ? (_weekdays.toList()..sort()) : const [],
        until: _repeat == Repeat.none ? null : _until,
        pinned: _pinned,
        done: old?.repeat == Repeat.none ? old!.done : false,
        allDay: old?.allDay ?? false,
        courseId: _courseId,
        doneDates: old?.doneDates ?? const [],
        note: old?.note,
        remindMinutes: CalEvent.defaultReminders(_category, _priority),
      );
      if (old == null) {
        await store.add(ev);
      } else {
        await store.update(ev);
      }
      if (mounted) Navigator.pop(context);
    } catch (_) {
      _fail();
    }
  }

  Future<void> _delete() async {
    final old = widget.event;
    if (old == null || _busy) return;
    setState(() => _busy = true);
    try {
      await EventStore.instance.remove(old.id);
      if (mounted) Navigator.pop(context);
    } catch (_) {
      _fail();
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    final isBirthday = _category == Category.birthday;
    final canPin = _category != Category.lesson && _category != Category.birthday;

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
              Text(widget.event == null ? 'New item' : 'Edit item',
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              const SizedBox(height: 14),
              TextField(
                controller: _title,
                autofocus: widget.event == null,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(hintText: tr('Title')),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final c in Category.values)
                    ChoiceChip(
                      avatar: Icon(categoryIcon(c),
                          size: 16,
                          color: _category == c ? AppColors.accent : AppColors.muted),
                      label: Text(c.label),
                      selected: _category == c,
                      showCheckmark: false,
                      selectedColor: Theme.of(context).colorScheme.primaryContainer,
                      backgroundColor: Theme.of(context).colorScheme.surface.withOpacity(0.72),
                      side: BorderSide.none,
                      onSelected: (_) => _pickCategory(c),
                    ),
                ],
              ),
              CoursePicker(
                  value: _courseId, onChanged: (v) => setState(() => _courseId = v)),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _Field(
                      label: 'Date',
                      value: DateFormat('EEE, d MMM').format(_date),
                      onTap: _pickDate,
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (!isBirthday) ...[
                    Expanded(
                      child: _Field(
                        label: 'Start',
                        value: _start.format(context),
                        onTap: () => _pickTime(true),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _Field(
                        label: 'End',
                        value: _end.format(context),
                        onTap: () => _pickTime(false),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 14),
              const Text('Priority',
                  style: TextStyle(fontSize: 12.5, color: AppColors.muted)),
              const SizedBox(height: 6),
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<TaskPriority>(
                  showSelectedIcon: false,
                  segments: [
                    for (final p in TaskPriority.values)
                      ButtonSegment(value: p, label: Text(p.label)),
                  ],
                  selected: {_priority},
                  onSelectionChanged: (s) => setState(() => _priority = s.first),
                  style: SegmentedButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.surface.withOpacity(0.60),
                    selectedBackgroundColor: Theme.of(context).colorScheme.primaryContainer,
                    selectedForegroundColor: Theme.of(context).colorScheme.primary,
                    foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              if (!isBirthday) ...[
                const SizedBox(height: 14),
                const Text('Repeat',
                    style: TextStyle(fontSize: 12.5, color: AppColors.muted)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final r in Repeat.values)
                      ChoiceChip(
                        label: Text(r.label),
                        selected: _repeat == r,
                        showCheckmark: false,
                        selectedColor: Theme.of(context).colorScheme.primaryContainer,
                        backgroundColor: Theme.of(context).colorScheme.surface.withOpacity(0.72),
                        side: BorderSide.none,
                        onSelected: (_) => setState(() => _repeat = r),
                      ),
                  ],
                ),
                if (_repeat != Repeat.none) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      const Text('Every',
                          style: TextStyle(fontSize: 12.5, color: AppColors.muted)),
                      IconButton(
                        icon: const Icon(Icons.remove_circle_outline_rounded),
                        onPressed: _interval > 1
                            ? () => setState(() => _interval--)
                            : null,
                      ),
                      Text('$_interval',
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      IconButton(
                        icon: const Icon(Icons.add_circle_outline_rounded),
                        onPressed: _interval < 52
                            ? () => setState(() => _interval++)
                            : null,
                      ),
                      Text(switch (_repeat) {
                        Repeat.daily => tr('day(s)'),
                        Repeat.weekly => tr('week(s)'),
                        Repeat.monthly => tr('month(s)'),
                        _ => tr('year(s)'),
                      }, style: const TextStyle(fontSize: 12.5, color: AppColors.muted)),
                    ],
                  ),
                  if (_repeat == Repeat.weekly)
                    Wrap(
                      spacing: 6,
                      children: [
                        for (var d = 1; d <= 7; d++)
                          FilterChip(
                            label: Text(DateFormat('EEE', L10n.isAr ? 'ar' : 'en')
                                .format(DateTime(2024, 1, d))), // 2024-01-01 is a Monday
                            selected: _weekdays.contains(d),
                            showCheckmark: false,
                            selectedColor: Theme.of(context).colorScheme.primaryContainer,
                            backgroundColor: Theme.of(context).colorScheme.surface.withOpacity(0.72),
                            side: BorderSide.none,
                            onSelected: (v) => setState(
                                () => v ? _weekdays.add(d) : _weekdays.remove(d)),
                          ),
                      ],
                    ),
                  Row(
                    children: [
                      TextButton.icon(
                        icon: const Icon(Icons.event_busy_rounded, size: 18),
                        label: Text(_until == null
                            ? tr('Repeat forever')
                            : '${tr('Until')} ${DateFormat('d MMM yyyy').format(_until!)}'),
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: _until ?? _date.add(const Duration(days: 90)),
                            firstDate: _date,
                            lastDate: DateTime(_date.year + 20),
                          );
                          if (picked != null) setState(() => _until = picked);
                        },
                      ),
                      if (_until != null)
                        IconButton(
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () => setState(() => _until = null),
                        ),
                    ],
                  ),
                ],
              ],
              if (canPin) ...[
                const SizedBox(height: 6),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _pinned,
                  activeColor: AppColors.gold,
                  onChanged: (v) => setState(() => _pinned = v),
                  title: const Text('Pin as priority',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: const Text('Stays at the top until it is done',
                      style: TextStyle(fontSize: 12.5)),
                  secondary: Icon(
                    _pinned ? Icons.star_rounded : Icons.star_border_rounded,
                    color: _pinned ? AppColors.gold : AppColors.faint,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  if (widget.event != null)
                    TextButton.icon(
                      onPressed: _busy ? null : _delete,
                      icon: const Icon(Icons.delete_outline_rounded),
                      label: const Text('Delete'),
                      style: TextButton.styleFrom(foregroundColor: AppColors.high),
                    ),
                  const Spacer(),
                  FilledButton(
                    onPressed: _busy ? null : _save,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.accent,
                      padding:
                          const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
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

class _Field extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback onTap;
  const _Field({required this.label, required this.value, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface.withOpacity(0.72),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label,
                style: const TextStyle(fontSize: 11.5, color: AppColors.muted)),
            const SizedBox(height: 2),
            Text(value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}
