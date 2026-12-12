import '../theme/world_scene.dart';
import 'apex_dashboard.dart';
import 'preferences_screen.dart';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'advisor_screen.dart';
import 'conference_screen.dart';
import '../theme/journey_art.dart';
import 'package:flutter/material.dart';

import '../services/mobile_auth_service.dart';
import '../theme/apex_components.dart';
import 'apex_demo_screen.dart';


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
  MobileAuthService get _auth => MobileAuthService();
  String? _connection;
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _newPassword = TextEditingController();
  bool _changingPassword = false;
  static const _local = MobileAuthService.isLocalTest;

  bool _busy = false;
  String? _status;
  String? _error;

  Future<void> _pairConference() async {
    if (_busy) return;
    setState(() { _busy = true; _connection = null; });
    try {
      final selected = await FilePicker.platform.pickFiles(type: FileType.any);
      if (selected == null) return;
      final file = selected.files.single;
      if (file.path == null || file.size > 8192) throw const FormatException();
      await MobileAuthService.connectConference(await File(file.path!).readAsBytes());
      _clearForm();
      if (mounted) setState(() => _connection = 'اتصال امن به سامانه تأیید شد.');
    } catch (error) {
      if (mounted) setState(() => _connection = error is StateError ? error.message :
        'ارتباط امن برقرار نشد. نشانی، کابل و گواهی جلسه را بررسی کن.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _clearForm() {
    _code.clear(); _password.clear(); _newPassword.clear();
    _changingPassword = false; _error = null;
  }

  Future<void> _login({bool telegram = false}) async {
    if (_busy) return;
    if (!telegram && _code.text.trim().toUpperCase() == ConferenceScreen.demoCode) {
      if (_password.text != ConferenceScreen.demoPassword) {
        setState(() => _error = 'رمز حساب نمونه درست نیست.');
        return;
      }
      _password.clear();
      setState(() { _error = null; _changingPassword = false; });
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ConferenceScreen()));
      return;
    }
    if (!telegram &&
        (_code.text.trim().isEmpty || (!_local && _password.text.isEmpty))) {
      setState(() => _error = _local
          ? 'کد ورود آزمایشی را وارد کن.'
          : 'کد دانش‌آموزی و رمز عبور را وارد کن.');
      return;
    }
    if (!telegram && _changingPassword && _newPassword.text.length < 12) {
      setState(() => _error = 'رمز تازه باید حداقل ۱۲ نویسه داشته باشد.');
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
      } else if (telegram) {
        await _auth.loginWithTelegram(
          onStatus: (message) {
            if (mounted) setState(() => _status = message);
          },
        );
      } else {
        final ok = await _auth.loginWithStudentCode(
          _code.text,
          _password.text,
          newPassword: _changingPassword ? _newPassword.text : null,
        );
        if (!ok) {
          if (mounted) {
            setState(() {
              _changingPassword = true;
              _error = 'برای فعال‌سازی، یک رمز تازه انتخاب کن.';
            });
          }
          return;
        }
      }
      if (mounted) {
        _password.clear();
        _newPassword.clear();
        widget.onAuthenticated();
      }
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
      await _auth.checkCentralWorkflow(studentCode: true);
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

  Future<void> _settings() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheet) => Directionality(
        textDirection: TextDirection.rtl,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const AboutApex(),
            const Divider(),
            if (!_local) ExpansionTile(title: const Text('اتصال به سامانه'), children: [
              const Text('برای اتصال با کابل، گواهی جلسهٔ همایش را انتخاب کن.'),
              TextButton(onPressed: () => Navigator.pop(sheet, 'pair'), child: const Text('انتخاب گواهی همایش')),
              if (_auth.conferenceId != null)
                TextButton(onPressed: () => Navigator.pop(sheet, 'leave'), child: const Text('بازگشت به سامانهٔ مرکز')),
              if (_auth.isConfigured)
                TextButton(onPressed: () => Navigator.pop(sheet, 'check'), child: const Text('بررسی اتصال سامانه')),
            ]),
            const ListTile(title: Text('حساب نمونهٔ آفلاین'), subtitle: SelectableText('DEMO-42  ·  ApexDemo-42!', textDirection: TextDirection.ltr)),
            OutlinedButton.icon(onPressed: () => Navigator.pop(sheet, 'demo'),
              icon: const Icon(Icons.visibility_outlined), label: const Text('نمایش همایش · دادهٔ ساختگی')),
          ]),
        ),
      ),
    );
    if (!mounted || choice == null) return;
    switch (choice) {
      case 'pair':
        await _pairConference();
        if (mounted && _connection != null && _auth.conferenceId == null) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_connection!)));
        }
      case 'check':
        await _checkConnection();
      case 'leave':
        setState(() {
          MobileAuthService.leaveConference();
          _clearForm();
          _connection = null;
        });
      case 'demo':
        await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ConferenceScreen()));
    }
  }

  @override
  void dispose() {
    _code.dispose();
    _password.dispose();
    _newPassword.dispose();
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
                  Row(children: [
                    const Expanded(child: TaranomBrand()),
                    IconButton(tooltip: 'تنظیمات', icon: const Icon(Icons.settings_outlined),
                      onPressed: _busy ? null : _settings),
                  ]),
                  const SizedBox(height: 20),
                  const ApexPanel(world: World.focus,
                    title: 'فراتر از مطالعه، به سوی رشد.',
                    art: AvaCompanion(celebrating: true, interactive: false, size: 78)),
                  ApexSection(
                    _local ? 'ورود آزمایشی همایش' : 'ورود به فضای دانش‌آموز',
                    detail: _local ? 'کد حساب ساختگی را وارد کن.' : 'کد و رمز را از مرکز بگیر.',
                  ),
                  if (!connected)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        _local
                            ? 'برای حساب ساختگی و سرور محلی همایش'
                            : 'فعلاً می‌توانی از داشبورد آفلاین استفاده کنی.',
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
                  if (!_local) ...[
                    TextField(
                      controller: _code,
                      enabled: !_busy,
                      textDirection: TextDirection.ltr,
                      autocorrect: false,
                      enableSuggestions: false,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(labelText: 'کد دانش‌آموزی'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _password,
                      enabled: !_busy,
                      obscureText: true,
                      autocorrect: false,
                      enableSuggestions: false,
                      textInputAction: _changingPassword
                          ? TextInputAction.next
                          : TextInputAction.go,
                      onSubmitted: _changingPassword ? null : (_) => _login(),
                      decoration: const InputDecoration(labelText: 'رمز عبور'),
                    ),
                    if (_changingPassword) const SizedBox(height: 12),
                    if (_changingPassword)
                      TextField(
                        controller: _newPassword,
                        enabled: !_busy,
                        obscureText: true,
                        autocorrect: false,
                        enableSuggestions: false,
                        onSubmitted: (_) => _login(),
                        decoration: const InputDecoration(
                          labelText: 'رمز تازه، حداقل ۱۲ نویسه',
                        ),
                      ),
                  ],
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
                    onPressed: _busy ? null : () => _login(),
                    icon: const Icon(Icons.lock_outline),
                    label: Text(
                      _busy
                          ? 'در حال ورود…'
                          : (_local ? 'ورود آزمایشی' : 'ورود با کد دانش‌آموزی'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (_auth.conferenceId != null) const Text('سامانهٔ همایش · فقط کد و رمز ساختگی این جلسه را وارد کن.'),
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
                  ExpansionTile(title: Text(_changingPassword ? 'تغییر رمز عبور' : 'گزینه‌های دیگر ورود و مشاور'), children: [
                  FilledButton.tonalIcon(
                    onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (route) => Directionality(
                        textDirection: TextDirection.rtl,
                        child: AdvisorScreen(
                          onSignIn: () => Navigator.of(route).pop(),
                          onPlan: () => Navigator.of(route).push(MaterialPageRoute<void>(
                            builder: (_) => ApexDemoScreen(onThemeChanged: widget.onThemeChanged, openPlan: true),
                          )),
                        ),
                      ),
                    )),
                    icon: const Icon(Icons.mic_none),
                    label: const Text('مشاور من · ضبط آفلاین'),
                  ),
                  if (connected) ...[
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => setState(() => _changingPassword = !_changingPassword),
                      child: Text(_changingPassword ? 'بازگشت به ورود' : 'تغییر رمز عبور'),
                    ),
                    const Text('برای بازیابی رمز با مرکز تماس بگیر.'),
                    if (_auth.conferenceId == null) TextButton(
                      onPressed: _busy ? null : () => _login(telegram: true),
                      child: const Text('ورود با تلگرام'),
                    ),
                  ],
                  ]),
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
