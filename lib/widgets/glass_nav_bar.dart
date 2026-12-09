import 'dart:ui';
import 'package:flutter/material.dart' hide Text;
import 'text.dart';
import '../theme/app_theme.dart';

class GlassNavItem {
  final IconData icon;
  final String label;
  const GlassNavItem(this.icon, this.label);
}

class GlassNavBar extends StatelessWidget {
  final int index;
  final List<GlassNavItem> items;
  final ValueChanged<int> onChanged;

  const GlassNavBar({
    super.key,
    required this.index,
    required this.items,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      minimum: const EdgeInsets.fromLTRB(14, 0, 14, 10),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(30),
          boxShadow: const [
            BoxShadow(color: AppColors.shadow, blurRadius: 28, offset: Offset(0, 10)),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(30),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
            child: Container(
              height: 68,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface.withOpacity(0.88),
                borderRadius: BorderRadius.circular(30),
                border: Border.all(color: Theme.of(context).colorScheme.outlineVariant.withOpacity(0.55)),
              ),
              child: Row(
                children: List.generate(items.length, (i) {
                  final selected = i == index;
                  return Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onChanged(i),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 7),
                        decoration: BoxDecoration(
                          color: selected ? Theme.of(context).colorScheme.primaryContainer : Colors.transparent,
                          borderRadius: BorderRadius.circular(22),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(items[i].icon,
                                size: 22,
                                color: selected ? AppColors.accent : AppColors.faint),
                            const SizedBox(height: 2),
                            Text(
                              items[i].label,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                                color: selected ? Theme.of(context).colorScheme.primary : Theme.of(context).colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
