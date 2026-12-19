import 'dart:convert';
import 'package:cryptography/cryptography.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taranom_hamdeli/screens/login_screen.dart';
import 'package:taranom_hamdeli/services/center_pairing.dart';
import 'package:taranom_hamdeli/services/mobile_auth_service.dart';

void main() {
  const valid = {
    'version': 1,
    'origin': 'https://center.example.org',
    'center': 'f325f703-6f7a-4a2d-bfa8-83cfe3d45e7f',
  };
  test('center file requires separate confirmation of exactly the supplied bytes', () async {
    final raw = utf8.encode(jsonEncode(valid));
    final hash = await Sha256().hash(raw);
    final code = hash.bytes.take(8).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    final config = await CenterPairing.verify(raw, code.toUpperCase());
    expect(config.origin, valid['origin']);
    expect(config.id, valid['center']);
    await expectLater(CenterPairing.verify([...raw, 32], code), throwsStateError);
    await expectLater(CenterPairing.verify(raw, ''), throwsStateError);
    await expectLater(CenterPairing.verify(List.filled(8193, 0), code), throwsFormatException);
  });

  test('ambiguous and staging addresses cannot receive credentials', () {
    for (final host in [
      'http://center.example.org', 'https://center.example.org/login',
      'https://admin@center.example.org', 'https://center.example.org?x=y',
      'https://invalid', 'https://apex360-staging-staging.up.railway.app',
      'https://center.example.org#other', 'https://127.0.0.1:8000/'
    ]) {
      expect(() => CenterPairing.restore(jsonEncode({...valid, 'origin':host})),
          throwsFormatException, reason: host);
    }
    expect(() => CenterPairing.restore(jsonEncode({...valid, 'certificate':'private'})),
        throwsFormatException);
  });

  if (MobileAuthService.pilot) {
    testWidgets('pilot first start only allows setup and offline access', (tester) async {
      tester.view.physicalSize = const Size(320,640);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(MaterialApp(home: LoginScreen(onAuthenticated: () {})));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      expect(find.text('اتصال به مرکز'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('باز کردن داشبورد آفلاین'), 120,
          scrollable: find.byType(Scrollable).first);
      expect(find.text('باز کردن داشبورد آفلاین').hitTestable(), findsOneWidget);
      expect(find.text('ورود با تلگرام'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
