import 'package:flutter/material.dart';

import '../screens/apex_dashboard.dart';
import 'world_scene.dart';

class LearningLandmark extends StatelessWidget {
  const LearningLandmark({
    super.key,
    required this.title,
    required this.subtitle,
    this.celebrating = false,
    this.minHeight = 192,
    this.world = World.observatory,
    this.mood,
    this.sceneEvent,
    this.interactiveLight = true,
  });

  final String title, subtitle;
  final bool celebrating;
  final double minHeight;
  final World world;
  final int? mood;
  final Object? sceneEvent;
  final bool interactiveLight;

  @override
  Widget build(BuildContext context) => WorldScene(
        world: world,
        title: title,
        detail: subtitle,
        height: minHeight,
        interactiveLight: interactiveLight,
        event: (celebrating, mood, sceneEvent),
        companion: AvaCompanion(celebrating: celebrating, mood: mood, size: 78),
      );
}
