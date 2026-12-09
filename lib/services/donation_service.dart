import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

/// Controls the optional, non-intrusive donation reminder.
///
/// The donation link is kept in one place so it is easy to change later.
/// The app never shows the reminder on every launch:
/// - first reminder: after 7 days from first install/use
/// - then: at most once every 30 days
/// - a reminder can be shown from the More page at any time
class DonationService {
  DonationService._();
  static final DonationService instance = DonationService._();

  static const String donationUrl =
      'https://www.nakopay.com/l/plink_mz03mojtr3s';

  static const String _firstSeenKey = 'donation_first_seen_at';
  static const String _lastPromptKey = 'donation_last_prompt_at';

  static const Duration firstDelay = Duration(days: 7);
  static const Duration promptInterval = Duration(days: 30);

  Future<SharedPreferences> get _prefs => SharedPreferences.getInstance();

  Future<void> initialize() async {
    final prefs = await _prefs;
    if (!prefs.containsKey(_firstSeenKey)) {
      await prefs.setInt(_firstSeenKey, DateTime.now().millisecondsSinceEpoch);
    }
  }

  Future<bool> shouldShowAutomaticPrompt() async {
    final prefs = await _prefs;
    final firstSeen = _readDate(prefs, _firstSeenKey);
    if (firstSeen == null) {
      await initialize();
      return false;
    }

    final now = DateTime.now();
    if (now.difference(firstSeen) < firstDelay) return false;

    final lastPrompt = _readDate(prefs, _lastPromptKey);
    if (lastPrompt != null &&
        now.difference(lastPrompt) < promptInterval) {
      return false;
    }

    return true;
  }

  Future<void> markPromptShown() async {
    final prefs = await _prefs;
    await prefs.setInt(_lastPromptKey, DateTime.now().millisecondsSinceEpoch);
  }

  Future<void> openDonationPage() async {
    final uri = Uri.parse(donationUrl);
    final launched = await launchUrl(
      uri,
      mode: LaunchMode.externalApplication,
    );

    if (!launched) {
      await launchUrl(uri, mode: LaunchMode.platformDefault);
    }
  }

  DateTime? _readDate(SharedPreferences prefs, String key) {
    final value = prefs.getInt(key);
    return value == null ? null : DateTime.fromMillisecondsSinceEpoch(value);
  }
}
