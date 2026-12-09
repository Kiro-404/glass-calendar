import 'dart:ui';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class GlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final double radius;
  final double blur;
  final VoidCallback? onTap;

  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.margin = EdgeInsets.zero,
    this.radius = 24,
    this.blur = 18,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(radius);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final top = dark ? const Color(0xE6252D3E) : AppColors.glassTop;
    final bottom = dark ? const Color(0xCC1A2030) : AppColors.glassBottom;
    final border = dark ? const Color(0x553F4B63) : AppColors.glassBorder;
    final shadow = dark ? const Color(0x40000000) : AppColors.shadow;
    return RepaintBoundary(
      child: Padding(
      padding: margin,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: r,
          boxShadow: [
            BoxShadow(color: shadow, blurRadius: 24, offset: const Offset(0, 8)),
          ],
        ),
        child: ClipRRect(
          borderRadius: r,
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: onTap,
                child: Container(
                  padding: padding,
                  decoration: BoxDecoration(
                    borderRadius: r,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [top, bottom],
                    ),
                    border: Border.all(color: border, width: 1),
                  ),
                  child: child,
                ),
              ),
            ),
          ),
        ),
      ),
      ),
    );
  }
}
