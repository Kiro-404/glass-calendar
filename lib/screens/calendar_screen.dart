import 'package:flutter/material.dart' hide Text;
import '../widgets/text.dart';
import 'package:intl/intl.dart';
import 'package:table_calendar/table_calendar.dart';
import '../models/cal_event.dart';
import '../services/app_share.dart';
import '../services/event_store.dart';
import '../services/l10n.dart';
import '../services/occasions.dart';
import '../theme/app_theme.dart';
import '../widgets/chips.dart';
import '../widgets/event_tile.dart';
import '../widgets/glass_card.dart';
import 'event_editor_sheet.dart';
import 'import_flow.dart';
import 'settings_screen.dart';

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  final _store = EventStore.instance;
  DateTime _focused = DateTime.now();
  DateTime _selected = DateTime.now();
  CalendarFormat _format = CalendarFormat.month;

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

  void _goToday() => setState(() {
        _focused = DateTime.now();
        _selected = DateTime.now();
      });

  @override
  Widget build(BuildContext context) {
    final events = _store.forDay(_selected);
    final occasions = Occasions.forDay(_selected);

    return Stack(
      children: [
        ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 140),
          children: [
            Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: _goToday,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(DateFormat('MMMM').format(_focused),
                            style: const TextStyle(
                                fontSize: 32, fontWeight: FontWeight.w800, height: 1.1)),
                        Text(DateFormat('yyyy').format(_focused),
                            style: const TextStyle(fontSize: 14, color: AppColors.muted)),
                      ],
                    ),
                  ),
                ),
                _RoundIcon(
                  icon: Icons.ios_share_rounded,
                  onTap: () => AppShare.shareApp(context),
                ),
                const SizedBox(width: 8),
                _RoundIcon(
                  icon: Icons.tune_rounded,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const SettingsScreen()),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            GlassCard(
              padding: const EdgeInsets.fromLTRB(6, 10, 6, 8),
              radius: 28,
              child: TableCalendar<Object>(
                firstDay: DateTime.utc(2020, 1, 1),
                lastDay: DateTime.utc(2100, 12, 31),
                focusedDay: _focused,
                locale: L10n.lang,
                calendarFormat: _format,
                availableCalendarFormats: const {
                  CalendarFormat.month: 'Month',
                  CalendarFormat.week: 'Week',
                },
                startingDayOfWeek: StartingDayOfWeek.saturday,
                selectedDayPredicate: (d) => isSameDay(d, _selected),
                eventLoader: (day) =>
                    <Object>[..._store.forDay(day), ...Occasions.forDay(day)],
                onDaySelected: (sel, foc) => setState(() {
                  _selected = sel;
                  _focused = foc;
                }),
                onPageChanged: (f) => setState(() => _focused = f),
                headerVisible: false,
                daysOfWeekHeight: 28,
                rowHeight: 48,
                daysOfWeekStyle: const DaysOfWeekStyle(
                  weekdayStyle: TextStyle(
                      color: AppColors.muted, fontSize: 12, fontWeight: FontWeight.w600),
                  weekendStyle: TextStyle(
                      color: AppColors.faint, fontSize: 12, fontWeight: FontWeight.w600),
                ),
                calendarStyle: const CalendarStyle(
                  outsideDaysVisible: false,
                  defaultTextStyle: TextStyle(color: AppColors.ink),
                  weekendTextStyle: TextStyle(color: AppColors.muted),
                  todayDecoration: BoxDecoration(
                    color: AppColors.accentSoft,
                    shape: BoxShape.circle,
                  ),
                  todayTextStyle: TextStyle(
                      color: AppColors.accent, fontWeight: FontWeight.w700),
                  selectedDecoration: BoxDecoration(
                    color: AppColors.accent,
                    shape: BoxShape.circle,
                  ),
                  selectedTextStyle:
                      TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                ),
                calendarBuilders: CalendarBuilders<Object>(
                  markerBuilder: (context, day, items) {
                    if (items.isEmpty) return null;
                    final colors = <Color>[];
                    for (final e in items) {
                      final c = e is Occasion
                          ? AppColors.mint
                          : ((e as CalEvent).category == Category.birthday
                              ? AppColors.rose
                              : AppColors.accent);
                      if (!colors.contains(c)) colors.add(c);
                    }
                    return Positioned(
                      bottom: 4,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final c in colors.take(3))
                            Container(
                              width: 5,
                              height: 5,
                              margin: const EdgeInsets.symmetric(horizontal: 1.5),
                              decoration: BoxDecoration(color: c, shape: BoxShape.circle),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: Text(
                    DateFormat('EEEE, d MMM').format(_selected),
                    style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
                  ),
                ),
                IconButton(
                  tooltip: _format == CalendarFormat.month ? 'Week view' : 'Month view',
                  onPressed: () => setState(() => _format =
                      _format == CalendarFormat.month
                          ? CalendarFormat.week
                          : CalendarFormat.month),
                  icon: Icon(
                    _format == CalendarFormat.month
                        ? Icons.unfold_less_rounded
                        : Icons.unfold_more_rounded,
                    color: AppColors.muted,
                  ),
                ),
              ],
            ),
            if (occasions.isNotEmpty) ...[
              const SizedBox(height: 4),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final o in occasions)
                    InfoChip(
                        icon: Icons.celebration_rounded,
                        label: o.label,
                        color: AppColors.mint),
                ],
              ),
              const SizedBox(height: 12),
            ] else
              const SizedBox(height: 6),
            if (events.isEmpty)
              const GlassCard(
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 6),
                    child: Text('Nothing planned for this day',
                        style: TextStyle(color: AppColors.muted)),
                  ),
                ),
              ),
            for (final e in events) EventTile(event: e, day: _selected),
          ],
        ),
        PositionedDirectional(
          end: 20,
          bottom: 100,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FloatingActionButton.small(
                heroTag: null,
                onPressed: () => ImportFlow.run(context),
                backgroundColor: Theme.of(context).colorScheme.surface,
                foregroundColor: AppColors.accent,
                elevation: 2,
                tooltip: tr('Import schedule from a photo'),
                child: const Icon(Icons.document_scanner_rounded),
              ),
              const SizedBox(height: 12),
              FloatingActionButton(
                heroTag: null,
                onPressed: () => showEventEditor(context, day: _selected),
                backgroundColor: AppColors.accent,
                foregroundColor: Colors.white,
                elevation: 3,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                child: const Icon(Icons.add_rounded, size: 30),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _RoundIcon extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  const _RoundIcon({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      padding: const EdgeInsets.all(10),
      radius: 16,
      onTap: onTap,
      child: Icon(icon, size: 20, color: AppColors.ink),
    );
  }
}
