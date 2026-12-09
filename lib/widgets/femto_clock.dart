import 'dart:ui' show FontFeature;
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';

/// Big `MM:SS` with the 15 femtosecond digits underneath (`.000000000000000`).
/// Always laid out left-to-right so the digits never get mirrored in Arabic.
class FemtoClock extends StatelessWidget {
  final ClockParts parts;
  final double mainSize;
  final double fractionSize;

  const FemtoClock(
    this.parts, {
    super.key,
    this.mainSize = 34,
    this.fractionSize = 14,
  });

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              parts.main,
              style: TextStyle(
                fontSize: mainSize,
                fontWeight: FontWeight.w300,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            Text(
              '.${parts.fraction}',
              style: TextStyle(
                fontSize: fractionSize,
                fontWeight: FontWeight.w400,
                color: AppColors.muted,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
