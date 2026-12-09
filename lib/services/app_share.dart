import 'package:flutter/material.dart' hide Text;
import '../widgets/text.dart';
import 'package:share_plus/share_plus.dart';
import '../screens/settings_screen.dart';
import 'settings_store.dart';

class AppShare {
  /// Opens the system share sheet with the app's download link.
  /// If no link is configured yet, sends the user to Settings to add it.
  static Future<void> shareApp(BuildContext context) async {
    final url = SettingsStore.instance.shareUrl.trim();
    if (url.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Add your download link in Settings first.')),
      );
      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const SettingsScreen()),
      );
      return;
    }
    await Share.share(
      'Check out Glass Calendar: a calm, smart calendar with an AI assistant, '
      'tasks, timer and alarms.\n$url',
    );
  }
}
