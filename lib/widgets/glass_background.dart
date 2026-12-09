import 'package:flutter/material.dart';

/// Soft white backdrop with pale colour washes so the frosted glass has
/// something gentle to blur.
class GlassBackground extends StatelessWidget {
  final Widget child;
  const GlassBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: dark
                  ? const [Color(0xFF10131B), Color(0xFF151B28), Color(0xFF171725)]
                  : const [Color(0xFFFBFCFF), Color(0xFFF1F4FB), Color(0xFFF8F4FF)],
            ),
          ),
        ),
        if (!dark) ...const [
          _Blob(top: -90, left: -70, size: 300, color: Color(0xFFD3DBFF)),
          _Blob(top: 260, right: -120, size: 330, color: Color(0xFFD2F4E8)),
          _Blob(bottom: -100, left: -40, size: 320, color: Color(0xFFFFDFEB)),
        ],
        child,
      ],
    );
  }
}

class _Blob extends StatelessWidget {
  final double? top, left, right, bottom;
  final double size;
  final Color color;
  const _Blob({
    this.top,
    this.left,
    this.right,
    this.bottom,
    required this.size,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: top,
      left: left,
      right: right,
      bottom: bottom,
      child: IgnorePointer(
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [color.withOpacity(0.95), color.withOpacity(0.0)],
            ),
          ),
        ),
      ),
    );
  }
}
