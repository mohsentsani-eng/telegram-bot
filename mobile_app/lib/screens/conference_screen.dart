import 'package:flutter/material.dart';

import 'apex_demo_screen.dart';

class ConferenceScreen extends StatelessWidget {
  const ConferenceScreen({super.key});
  static const demoCode = 'DEMO-42';
  static const demoPassword = 'ApexDemo-42!';

  @override
  Widget build(BuildContext context) => const ApexDemoScreen(
    accountScope: 'conference_student_v1',
    simulation: true,
  );
}
