import 'package:flutter/material.dart' hide Text;
import 'text.dart';
import '../services/l10n.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../models/cal_event.dart';
import '../screens/event_editor_sheet.dart';
import '../services/event_store.dart';
import '../theme/app_theme.dart';
import 'glass_card.dart';
import 'star_button.dart';

class EventTile extends StatelessWidget {
  final CalEvent event;

  /// The day being displayed (matters for repeating items).
  final DateTime? day;
  final bool showDate;

  const EventTile({super.key, required this.event, this.day, this.showDate = false});

  @override
  Widget build(BuildContext context) {
    final messenger = ScaffoldMessenger.of(context);
    final start = day == null ? event.start : event.startOn(day!);
    final end = day == null ? event.end : event.endOn(day!);
    final t = DateFormat('HH:mm');
    final color = categoryColor(event.category);

    final meta = <String>[
      if (showDate) DateFormat('EEE d MMM').format(start),
      (event.category == Category.birthday || event.allDay)
          ? 'All day'
          : '${t.format(start)} – ${t.format(end)}',
      event.category.label,
      if (event.repeatText != null && event.category != Category.birthday)
        event.repeatText!,
    ];

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Dismissible(
        key: ValueKey('tile-${event.id}-${start.toIso8601String()}-$showDate'),
        direction: DismissDirection.endToStart,
        onDismissed: (_) {
          final removed = event;
          EventStore.instance.remove(removed.id);
          messenger.showSnackBar(SnackBar(
            content: Text('Deleted "${removed.title}"'),
            action: SnackBarAction(
              label: tr('Undo'),
              textColor: Colors.white,
              onPressed: () => EventStore.instance.add(removed),
            ),
          ));
        },
        background: Container(
          alignment: AlignmentDirectional.centerEnd,
          padding: const EdgeInsetsDirectional.only(end: 24),
          child: const Icon(Icons.delete_outline_rounded, color: AppColors.high),
        ),
        child: GlassCard(
          padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
          radius: 22,
          onTap: () => showEventEditor(context, event: event, day: day),
          child: Row(
            children: [
              if (event.needsCompletion)
                GestureDetector(
                  onTap: () {
                    HapticFeedback.mediumImpact();
                    EventStore.instance.toggleDone(event.id, day: event.occurrenceDay);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: event.done ? AppColors.mint : Colors.transparent,
                      border: Border.all(
                        color: event.done ? AppColors.mint : AppColors.faint,
                        width: 2,
                      ),
                    ),
                    child: AnimatedScale(
                      scale: event.done ? 1.0 : 0.0,
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutBack,
                      child: const Icon(Icons.check_rounded, size: 16, color: Colors.white),
                    ),
                  ),
                )
              else
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: color.withOpacity(0.14),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(categoryIcon(event.category), size: 18, color: color),
                ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      event.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                        decoration: event.done ? TextDecoration.lineThrough : null,
                        color: event.done ? AppColors.faint : AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      meta.join(' · '),
                      style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
                    ),
                  ],
                ),
              ),
              if (event.needsCompletion && !event.done) ...[
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: priorityColor(event.priority),
                    shape: BoxShape.circle,
                  ),
                ),
                StarButton(event: event),
              ] else
                const SizedBox(width: 8),
            ],
          ),
        ),
      ),
    );
  }
}
