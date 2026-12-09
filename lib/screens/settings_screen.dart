import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../services/ai_provider.dart';
import '../services/alarm_store.dart';
import '../services/app_share.dart';
import '../services/backup_service.dart';
import '../services/ics.dart';
import '../services/gemini_service.dart';
import '../services/l10n.dart';
import '../services/notification_service.dart';
import '../services/ringtone_picker.dart';
import '../services/settings_store.dart';
import '../theme/app_theme.dart';
import '../widgets/glass_background.dart';
import '../widgets/glass_card.dart';
import '../widgets/text.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _key;
  late final TextEditingController _server;
  late final TextEditingController _model;
  late final TextEditingController _baseUrl;
  late final TextEditingController _token;
  late final TextEditingController _link;
  bool _hideKey = true;
  Future<NotificationHealth> _health = NotificationService.instance.health();
  bool _busy = false;
  String _ringtoneName = '';

  @override
  void initState() {
    super.initState();
    final s = SettingsStore.instance;
    _key = TextEditingController(text: s.apiKey);
    _server = TextEditingController(text: s.serverUrl);
    _model = TextEditingController(text: s.aiModel);
    _baseUrl = TextEditingController(text: s.baseUrlFor(s.provider));
    _token = TextEditingController(text: s.appToken);
    _link = TextEditingController(text: s.shareUrl);
    _ringtoneName = s.alarmSoundUri.isEmpty ? '' : s.alarmSoundName;
    if (_ringtoneName.isEmpty && s.alarmSoundUri.isNotEmpty) {
      RingtonePicker.title(s.alarmSoundUri).then((name) {
        if (mounted) setState(() => _ringtoneName = name);
      });
    }
  }

  Future<void> _pickRingtone() async {
    final s = SettingsStore.instance;
    try {
      final uri = await RingtonePicker.pick(
          currentUri: s.alarmSoundUri.isEmpty ? null : s.alarmSoundUri);
      final name = await RingtonePicker.title(uri);
      await s.save(alarmSoundUri: uri, alarmSoundName: uri.isEmpty ? '' : name);
      // Re-schedule on the new channel first, then drop the old channels.
      await AlarmStore.instance.rescheduleAll();
      await NotificationService.instance.applyAlarmSound();
      if (mounted) setState(() => _ringtoneName = name);
      _snack(tr('Ringtone updated'));
    } on RingtonePickCancelled {
      // The person backed out of the picker — nothing to change.
    } catch (_) {
      _snack(tr('Could not open the ringtone picker on this device.'));
    }
  }

  @override
  void dispose() {
    _key.dispose();
    _server.dispose();
    _model.dispose();
    _baseUrl.dispose();
    _token.dispose();
    _link.dispose();
    super.dispose();
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  /// Keeps what was typed for the current service, then shows the saved
  /// key / model / address of the one just picked.
  Future<void> _switchProvider(String id) async {
    final st = SettingsStore.instance;
    if (st.provider == id) return;
    await st.save(
        apiKey: _key.text, aiModel: _model.text, aiBaseUrl: _baseUrl.text);
    await st.save(provider: id);
    if (!mounted) return;
    setState(() {
      _key.text = st.apiKey;
      _model.text = st.aiModel;
      _baseUrl.text = st.baseUrlFor(id);
    });
  }

  Future<void> _save() async {
    await SettingsStore.instance.save(
      apiKey: _key.text,
      serverUrl: _server.text,
      aiModel: _model.text,
      aiBaseUrl: _baseUrl.text,
      appToken: _token.text,
      shareUrl: _link.text,
    );
    _snack(tr('Saved'));
  }

  Future<bool> _confirm(String title, String body) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Continue')),
        ],
      ),
    );
    return ok == true;
  }

  /// Runs a long task with a spinner and friendly error handling.
  Future<void> _run(Future<String?> Function() task) async {
    setState(() => _busy = true);
    try {
      final msg = await task();
      if (msg != null) _snack(msg);
    } on GeminiException catch (e) {
      _snack(e.message);
    } on FormatException catch (e) {
      _snack(tr(e.message));
    } catch (_) {
      _snack(tr('Something went wrong. Check your connection and try again.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = SettingsStore.instance;
    return GlassBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          title: const Text('Settings', style: TextStyle(fontWeight: FontWeight.w800)),
          bottom: _busy
              ? const PreferredSize(
                  preferredSize: Size.fromHeight(3),
                  child: LinearProgressIndicator(minHeight: 3, color: AppColors.accent),
                )
              : null,
        ),
        body: ListenableBuilder(
          listenable: s,
          builder: (context, _) => ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
            children: [
              _Section(
                icon: Icons.language_rounded,
                title: 'Language and look',
                children: [
                  SegmentedButton<String>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: 'system', label: Text('Auto')),
                      ButtonSegment(value: 'en', label: Text('English')),
                      ButtonSegment(value: 'ar', label: Text('العربية')),
                    ],
                    selected: {s.lang},
                    onSelectionChanged: (v) => s.save(lang: v.first),
                    style: SegmentedButton.styleFrom(
                      backgroundColor: Theme.of(context).colorScheme.surface.withOpacity(0.72),
                      selectedBackgroundColor: Theme.of(context).colorScheme.primaryContainer,
                      selectedForegroundColor: Theme.of(context).colorScheme.primary,
                      foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  SegmentedButton<String>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: 'system', label: Text('Auto')),
                      ButtonSegment(value: 'light', label: Text('Light')),
                      ButtonSegment(value: 'dark', label: Text('Dark')),
                    ],
                    selected: {s.themeMode},
                    onSelectionChanged: (v) => s.save(themeMode: v.first),
                    style: SegmentedButton.styleFrom(
                      backgroundColor: Theme.of(context).colorScheme.surface.withOpacity(0.72),
                      selectedBackgroundColor: Theme.of(context).colorScheme.primaryContainer,
                      selectedForegroundColor: Theme.of(context).colorScheme.primary,
                      foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text('Light and dark themes use separate colour palettes.',
                      style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                ],
              ),
              _Section(
                icon: Icons.auto_awesome_rounded,
                title: 'AI',
                children: [
                  const Text(
                    'Pick the AI service you use. Your key stays on this device (secure storage). AI is optional: everything else works without it.',
                    style: TextStyle(color: AppColors.muted, fontSize: 13),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final p in AiProviders.all)
                        ChoiceChip(
                          label: Text(p.label),
                          selected: s.provider == p.id,
                          onSelected: (_) => _switchProvider(p.id),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _key,
                    obscureText: _hideKey,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: InputDecoration(
                      hintText: s.providerInfo.isGemini
                          ? tr('Gemini API key')
                          : tr('API key'),
                      suffixIcon: IconButton(
                        icon: Icon(_hideKey
                            ? Icons.visibility_rounded
                            : Icons.visibility_off_rounded),
                        onPressed: () => setState(() => _hideKey = !_hideKey),
                      ),
                    ),
                  ),
                  if (s.providerInfo.editableBaseUrl) ...[
                    const SizedBox(height: 10),
                    TextField(
                      controller: _baseUrl,
                      keyboardType: TextInputType.url,
                      autocorrect: false,
                      decoration: InputDecoration(
                        hintText: s.providerInfo.baseUrl.isEmpty
                            ? tr('Base URL, e.g. http://192.168.1.5:11434/v1')
                            : '${tr('Base URL')} (${s.providerInfo.baseUrl})',
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  TextField(
                    controller: _model,
                    autocorrect: false,
                    decoration: InputDecoration(
                        hintText: s.providerInfo.defaultModel.isEmpty
                            ? tr('Model name')
                            : '${tr('Model')} (${s.providerInfo.defaultModel})'),
                  ),
                  if (s.providerInfo.isGemini) ...[
                    const SizedBox(height: 10),
                    TextField(
                      controller: _server,
                      keyboardType: TextInputType.url,
                      autocorrect: false,
                      decoration: InputDecoration(hintText: tr('Server URL (optional)')),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _token,
                      obscureText: true,
                      autocorrect: false,
                      decoration: InputDecoration(hintText: tr('App token (optional)')),
                    ),
                  ],
                ],
              ),
              _Section(
                icon: Icons.notifications_active_rounded,
                title: 'Notifications',
                children: [
                  FutureBuilder<NotificationHealth>(
                    future: _health,
                    builder: (context, snap) {
                      final h = snap.data;
                      if (h == null || (h.enabled && h.exactAlarms)) {
                        return const SizedBox.shrink();
                      }
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(
                          !h.enabled
                              ? 'Notifications are turned off for this app, so reminders and alarms will not appear. Tap "Allow notifications".'
                              : 'Exact alarms are not allowed, so reminders may arrive a few minutes late. Tap "Allow notifications" to grant it. Some phones (Xiaomi, Oppo, Samsung...) also need battery optimisation turned off for this app.',
                          style: const TextStyle(fontSize: 12.5, color: AppColors.high),
                        ),
                      );
                    },
                  ),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      FilledButton.tonal(
                        onPressed: () async {
                          await NotificationService.instance.requestPermissions();
                          if (mounted) {
                            setState(() => _health = NotificationService.instance.health());
                          }
                        },
                        child: const Text('Allow notifications'),
                      ),
                      FilledButton.tonal(
                        onPressed: () => NotificationService.instance.showTest(),
                        child: const Text('Send a test'),
                      ),
                      FilledButton.tonal(
                        onPressed: () => NotificationService.instance.showTestAlarm(),
                        child: const Text('Test alarm sound'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Alarm ringtone',
                                style: TextStyle(fontWeight: FontWeight.w600)),
                            Text(
                              _ringtoneName.isEmpty ? tr('Default') : _ringtoneName,
                              style: const TextStyle(
                                  fontSize: 12.5, color: AppColors.muted),
                            ),
                          ],
                        ),
                      ),
                      OutlinedButton(
                        onPressed: _pickRingtone,
                        child: const Text('Choose'),
                      ),
                    ],
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: s.weeklyReview,
                    activeColor: AppColors.accent,
                    onChanged: (v) async {
                      await s.save(weeklyReview: v);
                      await NotificationService.instance.setWeeklyReview(v);
                    },
                    title: const Text('Weekly review',
                        style: TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: const Text('A summary reminder every Friday at 18:00',
                        style: TextStyle(fontSize: 12.5)),
                  ),
                ],
              ),
              _Section(
                icon: Icons.cloud_upload_rounded,
                title: 'Backup and restore',
                children: [
                  if (s.backupCode.isEmpty)
                    OutlinedButton.icon(
                      onPressed: () =>
                          s.save(backupCode: BackupService.newCode()),
                      icon: const Icon(Icons.vpn_key_rounded),
                      label: const Text('Create backup code'),
                    )
                  else
                    Row(
                      children: [
                        Expanded(
                          child: SelectableText(s.backupCode,
                              style: const TextStyle(
                                  fontFamily: 'monospace', fontSize: 13)),
                        ),
                        IconButton(
                          tooltip: tr('Copy'),
                          icon: const Icon(Icons.copy_rounded, size: 20),
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: s.backupCode));
                            _snack(tr('Copied'));
                          },
                        ),
                      ],
                    ),
                  const SizedBox(height: 4),
                  Text(
                    s.lastBackup.isEmpty
                        ? tr('Cloud backup needs your server URL above. Keep the code safe: it is the key to your backup.')
                        : '${tr('Last backup')}: ${DateFormat('d MMM yyyy HH:mm').format(DateTime.parse(s.lastBackup))}',
                    style: const TextStyle(fontSize: 12, color: AppColors.muted),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      FilledButton.tonalIcon(
                        onPressed: _busy
                            ? null
                            : () => _run(() async {
                                  await _save();
                                  await BackupService.uploadCloud();
                                  return tr('Backup saved');
                                }),
                        icon: const Icon(Icons.cloud_upload_rounded),
                        label: const Text('Back up now'),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: _busy
                            ? null
                            : () async {
                                if (!await _confirm('Restore from cloud?',
                                    'This replaces everything on this device with the backup.')) {
                                  return;
                                }
                                await _run(() async {
                                  await _save();
                                  await BackupService.restoreCloud();
                                  return tr('Restored');
                                });
                              },
                        icon: const Icon(Icons.cloud_download_rounded),
                        label: const Text('Restore'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _busy
                            ? null
                            : () => _run(() async {
                                  await BackupService.shareBackupFile();
                                  return null;
                                }),
                        icon: const Icon(Icons.ios_share_rounded),
                        label: const Text('Export file'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _busy
                            ? null
                            : () async {
                                if (!await _confirm('Restore from file?',
                                    'This replaces everything on this device with the backup.')) {
                                  return;
                                }
                                await _run(() async {
                                  final n = await BackupService.restoreFromFile();
                                  return n == null ? null : tr('Restored');
                                });
                              },
                        icon: const Icon(Icons.upload_file_rounded),
                        label: const Text('Import file'),
                      ),
                    ],
                  ),
                ],
              ),
              _Section(
                icon: Icons.event_repeat_rounded,
                title: 'Calendar file (.ics)',
                children: [
                  const Text(
                    'Move events to and from Google Calendar, Apple Calendar or Outlook with a standard .ics file.',
                    style: TextStyle(color: AppColors.muted, fontSize: 13),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _busy
                            ? null
                            : () => _run(() async {
                                  await BackupService.shareIcs();
                                  return null;
                                }),
                        icon: const Icon(Icons.ios_share_rounded),
                        label: const Text('Export events'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _busy
                            ? null
                            : () => _run(() async {
                                  final n = await BackupService.importIcs();
                                  if (n == null) return null;
                                  final lost = Ics.lastLostRecurrence;
                                  final tzLost = Ics.lastUnknownTimeZone;
                                  final warn = L10n.isAr
                                      ? [
                                          if (lost > 0)
                                            ' - تم تبسيط تكرار $lost حدث (لا يدعم التطبيق كل قواعد التكرار)',
                                          if (tzLost > 0)
                                            ' - $tzLost حدث بمنطقة زمنية غير معروفة اعتُبر بتوقيت جهازك',
                                        ].join()
                                      : [
                                          if (lost > 0)
                                            ' - $lost repeating event${lost == 1 ? '' : 's'} simplified (some recurrence rules are not supported)',
                                          if (tzLost > 0)
                                            ' - $tzLost event${tzLost == 1 ? '' : 's'} with an unknown time zone treated as local time',
                                        ].join();
                                  return (L10n.isAr
                                          ? 'تم استيراد $n حدث'
                                          : 'Imported $n event${n == 1 ? '' : 's'}') +
                                      warn;
                                }),
                        icon: const Icon(Icons.download_rounded),
                        label: const Text('Import events'),
                      ),
                    ],
                  ),
                ],
              ),
              _Section(
                icon: Icons.ios_share_rounded,
                title: 'Share the app',
                children: [
                  const Text(
                    'Paste the link where people can download the app, then share it with friends.',
                    style: TextStyle(color: AppColors.muted, fontSize: 13),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _link,
                    keyboardType: TextInputType.url,
                    autocorrect: false,
                    decoration: InputDecoration(hintText: tr('https://...')),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () async {
                      await _save();
                      if (context.mounted) await AppShare.shareApp(context);
                    },
                    icon: const Icon(Icons.ios_share_rounded),
                    label: const Text('Share download link'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.accent,
                      side: const BorderSide(color: AppColors.accent),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: _save,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.accent,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                ),
                child: const Text('Save'),
              ),
            ],
          ),
        ),
      ),
    );
  }

}

class _Section extends StatelessWidget {
  final IconData icon;
  final String title;
  final List<Widget> children;
  const _Section({required this.icon, required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: GlassCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: AppColors.accent),
                const SizedBox(width: 10),
                Text(title,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              ],
            ),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    );
  }
}
