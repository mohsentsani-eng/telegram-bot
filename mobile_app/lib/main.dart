import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'screens/login_screen.dart';
import 'screens/apex_demo_screen.dart';
import 'screens/student_home_screen.dart';
import 'services/mobile_auth_service.dart';
import 'theme/app_theme.dart';
import 'theme/appearance.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const TaranomApp());
}

class TaranomApp extends StatefulWidget {
  const TaranomApp({super.key});

  @override
  State<TaranomApp> createState() => _TaranomAppState();
}

class _TaranomAppState extends State<TaranomApp> {
  final _package = PackageInfo.fromPlatform();
  ThemeMode _mode = ThemeMode.system;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((prefs) {
      ApexAppearance.restore(prefs);
      final saved = prefs.get('apex360_dark_mode');
      if (mounted && saved is bool && _mode == ThemeMode.system) {
        setState(() => _mode = saved ? ThemeMode.dark : ThemeMode.light);
      }
    });
  }

  void _setDark(bool dark) {
    setState(() => _mode = dark ? ThemeMode.dark : ThemeMode.light);
    SharedPreferences.getInstance().then(
      (prefs) => prefs.setBool('apex360_dark_mode', dark),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Appearance>(
      valueListenable: ApexAppearance.current,
      builder: (context, appearance, _) => MaterialApp(
        title: 'Apex360',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.build(Brightness.light, style: appearance.style),
        darkTheme: AppTheme.build(Brightness.dark, style: appearance.style),
        themeMode: _mode == ThemeMode.system ? ThemeMode.light : _mode,
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('fa')],
        locale: const Locale('fa'),
        builder: (context, navigator) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: MediaQuery.disableAnimationsOf(context) ||
                appearance.style != ApexStyle.energetic,
          ),
          child: FutureBuilder<PackageInfo>(
            future: _package,
            builder: (context, snapshot) {
              final info = snapshot.data;
              final showVersion = info != null &&
                  info.version.isNotEmpty &&
                  info.buildNumber.isNotEmpty;
              final theme = Theme.of(context);
              return Column(
                children: [
                  Expanded(
                    child: MediaQuery.removePadding(
                      context: context,
                      removeBottom: showVersion,
                      child: navigator!,
                    ),
                  ),
                  if (showVersion)
                    Material(
                      color: theme.colorScheme.surface,
                      child: SafeArea(
                        top: false,
                        child: Center(
                          child: Text(
                            'Apex360 · ${info.version}+${info.buildNumber}',
                            textDirection: TextDirection.ltr,
                            style: theme.textTheme.labelSmall,
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
        home: const bool.fromEnvironment('APEX_DEMO_MODE', defaultValue: false)
            ? ApexDemoScreen(onThemeChanged: _setDark)
            : _AuthenticationGate(onThemeChanged: _setDark),
      ),
    );
  }
}

class _AuthenticationGate extends StatefulWidget {
  const _AuthenticationGate({required this.onThemeChanged});
  final ValueChanged<bool> onThemeChanged;

  @override
  State<_AuthenticationGate> createState() => _AuthenticationGateState();
}

class _AuthenticationGateState extends State<_AuthenticationGate> {
  final _auth = MobileAuthService();
  bool? _authenticated;

  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    try {
      final valid = await _auth.restoreSession();
      if (mounted) setState(() => _authenticated = valid);
    } on Exception {
      // A device storage error must not block the separate offline dashboard.
      if (mounted) setState(() => _authenticated = false);
    }
  }

  void _onAuthenticated() => setState(() => _authenticated = true);

  void _onLoggedOut() => setState(() => _authenticated = false);

  @override
  Widget build(BuildContext context) {
    if (_authenticated == null) {
      return const Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(body: Center(child: CircularProgressIndicator())),
      );
    }
    if (!_authenticated!) {
      return LoginScreen(
        onAuthenticated: _onAuthenticated,
        onThemeChanged: widget.onThemeChanged,
      );
    }
    return StudentHomeScreen(
      onLoggedOut: _onLoggedOut,
      onThemeChanged: widget.onThemeChanged,
    );
  }
}
