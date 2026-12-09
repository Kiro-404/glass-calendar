import 'package:flutter/material.dart' hide Text;
import 'glass_background.dart';
import 'text.dart';

/// A full screen with the app background and a title bar. Used to open the
/// tools that live under "More" (notes, timer, alarms...) as their own page.
class SubPage extends StatelessWidget {
  final String title;
  final Widget child;
  final List<Widget> actions;
  const SubPage({super.key, required this.title, required this.child, this.actions = const []});

  @override
  Widget build(BuildContext context) {
    return GlassBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
          actions: actions,
        ),
        body: SafeArea(top: false, child: child),
      ),
    );
  }
}
