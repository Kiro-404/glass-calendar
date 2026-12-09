/// The AI services the app can talk to. Gemini is the default; the others
/// speak the OpenAI "chat completions" protocol, which many services share
/// (xAI Grok, OpenRouter, OpenAI, Groq, and local servers such as Ollama or
/// LM Studio). The base URL and model are always editable in Settings, so no
/// provider is hard-wired and none is required.
class AiProviderInfo {
  final String id;
  final String label;
  final String baseUrl; // '' for Gemini (it has its own protocol)
  final String defaultModel;
  final bool needsKey;
  final bool editableBaseUrl;
  final String keyHint;
  const AiProviderInfo({
    required this.id,
    required this.label,
    required this.baseUrl,
    required this.defaultModel,
    this.needsKey = true,
    this.editableBaseUrl = false,
    this.keyHint = '',
  });

  bool get isGemini => id == 'gemini';
}

class AiProviders {
  static const gemini = AiProviderInfo(
    id: 'gemini',
    label: 'Gemini',
    baseUrl: '',
    defaultModel: 'gemini-3.8-flash',
    keyHint: 'Google AI Studio key',
  );
  static const xai = AiProviderInfo(
    id: 'xai',
    label: 'Grok (xAI)',
    baseUrl: 'https://api.x.ai/v1',
    defaultModel: 'grok-4.7',
    editableBaseUrl: true,
    keyHint: 'xAI API key',
  );
  static const openrouter = AiProviderInfo(
    id: 'openrouter',
    label: 'OpenRouter',
    baseUrl: 'https://openrouter.ai/api/v1',
    defaultModel: 'openrouter/auto',
    editableBaseUrl: true,
    keyHint: 'OpenRouter key',
  );
  static const custom = AiProviderInfo(
    id: 'custom',
    label: 'Custom (OpenAI-compatible)',
    baseUrl: '',
    defaultModel: '',
    needsKey: false, // local servers (Ollama, LM Studio) need no key
    editableBaseUrl: true,
    keyHint: 'API key (optional for local servers)',
  );

  static const all = [gemini, xai, openrouter, custom];
  static List<String> get ids => [for (final p in all) p.id];

  static AiProviderInfo byId(String id) =>
      all.firstWhere((p) => p.id == id, orElse: () => gemini);

  /// Name of the secure-storage entry that holds this provider's key.
  /// Gemini keeps its original name so existing installs keep working.
  static String secretName(String id) =>
      id == 'gemini' ? 'gemini_key' : 'ai_key_$id';

  /// https is always fine. Plain http is only allowed for a server on this
  /// device or the local network (Ollama, LM Studio), never the open internet.
  static bool isAllowedBaseUrl(String url) {
    final u = Uri.tryParse(url.trim());
    if (u == null || !u.hasAuthority || u.host.isEmpty) return false;
    if (u.scheme == 'https') return true;
    if (u.scheme != 'http') return false;
    final h = u.host.toLowerCase();
    if (h == 'localhost' || h == '10.0.2.2' || h.endsWith('.local')) return true;
    final m = RegExp(r'^(\d+)\.(\d+)\.(\d+)\.(\d+)$').firstMatch(h);
    if (m == null) return false;
    final a = int.parse(m[1]!), b = int.parse(m[2]!);
    return a == 127 || a == 10 || (a == 192 && b == 168) || (a == 172 && b >= 16 && b <= 31);
  }
}
