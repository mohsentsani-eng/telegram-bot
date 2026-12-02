import 'package:flutter/material.dart';

import '../screens/apex_dashboard.dart';

class LearningLandmark extends StatelessWidget {
  const LearningLandmark({
    super.key,
    required this.title,
    required this.subtitle,
    this.celebrating = false,
    this.minHeight = 96,
    this.art = 'assets/illustrations/study-garden.webp',
  });

  final String title, subtitle;
  final bool celebrating;
  final double minHeight;
  final String art;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(26),
        child: Stack(
          children: [
            Positioned.fill(
              child: Image.asset(
                art,
                fit: BoxFit.cover,
                cacheWidth: 720,
                excludeFromSemantics: true,
              ),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: AlignmentDirectional.centerStart,
                    end: AlignmentDirectional.centerEnd,
                    colors: const [Color(0xF2221C3F), Color(0x8A221C3F)],
                  ),
                ),
              ),
            ),
            ConstrainedBox(
              constraints: BoxConstraints(minHeight: minHeight),
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(title,
                              style: Theme.of(context)
                                  .textTheme
                                  .headlineSmall
                                  ?.copyWith(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                  )),
                          const SizedBox(height: 4),
                          Text(subtitle,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyMedium
                                  ?.copyWith(
                                    color: const Color(0xFFF4E7FD),
                                  )),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    AvaCompanion(celebrating: celebrating, size: 60),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
}
