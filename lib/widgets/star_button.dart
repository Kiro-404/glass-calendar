import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/cal_event.dart';
import '../services/event_store.dart';
import '../theme/app_theme.dart';

class StarButton extends StatelessWidget {
  final CalEvent event;
  const StarButton({super.key, required this.event});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      visualDensity: VisualDensity.compact,
      tooltip: event.pinned ? 'Unpin' : 'Pin as priority',
      onPressed: () {
        HapticFeedback.selectionClick();
        EventStore.instance.togglePin(event.id);
      },
      icon: Icon(
        event.pinned ? Icons.star_rounded : Icons.star_border_rounded,
        color: event.pinned ? AppColors.gold : AppColors.faint,
        size: 26,
      ),
    );
  }
}
