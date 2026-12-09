import 'package:flutter/material.dart' hide Text;
import '../services/donation_service.dart';
import '../services/inbox_store.dart';
import '../theme/app_theme.dart';
import '../widgets/glass_card.dart';
import '../widgets/sub_page.dart';
import '../widgets/text.dart';
import 'alarm_screen.dart';
import 'inbox_screen.dart';
import 'notes_screen.dart';
import 'settings_screen.dart';
import 'timer_screen.dart';

/// Everything that is not a main tab.
///
/// The donation option intentionally lives here instead of the main
/// navigation bar, so it is always available without constantly being
/// pushed in front of the user.
class MoreScreen extends StatefulWidget {
  const MoreScreen({super.key});

  @override
  State<MoreScreen> createState() => _MoreScreenState();
}

class _MoreScreenState extends State<MoreScreen> {
  bool _showingDonationPrompt = false;

  void _open(BuildContext context, String title, Widget child) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SubPage(title: title, child: child),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _maybeShowDonationPrompt();
    });
  }

  Future<void> _maybeShowDonationPrompt() async {
    if (!mounted || _showingDonationPrompt) return;

    final shouldShow =
        await DonationService.instance.shouldShowAutomaticPrompt();
    if (!mounted || !shouldShow) return;

    _showingDonationPrompt = true;
    await DonationService.instance.markPromptShown();

    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (context) => const _DonationDialog(),
    );

    _showingDonationPrompt = false;
  }

  Future<void> _openDonation() async {
    try {
      await DonationService.instance.openDonationPage();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Could not open the donation page.',
            style: const TextStyle(color: Colors.white),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
      children: [
        const Text(
          'More',
          style: TextStyle(fontSize: 32, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 12),
        ListenableBuilder(
          listenable: InboxStore.instance,
          builder: (context, _) => _Tile(
            icon: Icons.inbox_rounded,
            title: 'Inbox',
            subtitle: 'Capture now, file later',
            badge: InboxStore.instance.freshCount,
            onTap: () => _open(context, 'Inbox', const InboxScreen()),
          ),
        ),
        _Tile(
          icon: Icons.sticky_note_2_rounded,
          title: 'Notes',
          subtitle: 'Notes, summaries and flashcards',
          onTap: () => _open(context, 'Notes', const NotesScreen()),
        ),
        _Tile(
          icon: Icons.timer_rounded,
          title: 'Timer',
          subtitle: 'Pomodoro focus sessions',
          onTap: () => _open(context, 'Timer', const TimerScreen()),
        ),
        _Tile(
          icon: Icons.alarm_rounded,
          title: 'Alarm',
          subtitle: 'Alarms and wake-ups',
          onTap: () => _open(context, 'Alarm', const AlarmScreen()),
        ),
        _Tile(
          icon: Icons.settings_rounded,
          title: 'Settings',
          subtitle: 'AI providers, backup, language, theme',
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const SettingsScreen()),
          ),
        ),
        const SizedBox(height: 10),
        _DonationTile(onTap: _openDonation),
      ],
    );
  }
}

class _DonationTile extends StatelessWidget {
  final VoidCallback onTap;

  const _DonationTile({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final isAr = Directionality.of(context) == TextDirection.rtl;

    return GlassCard(
      radius: 22,
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              color: AppColors.accent.withOpacity(0.12),
            ),
            child: const Icon(
              Icons.favorite_rounded,
              color: AppColors.accent,
              size: 24,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment:
                  CrossAxisAlignment.start,
              children: [
                Text(
                  isAr ? 'ادعم تطوير التطبيق ❤️' : 'Support the app ❤️',
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  isAr
                      ? 'لو التطبيق فادك، مساهمتك الصغيرة بتساعدني أكمل تطويره.'
                      : 'If the app helps you, a small contribution helps keep it improving.',
                  style: const TextStyle(
                    fontSize: 12.2,
                    color: AppColors.muted,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          const Icon(Icons.chevron_right_rounded, color: AppColors.faint),
        ],
      ),
    );
  }
}

class _DonationDialog extends StatelessWidget {
  const _DonationDialog();

  @override
  Widget build(BuildContext context) {
    final isAr = Directionality.of(context) == TextDirection.rtl;

    return AlertDialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(28),
      ),
      title: Text(
        isAr ? 'ممكن تساعدني أكمل؟ ❤️' : 'Could you help me keep going? ❤️',
        style: const TextStyle(fontWeight: FontWeight.w800),
      ),
      content: Text(
        isAr
            ? 'لو التطبيق بيساعدك في تنظيم مذاكرتك ووقتك، ولو حابب تدعم تطويره، أي مساهمة حتى لو بسيطة هتفرق معايا. ولو مش مناسب لك، مفيش أي مشكلة خالص — التطبيق هيكمل شغال معاك عادي.'
            : 'If the app helps you organize your study and time, and you would like to support its development, any contribution — even a small one — makes a difference. If not, no worries at all. The app will keep working normally for you.',
        style: const TextStyle(
          fontSize: 14,
          height: 1.5,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(isAr ? 'مش دلوقتي' : 'Maybe later'),
        ),
        FilledButton.icon(
          onPressed: () async {
            Navigator.of(context).pop();
            try {
              await DonationService.instance.openDonationPage();
            } catch (_) {}
          },
          icon: const Icon(Icons.favorite_rounded, size: 18),
          label: Text(isAr ? 'ادعم التطوير' : 'Support development'),
        ),
      ],
    );
  }
}

class _Tile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final int badge;
  final VoidCallback onTap;

  const _Tile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.badge = 0,
  });

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: GlassCard(
          radius: 22,
          onTap: onTap,
          child: Row(
            children: [
              Icon(icon, color: AppColors.accent, size: 26),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              if (badge > 0)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.accent,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '$badge',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.faint,
              ),
            ],
          ),
        ),
      );
}
