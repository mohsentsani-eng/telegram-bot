import 'package:flutter/material.dart';

import 'apex_motion.dart';
import 'field_art.dart';

class StudentNavigation extends StatelessWidget {
  const StudentNavigation({
    super.key,
    required this.destinations,
    required this.selected,
    required this.onSelect,
  });

  final List<(FieldIcon, String)> destinations;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: colors.outlineVariant)),
        boxShadow: [
          BoxShadow(
            color: colors.shadow.withValues(alpha: .08),
            offset: const Offset(0, -4),
            blurRadius: 18,
          ),
        ],
      ),
      child: Material(
        color: colors.surfaceContainerLowest,
        child: SafeArea(
          top: false,
          maintainBottomViewPadding:true,
          minimum:EdgeInsets.fromLTRB(8,0,8,MediaQuery.viewPaddingOf(context).bottom+6),
          child: Row(
            children: [
              for (final (index, (icon, label)) in destinations.indexed)
                Expanded(
                  child: Semantics(
                    selected: selected == index,
                    button: true,
                    child: InkWell(
                      onTap: () => onSelect(index),
                      borderRadius: BorderRadius.circular(14),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            vertical: 7, horizontal: 2),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AnimatedContainer(
                              duration: motionDuration(context, 200),
                              width: 48,
                              height: 31,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: selected == index
                                    ? colors.secondaryContainer
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: FieldMark(icon,
                                  size: 23, quiet: selected != index),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              label,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: selected == index
                                    ? colors.primary
                                    : colors.onSurfaceVariant,
                                fontWeight: selected == index
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                fontSize: 12,
                                height: 1.45,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
