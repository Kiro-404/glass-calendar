import 'package:flutter/material.dart' hide Text;
import '../widgets/text.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import '../models/cal_event.dart';
import '../services/event_store.dart';
import '../services/gemini_service.dart';
import '../services/import_dedup.dart';
import '../services/l10n.dart';
import '../services/settings_store.dart';
import '../theme/app_theme.dart';
import '../widgets/glass_card.dart';
import 'settings_screen.dart';

/// Photo -> events: pick or take a picture of a schedule and let Gemini
/// add everything it finds. Shows a summary with Undo afterwards.
class ImportFlow {
  static String _mimeFor(String path) {
    final p = path.toLowerCase();
    if (p.endsWith('.png')) return 'image/png';
    if (p.endsWith('.webp')) return 'image/webp';
    return 'image/jpeg';
  }

  static Future<void> run(BuildContext context) async {
    if (!SettingsStore.instance.hasAi) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Add your Gemini API key in Settings first.')),
      );
      await Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => const SettingsScreen()));
      return;
    }

    final source = await showModalBottomSheet<ImageSource>(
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
              const Text('Import a schedule',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              const Text('Timetable, exam dates, assignment list, planner...',
                  style: TextStyle(color: AppColors.muted)),
              const SizedBox(height: 14),
              ListTile(
                leading: const Icon(Icons.photo_camera_rounded, color: AppColors.accent),
                title: const Text('Take a photo'),
                onTap: () => Navigator.pop(ctx, ImageSource.camera),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_rounded, color: AppColors.accent),
                title: const Text('Choose from gallery'),
                onTap: () => Navigator.pop(ctx, ImageSource.gallery),
              ),
            ],
          ),
        ),
      ),
    );
    if (source == null || !context.mounted) return;

    final XFile? picked;
    try {
      picked = await ImagePicker()
          .pickImage(source: source, maxWidth: 1600, imageQuality: 80);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open the camera or gallery.')),
        );
      }
      return;
    }
    if (picked == null || !context.mounted) return;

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
                Text('Reading your schedule...',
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

    List<CalEvent> items;
    try {
      final bytes = await picked.readAsBytes();
      items = await GeminiService.instance.extractSchedule(bytes, _mimeFor(picked.path));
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

    if (items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No schedule items found in that photo.')),
      );
      return;
    }

    // Review first: nothing is saved until the person confirms.
    final chosen = await _review(context, items);
    if (chosen == null || chosen.isEmpty || !context.mounted) return;
    await EventStore.instance.addAll(chosen);
    if (!context.mounted) return;
    await _summary(context, chosen);
  }

  static String _when(CalEvent e) => e.repeat == Repeat.weekly
      ? 'Every ${DateFormat('EEE').format(e.start)} ${DateFormat('HH:mm').format(e.start)}'
      : DateFormat('d MMM HH:mm').format(e.start);

  /// Lets the person uncheck wrong rows. Items that already exist in the
  /// calendar start unchecked so re-importing a photo adds no duplicates.
  static Future<List<CalEvent>?> _review(
      BuildContext context, List<CalEvent> items) {
    final existing = EventStore.instance.all;
    final dup = [for (final e in items) importIsDuplicate(existing, e)];
    final selected = [for (final d in dup) !d];
    return showModalBottomSheet<List<CalEvent>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) {
          final count = selected.where((v) => v).length;
          return Padding(
            padding: const EdgeInsets.all(12),
            child: GlassCard(
              radius: 30,
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Review before adding',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  const Text('Uncheck anything that was read wrongly.',
                      style: TextStyle(color: AppColors.muted)),
                  const SizedBox(height: 12),
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        for (var i = 0; i < items.length; i++)
                          CheckboxListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            controlAffinity: ListTileControlAffinity.leading,
                            value: selected[i],
                            onChanged: (v) => setS(() => selected[i] = v ?? false),
                            title: Text(items[i].title,
                                maxLines: 1, overflow: TextOverflow.ellipsis),
                            subtitle: Text(
                              dup[i]
                                  ? '${tr(_when(items[i]))}  -  ${tr('Already in your calendar')}'
                                  : tr(_when(items[i])),
                              style: const TextStyle(
                                  fontSize: 12.5, color: AppColors.muted),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('Cancel'),
                      ),
                      const Spacer(),
                      FilledButton(
                        onPressed: count == 0
                            ? null
                            : () => Navigator.pop(ctx, [
                                  for (var i = 0; i < items.length; i++)
                                    if (selected[i]) items[i],
                                ]),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.accent,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 28, vertical: 14),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16)),
                        ),
                        child: Text('Add $count'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  static Future<void> _summary(BuildContext context, List<CalEvent> items) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(12),
        child: GlassCard(
          radius: 30,
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.check_circle_rounded, color: AppColors.mint),
                  const SizedBox(width: 8),
                  Text('Added ${items.length} item${items.length == 1 ? '' : 's'}',
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                ],
              ),
              const SizedBox(height: 12),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final e in items)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          children: [
                            Icon(categoryIcon(e.category),
                                size: 18, color: categoryColor(e.category)),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(e.title,
                                  maxLines: 1, overflow: TextOverflow.ellipsis),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              e.repeat == Repeat.weekly
                                  ? 'Every ${DateFormat('EEE').format(e.start)} ${DateFormat('HH:mm').format(e.start)}'
                                  : DateFormat('d MMM HH:mm').format(e.start),
                              style: const TextStyle(
                                  fontSize: 12.5, color: AppColors.muted),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  TextButton(
                    onPressed: () async {
                      await EventStore.instance.removeMany(items.map((e) => e.id));
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                    style: TextButton.styleFrom(foregroundColor: AppColors.high),
                    child: const Text('Undo all'),
                  ),
                  const Spacer(),
                  FilledButton(
                    onPressed: () => Navigator.pop(ctx),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.accent,
                      padding:
                          const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16)),
                    ),
                    child: const Text('Done'),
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
