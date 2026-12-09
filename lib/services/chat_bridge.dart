import 'package:flutter/foundation.dart';

/// Lets any screen hand a message to the assistant tab.
class ChatBridge extends ChangeNotifier {
  ChatBridge._();
  static final ChatBridge instance = ChatBridge._();

  String? _pending;
  int _askCount = 0;

  int get askCount => _askCount;

  void ask(String text) {
    _pending = text;
    _askCount++;
    notifyListeners();
  }

  String? take() {
    final p = _pending;
    _pending = null;
    return p;
  }
}
