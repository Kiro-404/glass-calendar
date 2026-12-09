import 'package:flutter/material.dart' hide Text;
import '../widgets/text.dart';
import 'package:speech_to_text/speech_to_text.dart';
import '../services/chat_bridge.dart';
import '../services/chat_tools.dart';
import 'package:intl/intl.dart';
import '../services/l10n.dart';
import '../services/gemini_service.dart';
import '../services/settings_store.dart';
import '../theme/app_theme.dart';
import '../widgets/glass_card.dart';
import 'settings_screen.dart';

class _Msg {
  final String text;
  final bool fromUser;
  final bool isError;
  const _Msg(this.text, this.fromUser, {this.isError = false});
}

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _chat = GeminiChat();
  final _msgs = <_Msg>[];
  final _input = TextEditingController();
  final _scroll = ScrollController();
  bool _busy = false;
  final _stt = SpeechToText();
  bool _listening = false;
  bool _sttReady = false;

  static const _suggestions = [
    'Add an exam tomorrow at 9',
    "What's on my schedule this week?",
    'Assignment due Friday 11pm',
    'Remember: the doctor said chapter 4 is in the final',
  ];

  @override
  void initState() {
    super.initState();
    ChatBridge.instance.addListener(_onBridge);
  }

  void _onBridge() {
    final t = ChatBridge.instance.take();
    if (t != null && mounted) _send(t);
  }

  @override
  void dispose() {
    ChatBridge.instance.removeListener(_onBridge);
    _stt.cancel();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _toggleMic() async {
    if (_listening) {
      await _stt.stop();
      if (mounted) setState(() => _listening = false);
      return;
    }
    if (!_sttReady) {
      try {
        _sttReady = await _stt.initialize(
          onStatus: (st) {
            if ((st == 'done' || st == 'notListening') && mounted) {
              setState(() => _listening = false);
            }
          },
          onError: (_) {
            if (mounted) setState(() => _listening = false);
          },
        );
      } catch (_) {
        _sttReady = false;
      }
    }
    if (!_sttReady) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Voice input is not available on this device.')),
        );
      }
      return;
    }
    String? localeId;
    try {
      final locales = await _stt.locales();
      final want = L10n.isAr ? 'ar' : 'en';
      final match = locales
          .where((l) => l.localeId.toLowerCase().startsWith(want))
          .toList();
      if (match.isNotEmpty) {
        final eg = match.where((l) => l.localeId.toLowerCase().contains('eg')).toList();
        localeId = (eg.isNotEmpty ? eg.first : match.first).localeId;
      }
    } catch (_) {}
    if (!mounted) return;
    setState(() => _listening = true);
    await _stt.listen(
      localeId: localeId,
      listenFor: const Duration(seconds: 30),
      pauseFor: const Duration(seconds: 3),
      onResult: (r) {
        _input.text = r.recognizedWords;
        _input.selection = TextSelection.collapsed(offset: _input.text.length);
        if (r.finalResult) {
          if (mounted) setState(() => _listening = false);
          _send();
        }
      },
    );
  }

  void _toEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _send([String? preset]) async {
    final text = (preset ?? _input.text).trim();
    if (text.isEmpty || _busy) return;
    _input.clear();
    setState(() {
      _msgs.add(_Msg(text, true));
      _busy = true;
    });
    _toEnd();
    try {
      final reply = await _chat.send(text);
      if (!mounted) return;
      setState(() => _msgs.add(_Msg(reply.isEmpty ? 'Done.' : reply, false)));
    } on GeminiException catch (e) {
      if (!mounted) return;
      setState(() => _msgs.add(_Msg(e.message, false, isError: true)));
    } catch (_) {
      if (!mounted) return;
      setState(() => _msgs.add(const _Msg(
          'Something went wrong. Check your connection and try again.', false,
          isError: true)));
    } finally {
      if (mounted) setState(() => _busy = false);
      _toEnd();
    }
  }

  @override
  Widget build(BuildContext context) {
    final keyboardOpen = MediaQuery.of(context).viewInsets.bottom > 0;
    return Column(
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: Text('Assistant',
                    style: TextStyle(fontSize: 32, fontWeight: FontWeight.w800)),
              ),
            ],
          ),
        ),
        ListenableBuilder(
          listenable: SettingsStore.instance,
          builder: (context, _) {
            if (SettingsStore.instance.hasAi) {
              return const SizedBox.shrink();
            }
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: GlassCard(
                radius: 20,
                padding: const EdgeInsets.all(14),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const SettingsScreen()),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.key_rounded, color: AppColors.gold),
                    SizedBox(width: 12),
                    Expanded(
                      child: Text('Add your Gemini API key to turn the assistant on.',
                          style: TextStyle(fontWeight: FontWeight.w600)),
                    ),
                    Icon(Icons.chevron_right_rounded, color: AppColors.faint),
                  ],
                ),
              ),
            );
          },
        ),
        Expanded(
          child: _msgs.isEmpty
              ? ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                  children: [
                    const Text(
                      'Tell me what is coming up and I will put it on your calendar.',
                      style: TextStyle(fontSize: 16, color: AppColors.muted, height: 1.4),
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final s in _suggestions)
                          ActionChip(
                            label: Text(s),
                            onPressed: () => _send(tr(s)),
                            backgroundColor: Theme.of(context).colorScheme.surface.withOpacity(0.82),
                            side: BorderSide.none,
                          ),
                      ],
                    ),
                  ],
                )
              : ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  itemCount: _msgs.length + (_busy ? 1 : 0),
                  itemBuilder: (_, i) {
                    if (i == _msgs.length) return const _Typing();
                    return _Bubble(msg: _msgs[i]);
                  },
                ),
        ),
        ValueListenableBuilder<PendingDelete?>(
          valueListenable: ChatTools.pendingDelete,
          builder: (context, p, _) {
            if (p == null) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: GlassCard(
                radius: 20,
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tr('Delete this item?'),
                        style: const TextStyle(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Text('${p.title} - ${DateFormat('yyyy-MM-dd HH:mm').format(p.start)}'),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        TextButton(
                          onPressed: ChatTools.cancelDelete,
                          child: Text(tr('Cancel')),
                        ),
                        const Spacer(),
                        FilledButton(
                          style: FilledButton.styleFrom(
                              backgroundColor: AppColors.high),
                          onPressed: () async {
                            final t = await ChatTools.confirmDelete();
                            if (t != null && mounted) {
                              setState(() => _msgs
                                  .add(_Msg('${tr('Deleted')} "$t"', false)));
                            }
                          },
                          child: Text(tr('Delete')),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(12, 4, 12, keyboardOpen ? 8 : 96),
          child: GlassCard(
            radius: 28,
            padding: const EdgeInsets.fromLTRB(16, 4, 6, 4),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _input,
                    minLines: 1,
                    maxLines: 4,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _send(),
                    decoration: InputDecoration(
                      hintText: tr('Message the assistant'),
                      filled: false,
                      border: InputBorder.none,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: tr('Voice input'),
                  onPressed: _busy ? null : _toggleMic,
                  icon: Icon(
                    _listening ? Icons.mic_rounded : Icons.mic_none_rounded,
                    color: _listening ? AppColors.high : AppColors.muted,
                  ),
                ),
                IconButton.filled(
                  onPressed: _busy ? null : _send,
                  style: IconButton.styleFrom(backgroundColor: AppColors.accent),
                  icon: const Icon(Icons.arrow_upward_rounded, color: Colors.white),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Bubble extends StatelessWidget {
  final _Msg msg;
  const _Bubble({required this.msg});

  @override
  Widget build(BuildContext context) {
    final user = msg.fromUser;
    return Align(
      alignment: user ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
      child: Container(
        constraints:
            BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: user
              ? AppColors.accent
              : (msg.isError ? Theme.of(context).colorScheme.errorContainer : Theme.of(context).colorScheme.surface.withOpacity(0.90)),
          borderRadius: BorderRadiusDirectional.only(
            topStart: const Radius.circular(20),
            topEnd: const Radius.circular(20),
            bottomStart: Radius.circular(user ? 20 : 6),
            bottomEnd: Radius.circular(user ? 6 : 20),
          ),
          boxShadow: const [
            BoxShadow(color: AppColors.shadow, blurRadius: 14, offset: Offset(0, 4)),
          ],
        ),
        child: Text(
          msg.text,
          style: TextStyle(
            fontSize: 15.5,
            height: 1.35,
            color: user
                ? Colors.white
                : (msg.isError ? Theme.of(context).colorScheme.onErrorContainer : Theme.of(context).colorScheme.onSurface),
          ),
        ),
      ),
    );
  }
}

class _Typing extends StatelessWidget {
  const _Typing();

  @override
  Widget build(BuildContext context) {
    return const Align(
      alignment: AlignmentDirectional.centerStart,
      child: Padding(
        padding: EdgeInsets.only(bottom: 10, left: 6),
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2.5, color: AppColors.accent),
        ),
      ),
    );
  }
}
