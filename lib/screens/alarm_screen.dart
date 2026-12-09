import 'package:flutter/material.dart' hide Text;
import '../widgets/text.dart';
import '../services/l10n.dart';
import '../models/alarm_item.dart';
import '../services/alarm_store.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/glass_card.dart';

class AlarmScreen extends StatefulWidget {
  const AlarmScreen({super.key});

  @override
  State<AlarmScreen> createState() => _AlarmScreenState();
}

class _AlarmScreenState extends State<AlarmScreen> {
  final _store = AlarmStore.instance;

  @override
  void initState() {
    super.initState();
    _store.addListener(_refresh);
  }

  @override
  void dispose() {
    _store.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  Future<void> _edit([AlarmItem? alarm]) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AlarmEditor(alarm: alarm),
    );
  }

  @override
  Widget build(BuildContext context) {
    final alarms = _store.all;
    return Stack(
      children: [
        ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 140),
          children: [
            const Text('Alarm',
                style: TextStyle(fontSize: 32, fontWeight: FontWeight.w800)),
            const SizedBox(height: 16),
            if (alarms.isEmpty)
              const GlassCard(
                padding: EdgeInsets.symmetric(vertical: 36, horizontal: 24),
                child: Center(
                  child: Column(
                    children: [
                      Icon(Icons.alarm_rounded, size: 44, color: AppColors.accent),
                      SizedBox(height: 12),
                      Text('No alarms yet',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                      SizedBox(height: 4),
                      Text('Tap + to set one.',
                          style: TextStyle(color: AppColors.muted)),
                    ],
                  ),
                ),
              ),
            for (final a in alarms)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Dismissible(
                  key: ValueKey('alarm-${a.id}'),
                  direction: DismissDirection.endToStart,
                  onDismissed: (_) => _store.remove(a.id),
                  background: Container(
                    alignment: AlignmentDirectional.centerEnd,
                    padding: const EdgeInsetsDirectional.only(end: 24),
                    child: const Icon(Icons.delete_outline_rounded,
                        color: AppColors.high),
                  ),
                  child: GlassCard(
                    radius: 26,
                    padding: const EdgeInsets.fromLTRB(20, 14, 12, 14),
                    onTap: () => _edit(a),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                MaterialLocalizations.of(context).formatTimeOfDay(
                                    TimeOfDay(hour: a.hour, minute: a.minute)),
                                style: TextStyle(
                                  fontSize: 34,
                                  fontWeight: FontWeight.w300,
                                  color: a.enabled ? AppColors.ink : AppColors.faint,
                                ),
                              ),
                              Text(
                                [
                                  if (a.label.isNotEmpty) a.label,
                                  daysSummary(a.days),
                                ].join(' · '),
                                style: const TextStyle(
                                    fontSize: 13, color: AppColors.muted),
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          value: a.enabled,
                          activeColor: Colors.white,
                          activeTrackColor: AppColors.accent,
                          onChanged: (v) => _store.setEnabled(a.id, v),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
        PositionedDirectional(
          end: 20,
          bottom: 100,
          child: FloatingActionButton(
            heroTag: null,
            onPressed: () => _edit(),
            backgroundColor: AppColors.accent,
            foregroundColor: Colors.white,
            elevation: 3,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            child: const Icon(Icons.add_rounded, size: 30),
          ),
        ),
      ],
    );
  }
}

class _AlarmEditor extends StatefulWidget {
  final AlarmItem? alarm;
  const _AlarmEditor({this.alarm});

  @override
  State<_AlarmEditor> createState() => _AlarmEditorState();
}

class _AlarmEditorState extends State<_AlarmEditor> {
  late TimeOfDay _time;
  late final TextEditingController _label;
  late Set<int> _days;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final a = widget.alarm;
    _time = a == null
        ? TimeOfDay.fromDateTime(DateTime.now().add(const Duration(hours: 1)))
        : TimeOfDay(hour: a.hour, minute: a.minute);
    _label = TextEditingController(text: a?.label ?? '');
    _days = {...?a?.days};
  }

  @override
  void dispose() {
    _label.dispose();
    super.dispose();
  }

  Future<void> _pickTime() async {
    final t = await showTimePicker(context: context, initialTime: _time);
    if (t != null) setState(() => _time = t);
  }

  /// The sheet is closed FIRST and the work happens after, so a slow or
  /// failing notification call can never leave the sheet stuck open. Any
  /// problem is shown as a message on the main screen afterwards.
  Future<void> _save() async {
    if (_busy) return;
    setState(() => _busy = true);
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final store = AlarmStore.instance;
    final days = _days.toList()..sort();
    final alarm = AlarmItem(
      id: widget.alarm?.id ?? store.newId(),
      hour: _time.hour,
      minute: _time.minute,
      label: _label.text.trim(),
      days: days,
      enabled: true,
    );
    nav.pop();
    try {
      final scheduled = await store.upsert(alarm);
      messenger.showSnackBar(SnackBar(
        content: Text(scheduled
            ? tr('Alarm set')
            : tr('Saved, but the alarm could not be scheduled. Check notification permissions in Settings.')),
      ));
    } catch (_) {
      messenger.showSnackBar(
          SnackBar(content: Text(tr('Something went wrong. Please try again.'))));
    }
  }

  Future<void> _delete() async {
    final a = widget.alarm;
    if (a == null || _busy) return;
    setState(() => _busy = true);
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    nav.pop();
    try {
      await AlarmStore.instance.remove(a.id);
    } catch (_) {
      messenger.showSnackBar(
          SnackBar(content: Text(tr('Something went wrong. Please try again.'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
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
              Text(widget.alarm == null ? 'New alarm' : 'Edit alarm',
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              Center(
                child: TextButton(
                  onPressed: _pickTime,
                  child: Text(
                    _time.format(context),
                    style: const TextStyle(
                        fontSize: 54,
                        fontWeight: FontWeight.w300,
                        color: AppColors.ink),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _label,
                decoration: InputDecoration(hintText: tr('Label (optional)')),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 6,
                children: [
                  for (var d = 1; d <= 7; d++)
                    FilterChip(
                      label: Text(weekdayShort(d)),
                      selected: _days.contains(d),
                      showCheckmark: false,
                      selectedColor: AppColors.accentSoft,
                      backgroundColor: Theme.of(context).colorScheme.surface.withOpacity(0.72),
                      side: BorderSide.none,
                      onSelected: (v) =>
                          setState(() => v ? _days.add(d) : _days.remove(d)),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                _days.isEmpty ? 'Rings once' : daysSummary(_days.toList()),
                style: const TextStyle(color: AppColors.muted, fontSize: 12.5),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  if (widget.alarm != null)
                    IconButton(
                      onPressed: _busy ? null : _delete,
                      tooltip: tr('Delete'),
                      icon: const Icon(Icons.delete_outline_rounded,
                          color: AppColors.high),
                    ),
                  Expanded(
                    child: FilledButton(
                      onPressed: _busy ? null : _save,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.accent,
                        padding: const EdgeInsets.symmetric(vertical: 14),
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
