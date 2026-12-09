import 'dart:ui' show Brightness, PlatformDispatcher;
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'ai_provider.dart';
import 'l10n.dart';

class SettingsStore extends ChangeNotifier {
  SettingsStore._();
  static final SettingsStore instance = SettingsStore._();

  /// Secrets live in the Android Keystore / iOS Keychain, never in
  /// SharedPreferences.
  static const _secure = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device),
  );

  /// Reads a secret; on first run after the upgrade, moves the old plain-text
  /// value out of SharedPreferences (removed only after the secure write).
  Future<String> _readSecret(SharedPreferences p, String key) async {
    try {
      final v = await _secure.read(key: key);
      if (v != null && v.isNotEmpty) return v;
    } catch (e) {
      debugPrint('Secure read failed for $key: $e');
    }
    final legacy = p.getString(key);
    if (legacy == null || legacy.isEmpty) return '';
    try {
      await _secure.write(key: key, value: legacy);
      await p.remove(key);
    } catch (e) {
      debugPrint('Could not move $key to secure storage: $e');
    }
    return legacy;
  }

  Future<void> _writeSecret(String key, String value) async {
    try {
      if (value.isEmpty) {
        await _secure.delete(key: key);
      } else {
        await _secure.write(key: key, value: value);
      }
    } catch (e) {
      debugPrint('Secure write failed for $key: $e');
    }
  }

  // Per-provider AI settings. Keys are secrets (secure storage).
  String _provider = 'gemini';
  final Map<String, String> _keys = {};
  final Map<String, String> _models = {};
  final Map<String, String> _baseUrls = {};
  String _shareUrl = '';
  String _serverUrl = '';
  String _appToken = '';
  String _backupCode = '';
  String _lang = 'system'; // system | en | ar
  String _theme = 'system'; // system | light | dark
  bool _onboarded = false;
  bool _weeklyReview = true;
  String _lastBackup = '';
  // '' means "use the device's default alarm sound".
  String _alarmSoundUri = '';
  String _alarmSoundName = '';

  /// Active AI provider id: gemini | xai | openrouter | custom.
  String get provider => _provider;
  AiProviderInfo get providerInfo => AiProviders.byId(_provider);

  /// The ACTIVE provider's API key.
  String get apiKey => _keys[_provider] ?? '';
  String keyFor(String provider) => _keys[provider] ?? '';
  String modelFor(String provider) => _models[provider] ?? '';
  String baseUrlFor(String provider) => _baseUrls[provider] ?? '';

  /// Base URL used for the active (OpenAI-compatible) provider.
  String get aiBaseUrl {
    final custom = _baseUrls[_provider] ?? '';
    return custom.isNotEmpty ? custom : providerInfo.baseUrl;
  }
  String get shareUrl => _shareUrl;
  String get serverUrl => _serverUrl;

  /// Model override for the active provider ('' = that provider's default).
  String get aiModel => _models[_provider] ?? '';
  String get appToken => _appToken;
  String get backupCode => _backupCode;
  String get lang => _lang;
  String get themeMode => _theme;
  bool get onboarded => _onboarded;
  bool get weeklyReview => _weeklyReview;
  String get lastBackup => _lastBackup;
  String get alarmSoundUri => _alarmSoundUri;
  String get alarmSoundName => _alarmSoundName;

  /// AI works with either a personal key or your own server.
  bool get hasAi {
    final info = providerInfo;
    if (info.isGemini) return apiKey.isNotEmpty || _serverUrl.isNotEmpty;
    if (!info.needsKey) return aiBaseUrl.isNotEmpty; // local / custom server
    return apiKey.isNotEmpty && aiBaseUrl.isNotEmpty;
  }

  String get effectiveLang {
    if (_lang == 'ar' || _lang == 'en') return _lang;
    return PlatformDispatcher.instance.locale.languageCode == 'ar' ? 'ar' : 'en';
  }

  bool isDark(Brightness platform) =>
      _theme == 'dark' || (_theme == 'system' && platform == Brightness.dark);

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    _provider = p.getString('ai_provider') ?? 'gemini';
    if (!AiProviders.ids.contains(_provider)) _provider = 'gemini';
    for (final id in AiProviders.ids) {
      _keys[id] = await _readSecret(p, AiProviders.secretName(id));
      // 'ai_model' was the single Gemini override before providers existed.
      _models[id] = p.getString('ai_model_$id') ??
          (id == 'gemini' ? (p.getString('ai_model') ?? '') : '');
      _baseUrls[id] = p.getString('ai_base_url_$id') ?? '';
    }
    _shareUrl = p.getString('share_url') ?? '';
    _serverUrl = p.getString('server_url') ?? '';
    _appToken = await _readSecret(p, 'app_token');
    _backupCode = await _readSecret(p, 'backup_code');
    _lang = p.getString('lang') ?? 'system';
    _theme = p.getString('theme') ?? 'system';
    _onboarded = p.getBool('onboarded') ?? false;
    _weeklyReview = p.getBool('weekly_review') ?? true;
    _lastBackup = p.getString('last_backup') ?? '';
    _alarmSoundUri = p.getString('alarm_sound_uri') ?? '';
    _alarmSoundName = p.getString('alarm_sound_name') ?? '';
    applyLocale();
  }

  void applyLocale() {
    L10n.lang = effectiveLang;
    Intl.defaultLocale = effectiveLang;
  }

  Future<void> save({
    String? apiKey,
    String? shareUrl,
    String? serverUrl,
    String? provider,
    String? aiModel,
    String? aiBaseUrl,
    String? appToken,
    String? backupCode,
    String? lang,
    String? themeMode,
    bool? onboarded,
    bool? weeklyReview,
    String? lastBackup,
    String? alarmSoundUri,
    String? alarmSoundName,
  }) async {
    final p = await SharedPreferences.getInstance();
    // The provider is applied first so key/model/base URL below land in
    // the provider the person just selected.
    if (provider != null && AiProviders.ids.contains(provider)) {
      _provider = provider;
      await p.setString('ai_provider', _provider);
    }
    if (apiKey != null) {
      _keys[_provider] = apiKey.trim();
      await _writeSecret(AiProviders.secretName(_provider), _keys[_provider]!);
    }
    if (shareUrl != null) {
      _shareUrl = shareUrl.trim();
      await p.setString('share_url', _shareUrl);
    }
    if (serverUrl != null) {
      var u = serverUrl.trim();
      while (u.endsWith('/')) {
        u = u.substring(0, u.length - 1);
      }
      _serverUrl = u;
      await p.setString('server_url', _serverUrl);
    }
    if (aiModel != null) {
      _models[_provider] = aiModel.trim();
      await p.setString('ai_model_$_provider', _models[_provider]!);
    }
    if (aiBaseUrl != null) {
      var u = aiBaseUrl.trim();
      while (u.endsWith('/')) {
        u = u.substring(0, u.length - 1);
      }
      _baseUrls[_provider] = u;
      await p.setString('ai_base_url_$_provider', u);
    }
    if (appToken != null) {
      _appToken = appToken.trim();
      await _writeSecret('app_token', _appToken);
    }
    if (backupCode != null) {
      _backupCode = backupCode.trim();
      await _writeSecret('backup_code', _backupCode);
    }
    if (lang != null) {
      _lang = lang;
      await p.setString('lang', _lang);
      applyLocale();
    }
    if (themeMode != null) {
      _theme = themeMode;
      await p.setString('theme', _theme);
    }
    if (onboarded != null) {
      _onboarded = onboarded;
      await p.setBool('onboarded', _onboarded);
    }
    if (weeklyReview != null) {
      _weeklyReview = weeklyReview;
      await p.setBool('weekly_review', _weeklyReview);
    }
    if (lastBackup != null) {
      _lastBackup = lastBackup;
      await p.setString('last_backup', _lastBackup);
    }
    if (alarmSoundUri != null) {
      _alarmSoundUri = alarmSoundUri;
      await p.setString('alarm_sound_uri', _alarmSoundUri);
    }
    if (alarmSoundName != null) {
      _alarmSoundName = alarmSoundName;
      await p.setString('alarm_sound_name', _alarmSoundName);
    }
    notifyListeners();
  }
}
