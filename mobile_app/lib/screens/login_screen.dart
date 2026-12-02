import 'advisor_screen.dart';
import 'conference_screen.dart';
import '../theme/learning_landmark.dart';
import 'package:flutter/material.dart';

import '../services/mobile_auth_service.dart';
import '../theme/apex_components.dart';
import 'apex_demo_screen.dart';
import '../theme/world_scene.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    required this.onAuthenticated,
    this.onThemeChanged,
  });
  final ValueChanged<bool>? onThemeChanged;

  final VoidCallback onAuthenticated;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _auth = MobileAuthService();
  final _code = TextEditingController();
  static const _local = MobileAuthService.isLocalTest;

  bool _busy = false;
  String? _status;
  String? _error;

  Future<void> _login() async {
    if (_busy) return;
    if (_local && _code.text.trim().isEmpty) {
      setState(() => _error = 'کد ورود آزمایشی را وارد کن.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _status = 'در حال آماده‌سازی ورود…';
    });
    try {
      if (_local) {
        await _auth.loginLocally(_code.text.trim());
      } else {
        await _auth.loginWithTelegram(
          onStatus: (message) {
            if (mounted) setState(() => _status = message);
          },
        );
      }
      if (mounted) widget.onAuthenticated();
    } catch (error) {
      if (mounted)
        setState(() {
          _error = switch (error) {
            StateError(:final message) => message,
            _ when error.toString().startsWith('Exception: ') =>
              error.toString().substring('Exception: '.length),
            _ => 'برقراری ارتباط ممکن نشد. اتصال را بررسی کن.',
          };
        });
    } finally {
      if (mounted)
        setState(() {
          _busy = false;
          _status = null;
        });
    }
  }

  Future<void> _checkConnection() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _status = 'در حال بررسی سامانه…';
    });
    try {
      await _auth.checkCentralWorkflow();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('سامانه پاسخ داد. می‌توانی وارد شوی.')),
      );
    } catch (error) {
      if (mounted) setState(() => _error = error is StateError
          ? error.message : 'سامانه پاسخ نداد. اتصال را بررسی کن.');
    } finally {
      if (mounted) setState(() {
        _status = null;
        _busy = false;
      });
    }
  }

  Future<void> _register() async {
    try {
      await _auth.openRegistration();
    } on StateError catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'اتصال به سامانه یا باز کردن ربات ممکن نشد.');
    }
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final connected = _auth.isConfigured && !_local;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.all(20),
                children: [
                  const LearningLandmark(
                    title: 'Apex360',
                    minHeight: 224,
                    world: World.observatory,
                    subtitle: 'ترنم همدلی · امروز از کجا شروع کنیم؟',
                  ),
                  const SizedBox(height: 10),
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.phone_android_rounded),
                      title: const Text('باز کردن داشبورد آفلاین'),
                      subtitle: const Text('بدون اینترنت برنامه بچین و مطالعهٔ امروزت را ثبت کن.'),
                      trailing: const Icon(Icons.chevron_left),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => ApexDemoScreen(
                            onThemeChanged: widget.onThemeChanged,
                          ),
                        ),
                      ),
                    ),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (route) => Directionality(
                        textDirection: TextDirection.rtl,
                        child: AdvisorScreen(
                          onSignIn: () => Navigator.of(route).pop(),
                          onPlan: () => Navigator.of(route).push(MaterialPageRoute<void>(
                            builder: (_) => ApexDemoScreen(onThemeChanged: widget.onThemeChanged),
                          )),
                        ),
                      ),
                    )),
                    icon: const Icon(Icons.mic_none),
                    label: const Text('مشاور من · ضبط آفلاین'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(builder: (_) => const ConferenceScreen()),
                    ),
                    icon: const Icon(Icons.visibility_outlined),
                    label: const Text('نمایش همایش · دادهٔ ساختگی'),
                  ),
                  ApexSection(
                    _local ? 'ورود آزمایشی همایش' : 'ورود به فضای دانش‌آموز',
                    detail: _local ? 'کد حساب ساختگی را وارد کن.' : 'با حساب تلگرام آزمایشی وارد شو تا برنامهٔ مشاورت را ببینی.',
                  ),
                  if (!connected)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        _local
                            ? 'برای حساب ساختگی و سرور محلی همایش'
                            : 'نشانی امن سامانه در این ساخت تنظیم نشده است.',
                      ),
                    ),
                  if (_local)
                    TextField(
                      controller: _code,
                      obscureText: true,
                      autocorrect: false,
                      enabled: !_busy,
                      textInputAction: TextInputAction.go,
                      onSubmitted: (_) => _login(),
                      decoration: const InputDecoration(
                        labelText: 'کد ورود آزمایشی',
                      ),
                    ),
                  if (_status != null) ...[
                    const LinearProgressIndicator(),
                    Semantics(liveRegion: true, child: Text(_status!)),
                  ],
                  if (_error != null)
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        _error!,
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    ),
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    onPressed: _busy || (!_local && !connected) ? null : _login,
                    icon: const Icon(Icons.lock_outline),
                    label: Text(
                      _busy
                          ? 'در حال ورود…'
                          : (_local ? 'ورود آزمایشی' : 'ورود با تلگرام'),
                    ),
                  ),
                  if (connected)
                    TextButton.icon(
                      onPressed: _busy ? null : _checkConnection,
                      icon: const Icon(Icons.wifi_tethering),
                      label: const Text('بررسی اتصال سامانه'),
                    ),
                  if (connected)
                    TextButton(
                      onPressed: _busy ? null : _register,
                      child: const Text('ثبت‌نام در ربات ترنم همدلی'),
                    ),
                  const SizedBox(height: 8),

                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
