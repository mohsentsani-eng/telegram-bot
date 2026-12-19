import '../theme/summit.dart';
import 'preferences_screen.dart';
import 'dart:io';
import 'dart:async' show TimeoutException;
import 'package:file_picker/file_picker.dart';
import 'advisor_screen.dart';
import 'conference_screen.dart';
import '../theme/field_art.dart';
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
  static const _conferenceTools = bool.fromEnvironment('APEX_CONFERENCE_TOOLS',
      defaultValue: !bool.fromEnvironment('dart.vm.product'));
  static const _local = MobileAuthService.isLocalTest;

  bool _busy = false;
  String? _status;
  String? _error;

  Future<void> _pairCenter() async {
    if (_busy) return;
    setState(() { _busy = true; _error = null; });
    try {
      final result = await FilePicker.platform.pickFiles(type: FileType.any);
      if (result == null || !mounted) return;
      final file = result.files.single;
      if (file.path == null || file.size > 8192) throw const FormatException();
      final raw = await File(file.path!).readAsBytes();
      if (!mounted) return;
      var code = '';
      final confirmation = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          scrollable: true,
          title: const Text('تأیید مدیر مرکز'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('مدیر باید کد تطبیق را حضوری از روی پنل خودش وارد کند. از کد همراه فایل استفاده نکن.'),
            TextField(
              autocorrect: false, enableSuggestions: false,
              textDirection: TextDirection.ltr,
              maxLength: 19, onChanged: (value) => code = value,
              decoration: const InputDecoration(labelText: 'کد تطبیق مرکز'),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('انصراف')),
            FilledButton(onPressed: () => Navigator.pop(ctx, code), child: const Text('تأیید اتصال')),
          ],
        ),
      );
      if (!mounted || confirmation == null) return;
      await MobileAuthService.pairCenter(raw, confirmation);
      _clearForm();
    } catch (error) {
      if (mounted) setState(() => _error = switch (error) {
        StateError() => error.message,
        FormatException() => 'فایل اتصال معتبر نیست. فایل مرکز را انتخاب کن.',
        _ => 'اتصال امن تأیید نشد. شبکه و فایل مرکز را با مدیر بررسی کن.',
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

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
      if (!_conferenceTools) {
        setState(() => _error = 'کد اختصاصی مرکز را وارد کن.');
        return;
      }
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
      final check = await _auth.probeCenter();
      if (mounted) {
        await showDialog<void>(context: context, builder: (context) => AlertDialog(
          title: Text(check.usb ? 'اتصال با کابل برقرار است' : 'اتصال امن به مرکز برقرار است'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(check.host, textDirection: TextDirection.ltr),
            Text('زمان بررسی ${fa(check.elapsedMs)} میلی‌ثانیه'),
            const Text('ورود با کد، برنامه، پیام و بازخورد مشاور در دسترس‌اند.'),
          ]),
          actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('بستن'))],
        ));
      }
    } catch (error) {
      if (mounted) setState(() => _error = switch (error) {
        StateError() => error.message,
        HandshakeException() => 'گواهی اتصال امن تأیید نشد. تاریخ گوشی را بررسی کن.',
        TimeoutException() => 'مهلت پاسخ تمام شد. با یک شبکهٔ دیگر هم امتحان کن.',
        FormatException() => 'پاسخ مرکز معتبر نبود. اتصال شبکه را بررسی کن.',
        _ => 'ارتباط با مرکز برقرار نشد. می‌توانی آفلاین ادامه بدهی.',
      });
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
              if(_conferenceTools) const Text('برای اتصال با کابل، گواهی جلسهٔ همایش را انتخاب کن.'),
              if(_conferenceTools) TextButton(onPressed: () => Navigator.pop(sheet, 'pair'), child: const Text('انتخاب گواهی همایش')),
              if (_auth.conferenceId != null)
                TextButton(onPressed: () => Navigator.pop(sheet, 'leave'), child: const Text('بازگشت به سامانهٔ مرکز')),
              if (MobileAuthService.pilot)
                TextButton(onPressed: () => Navigator.pop(sheet, 'center'), child: const Text('انتخاب فایل اتصال مرکز')),
              if (_auth.isConfigured && !_auth.needsCenter)
                TextButton(onPressed: () => Navigator.pop(sheet, 'check'), child: const Text('بررسی اتصال سامانه')),
            ]),
            if(_conferenceTools)const ListTile(title: Text('حساب نمونهٔ آفلاین'), subtitle: SelectableText('DEMO-42  ·  ApexDemo-42!', textDirection: TextDirection.ltr)),
            if(_conferenceTools) OutlinedButton.icon(onPressed: () => Navigator.pop(sheet, 'demo'),
              icon: const Icon(Icons.visibility_outlined), label: const Text('نمایش همایش · دادهٔ ساختگی')),
          ]),
        ),
      ),
    );
    if (!mounted || choice == null) return;
    switch (choice) {
      case 'center':
        await _pairCenter();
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
    final connected = _auth.isConfigured && !_local && !_auth.needsCenter;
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
                padding: const EdgeInsets.fromLTRB(18,12,18,32),
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                children: [
                  Summit(altitude:.27,child:Stack(children:[
                    Padding(padding:EdgeInsets.fromLTRB(12,21,16,_auth.needsCenter?70:MediaQuery.textScalerOf(context).scale(14)>17?146:115),
                      child:Align(alignment:AlignmentDirectional.centerStart,
                        child:FractionallySizedBox(widthFactor:.60,child:Column(
                          crossAxisAlignment:CrossAxisAlignment.start,children:[
                          Semantics(label:'Apex360',excludeSemantics:true,child:FittedBox(
                            fit:BoxFit.scaleDown,child:Row(mainAxisSize: MainAxisSize.min,children:[
                              const FieldMark(FieldIcon.brand,size:42),
                              const SizedBox(width:4),
                              Text.rich(TextSpan(text:'Apex',children:[
                                TextSpan(text:'360',style:TextStyle(color:theme.colorScheme.secondary))]),
                                style:TextStyle(color:theme.colorScheme.onSurface,fontSize:35,height:1.15,
                                  fontWeight:FontWeight.w800,letterSpacing:-1),textDirection:TextDirection.ltr)
                            ]))),
                          Text('ترنم همدلی',style:theme.textTheme.labelMedium),
                          const SizedBox(height:6),
                          if (!_auth.needsCenter || MediaQuery.textScalerOf(context).scale(14)<=17)
                            Text('فراتر از مطالعه، به سوی رشد.',style:theme.textTheme.titleSmall),
                        ])))),
                    Positioned(left:3,top:2,child:IconButton(
                      tooltip:'تنظیمات', icon:const Icon(Icons.settings_outlined,size:22),
                      color:theme.colorScheme.onSurface,
                      onPressed:_busy?null:_settings))
                  ])),
                  const SizedBox(height:10),
                  if (!_auth.needsCenter) ApexSection(_local ? 'ورود آزمایشی همایش' : 'ورود به فضای دانش‌آموز'),
                  if (_auth.needsCenter) ...[
                    FilledButton.icon(onPressed: _busy ? null : _pairCenter,
                      icon: const Icon(Icons.link_rounded), label: const Text('اتصال به مرکز')),
                  ] else if (_auth.center != null)
                    Text(Uri.parse(_auth.center!.origin).host, textDirection: TextDirection.ltr,
                      textAlign: TextAlign.center, style: theme.textTheme.labelLarge)
                  else if (!connected)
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
                  if (!_local && !_auth.needsCenter) ...[
                    TextField(
                      controller: _code,
                      enabled: !_busy,
                      textDirection: TextDirection.ltr,
                      autocorrect: false,
                      enableSuggestions: false,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(labelText: 'کد دانش‌آموزی', prefixIcon: Icon(Icons.badge_outlined)),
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
                      decoration: const InputDecoration(labelText: 'رمز عبور', prefixIcon: Icon(Icons.lock_outline_rounded)),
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
                  if (!_auth.needsCenter) FilledButton.icon(
                    onPressed: _busy ? null : () => _login(),
                    icon: const Icon(Icons.login_rounded),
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
                  if (_auth.needsCenter)
                    const Text('برای اتصال، فایل و کد تطبیق را حضوری از مدیر مرکز بگیر.'),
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
                    const Text('کد و رمز اولیه یا رمز تازه را از مرکز بگیر.'),
                    if (_auth.conferenceId == null && _auth.center == null) TextButton(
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
