import 'package:flutter/material.dart' hide Text;
import '../services/l10n.dart';
import '../services/notification_service.dart';
import '../services/settings_store.dart';
import '../theme/app_theme.dart';
import '../widgets/glass_background.dart';
import '../widgets/glass_card.dart';
import '../widgets/text.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _pc = PageController();
  final _key = TextEditingController();
  final _server = TextEditingController();
  int _page = 0;
  static const _pages = 4;

  @override
  void dispose() {
    _pc.dispose();
    _key.dispose();
    _server.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    await SettingsStore.instance.save(
      apiKey: _key.text.isEmpty ? null : _key.text,
      serverUrl: _server.text.isEmpty ? null : _server.text,
      onboarded: true,
    );
    await NotificationService.instance
        .setWeeklyReview(SettingsStore.instance.weeklyReview);
  }

  void _next() {
    if (_page == _pages - 1) {
      _finish();
    } else {
      _pc.nextPage(
          duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = SettingsStore.instance;
    return GlassBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: PageView(
                  controller: _pc,
                  onPageChanged: (i) => setState(() => _page = i),
                  children: [
                    _Page(
                      icon: Icons.calendar_month_rounded,
                      title: 'Welcome to Glass Calendar',
                      body:
                          'A calm planner that reads your schedule, remembers your notes and reminds you at the right time.',
                      extra: ListenableBuilder(
                        listenable: s,
                        builder: (context, _) => SegmentedButton<String>(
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
                            selectedBackgroundColor: AppColors.accentSoft,
                            selectedForegroundColor: AppColors.accent,
                            foregroundColor: AppColors.muted,
                          ),
                        ),
                      ),
                    ),
                    const _Page(
                      icon: Icons.auto_awesome_rounded,
                      title: 'Everything in one place',
                      body:
                          'Snap a photo of your timetable, jot notes that link to the right exam, and let the AI plan your revision.',
                      extra: Column(
                        children: [
                          _Bullet(Icons.document_scanner_rounded, 'Photo import'),
                          _Bullet(Icons.sticky_note_2_rounded, 'Notes that remember'),
                          _Bullet(Icons.style_rounded, 'Flashcards and study plan'),
                          _Bullet(Icons.mic_rounded, 'Talk to the assistant'),
                        ],
                      ),
                    ),
                    _Page(
                      icon: Icons.notifications_active_rounded,
                      title: 'Stay on time',
                      body:
                          'Allow notifications so reminders, alarms and study sessions can reach you, with Done and Snooze buttons right on them.',
                      extra: FilledButton.icon(
                        onPressed: () =>
                            NotificationService.instance.requestPermissions(),
                        icon: const Icon(Icons.check_rounded),
                        label: const Text('Allow notifications'),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.accent,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 24, vertical: 14),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(18)),
                        ),
                      ),
                    ),
                    _Page(
                      icon: Icons.key_rounded,
                      title: 'Turn on the AI',
                      body:
                          'Paste a Gemini API key, or the address of your own server. You can skip this and do it later in Settings.',
                      extra: Column(
                        children: [
                          TextField(
                            controller: _key,
                            obscureText: true,
                            autocorrect: false,
                            decoration:
                                InputDecoration(hintText: tr('Gemini API key')),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _server,
                            keyboardType: TextInputType.url,
                            autocorrect: false,
                            decoration: InputDecoration(
                                hintText: tr('Server URL (optional)')),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
                child: Row(
                  children: [
                    Row(
                      children: [
                        for (var i = 0; i < _pages; i++)
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 250),
                            margin: const EdgeInsetsDirectional.only(end: 6),
                            width: i == _page ? 22 : 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: i == _page ? AppColors.accent : AppColors.faint,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                      ],
                    ),
                    const Spacer(),
                    if (_page < _pages - 1)
                      TextButton(
                        onPressed: _finish,
                        child: const Text('Skip'),
                      ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: _next,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.accent,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 28, vertical: 14),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18)),
                      ),
                      child: Text(_page == _pages - 1 ? 'Get started' : 'Next'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Page extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;
  final Widget extra;
  const _Page({
    required this.icon,
    required this.title,
    required this.body,
    required this.extra,
  });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 40, 24, 24),
      child: Column(
        children: [
          Container(
            width: 104,
            height: 104,
            decoration: BoxDecoration(
              color: AppColors.accentSoft,
              borderRadius: BorderRadius.circular(34),
            ),
            child: Icon(icon, size: 52, color: AppColors.accent),
          ),
          const SizedBox(height: 28),
          Text(title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          Text(body,
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontSize: 16, height: 1.45, color: AppColors.muted)),
          const SizedBox(height: 28),
          extra,
        ],
      ),
    );
  }
}

class _Bullet extends StatelessWidget {
  final IconData icon;
  final String label;
  const _Bullet(this.icon, this.label);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassCard(
        radius: 20,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Icon(icon, color: AppColors.accent),
            const SizedBox(width: 14),
            Expanded(
                child: Text(label,
                    style: const TextStyle(
                        fontSize: 15.5, fontWeight: FontWeight.w600))),
          ],
        ),
      ),
    );
  }
}
