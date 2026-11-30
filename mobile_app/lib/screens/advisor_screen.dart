import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:record/record.dart';

import '../services/advisor_inbox.dart';
import '../services/mobile_auth_service.dart';
import '../theme/apex_components.dart';

class AdvisorScreen extends StatefulWidget {
  const AdvisorScreen(
      {super.key, required this.studentId, required this.onPlan, this.auth});

  final int studentId;
  final VoidCallback onPlan;
  final MobileAuthService? auth;

  @override
  State<AdvisorScreen> createState() => _AdvisorScreenState();
}

class _AdvisorScreenState extends State<AdvisorScreen>
    with WidgetsBindingObserver {
  late final _auth = widget.auth ?? MobileAuthService();
  late final _inbox = AdvisorInbox(_auth.studyToolScope(widget.studentId));
  final _text = TextEditingController();
  AudioRecorder? _recorder;
  AudioPlayer? _player;
  StreamSubscription<Uint8List>? _audioSubscription;
  Timer? _recordingLimit;
  Timer? _retry;
  final _pcm = BytesBuilder(copy: false);
  Uint8List? _draft;
  Map<String, dynamic> _data = {};
  Map<String, dynamic>? _assignment;
  bool _busy = false;
  bool _confirming = false;
  bool _recording = false;
  bool _audioBusy = false;
  bool _ready = false;
  bool _offline = false;
  String? _notice;

  List<Map<String, dynamic>> _rows(String key) =>
      (_data[key] as List? ?? []).cast<Map<String, dynamic>>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    _retry = Timer.periodic(const Duration(seconds: 30), (_) {
      if (_rows('queue').isNotEmpty) unawaited(_refresh());
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_refresh());
    if (state == AppLifecycleState.paused && _recording) {
      unawaited(_stopRecording());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _retry?.cancel();
    _recordingLimit?.cancel();
    unawaited(_audioSubscription?.cancel());
    unawaited(_recorder?.dispose());
    unawaited(_player?.dispose());
    _text.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final stored = await _inbox.load();
      final cached = await _auth.cachedCounselor(widget.studentId);
      if (!mounted) return;
      setState(() {
        _data = stored;
        _assignment = cached?['assignment'] as Map<String, dynamic>?;
        _ready = true;
        _offline = true;
      });
      await _refresh();
    } catch (_) {
      if (mounted) setState(() => _notice = 'خواندن صندوق پیام ممکن نشد.');
    }
  }

  Future<void> _save(Map<String, dynamic> data) async {
    await _inbox.save(data);
    if (mounted) setState(() => _data = data);
  }

  Future<void> _refresh() async {
    if (!mounted || !_ready || _busy || _recording || _audioBusy) return;
    if (ModalRoute.of(context)?.isCurrent != true) return;
    setState(() => _busy = true);
    try {
      final id = widget.studentId;
      final context = await _auth.fetchCounselor(id);
      final assignment = context['assignment'] as Map<String, dynamic>?;
      if (!mounted) return;
      setState(() => _assignment = assignment);
      final assignmentId = assignment?['id'];
      final thread = await _auth.fetchAdvisorMessages(id);
      if (!mounted) return;
      if (thread['assignment_id'] != assignmentId) {
        throw StateError('Assignment changed');
      }
      await _save({
        ..._data,
        'assignment_id': assignmentId,
        'messages': thread['messages']
      });
      final eligible = _rows('queue')
          .where((row) => row['assignment_id'] == assignmentId)
          .toList();
      for (final message in eligible) {
        if (!mounted) return;
        await _auth.sendAdvisorMessage(id, message);
        final queue = _rows('queue')
            .where((row) => row['event_id'] != message['event_id'])
            .toList();
        final messages = [
          {
            'author': 'student',
            'text': message['text'],
            'has_audio': message['audio'] != null,
            'event_id': message['event_id']
          },
          ..._rows('messages')
              .where((row) => row['event_id'] != message['event_id']),
        ];
        await _save(
            {..._data, 'queue': queue, 'messages': messages.take(60).toList()});
      }
      if (mounted) setState(() => _offline = false);
    } catch (_) {
      if (mounted) setState(() => _offline = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _enqueue() async {
    final assignmentId = _assignment?['id'] as int?;
    final text = _text.text.trim();
    if (_busy ||
        _audioBusy ||
        _recording ||
        assignmentId == null ||
        (text.isEmpty && _draft == null)) return;
    if (_rows('queue').length >= 3) {
      setState(() => _notice = 'صف پر است. ابتدا یک پیام را ارسال یا حذف کن.');
      return;
    }
    setState(() {
      _busy = true;
      _confirming = true;
    });
    try {
      final approved = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('اجازهٔ ارسال به مشاور'),
          content: Text(
              'این پیام برای ${_assignment?['name']} ثبت شود؟ اگر آفلاین باشی، پس از اتصال ارسال می‌شود.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialog),
                child: const Text('انصراف')),
            FilledButton(
                onPressed: () => Navigator.pop(dialog, true),
                child: const Text('تأیید ارسال')),
          ],
        ),
      );
      if (!mounted || approved != true) return;
      setState(() => _confirming = false);
      final message = AdvisorInbox.draft(assignmentId, text, _draft);
      await _save({
        ..._data,
        'queue': [..._rows('queue'), message]
      });
      if (!mounted) return;
      _text.clear();
      setState(() {
        _draft = null;
        _notice = null;
      });
      await _player?.release();
    } catch (_) {
      if (mounted) setState(() => _notice = 'ذخیرهٔ پیام ممکن نشد.');
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _confirming = false;
        });
      }
    }
    await _refresh();
  }

  Future<void> _discardQueued(String eventId) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _save({
        ..._data,
        'queue':
            _rows('queue').where((row) => row['event_id'] != eventId).toList(),
      });
    } catch (_) {
      if (mounted) setState(() => _notice = 'حذف پیام ممکن نشد.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _startRecording() async {
    if (_recording || _audioBusy) return;
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      setState(() => _notice = 'ضبط خصوصی صدا در نسخهٔ اندروید در دسترس است.');
      return;
    }
    setState(() => _audioBusy = true);
    try {
      final recorder = _recorder ??= AudioRecorder();
      if (!await recorder.hasPermission()) {
        if (mounted)
          setState(() => _notice = 'برای ضبط، اجازهٔ میکروفون لازم است.');
        return;
      }
      if (!mounted) return;
      await _player?.release();
      _pcm.clear();
      final stream = await recorder.startStream(const RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: voiceSampleRate,
        numChannels: 1,
      ));
      if (!mounted) return;
      setState(() {
        _draft = null;
        _notice = null;
        _recording = true;
      });
      _audioSubscription = stream.listen((bytes) {
        final count = min(maxVoicePcmBytes - _pcm.length, bytes.length);
        if (count > 0) _pcm.add(Uint8List.sublistView(bytes, 0, count));
        if (_pcm.length == maxVoicePcmBytes) unawaited(_stopRecording());
      }, onError: (Object _) => unawaited(_stopRecording()));
      _recordingLimit =
          Timer(const Duration(seconds: voiceSeconds), _stopRecording);
    } catch (_) {
      if (mounted) setState(() => _notice = 'میکروفون برای ضبط آماده نیست.');
    } finally {
      if (mounted) setState(() => _audioBusy = false);
    }
  }

  Future<void> _stopRecording() async {
    if (!_recording || _audioBusy) return;
    setState(() => _audioBusy = true);
    _recordingLimit?.cancel();
    try {
      await _recorder?.stop();
      final bytes = _pcm.takeBytes();
      final usable = bytes.length - bytes.length % 2;
      if (!mounted) return;
      setState(() {
        _draft = usable == 0
            ? null
            : advisorWave(Uint8List.sublistView(bytes, 0, usable));
        if (_draft == null) _notice = 'صدایی ثبت نشد. دوباره تلاش کن.';
      });
    } catch (_) {
      if (mounted) setState(() => _notice = 'ذخیرهٔ ضبط ممکن نشد.');
    } finally {
      unawaited(_audioSubscription?.cancel());
      _audioSubscription = null;
      if (mounted)
        setState(() {
          _recording = false;
          _audioBusy = false;
        });
    }
  }

  Future<void> _play(Uint8List wave) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      setState(
          () => _notice = 'پیش‌نمایش خصوصی صدا در نسخهٔ اندروید در دسترس است.');
      return;
    }
    try {
      final player = _player ??= AudioPlayer();
      await player.stop();
      await player.play(BytesSource(wave, mimeType: 'audio/wav'));
    } catch (_) {
      if (mounted) setState(() => _notice = 'پخش پیش‌نمایش ممکن نشد.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final assignmentId = _assignment?['id'];
    final messages = _data['assignment_id'] == assignmentId
        ? _rows('messages')
        : <Map<String, dynamic>>[];
    final queue = _rows('queue');
    return Scaffold(
      appBar: AppBar(
        title: const Text('مشاور من'),
        actions: [
          IconButton(
            tooltip: 'تازه‌سازی پیام‌ها',
            onPressed: _busy
                ? null
                : _ready
                    ? _refresh
                    : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const CircleAvatar(child: Icon(Icons.support_agent)),
            title: Text(_assignment?['name']?.toString() ?? 'مشاور من'),
            subtitle: Text(_offline
                ? 'نمایش اطلاعات ذخیره‌شده'
                : 'ارتباط با مشاور تخصیص‌یافته'),
          ),
          FilledButton.tonalIcon(
            onPressed: _recording || _audioBusy ? null : widget.onPlan,
            icon: const Icon(Icons.calendar_today_outlined),
            label: const Text('برنامهٔ امروز و هفته'),
          ),
          if (_busy && !_confirming) const LinearProgressIndicator(),
          if (_notice != null) Text(_notice!),
          if (_ready && assignmentId == null)
            const Text(
                'برای ارسال پیام، حساب باید مشاور تخصیص‌یافته داشته باشد.'),
          if (assignmentId != null) ...[
            const ApexSection('پیام تازه'),
            TextField(
              controller: _text,
              enabled: !_busy,
              minLines: 2,
              maxLines: 4,
              maxLength: 1000,
              decoration: const InputDecoration(hintText: 'پیامت را بنویس'),
            ),
            Wrap(
              spacing: 8,
              children: [
                if (_draft == null)
                  OutlinedButton.icon(
                    onPressed: _audioBusy || _busy
                        ? null
                        : _recording
                            ? _stopRecording
                            : _startRecording,
                    icon: Icon(_recording
                        ? Icons.stop_circle_outlined
                        : Icons.mic_none),
                    label:
                        Text(_recording ? 'پایان ضبط' : 'ضبط صدا، تا ۲۰ ثانیه'),
                  ),
                if (_draft case final Uint8List audio) ...[
                  OutlinedButton.icon(
                    onPressed: _busy ? null : () => _play(audio),
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('پیش‌نمایش'),
                  ),
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () async {
                            setState(() => _draft = null);
                            await _player?.release();
                          },
                    child: const Text('حذف ضبط'),
                  ),
                ],
                FilledButton(
                  onPressed:
                      _busy || _audioBusy || _recording ? null : _enqueue,
                  child: const Text('ارسال به مشاور'),
                ),
              ],
            ),
          ],
          if (queue.isNotEmpty) const ApexSection('در انتظار ارسال'),
          for (final item in queue)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(item['audio'] == null
                  ? item['text'] as String
                  : 'گزارش صوتی'),
              subtitle: Text(item['assignment_id'] == assignmentId
                  ? 'روی گوشی ذخیره شده'
                  : 'متعلق به تخصیص قبلی مشاور'),
              leading: item['audio'] == null
                  ? null
                  : IconButton(
                      tooltip: 'پخش پیام در صف',
                      onPressed: _recording || _audioBusy
                          ? null
                          : () => _play(base64Decode(item['audio'] as String)),
                      icon: const Icon(Icons.play_arrow),
                    ),
              trailing: IconButton(
                tooltip: 'حذف از صف',
                onPressed: _busy
                    ? null
                    : () => _discardQueued(item['event_id'] as String),
                icon: const Icon(Icons.delete_outline),
              ),
            ),
          if (messages.isNotEmpty) const ApexSection('پیام‌ها و پاسخ‌ها'),
          for (final item in messages)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(item['author'] == 'student'
                  ? Icons.person_outline
                  : Icons.support_agent),
              title: Text(item['text'] == ''
                  ? 'گزارش صوتی ارسال‌شده'
                  : item['text'] as String),
              subtitle: Text(item['author'] == 'student' ? 'شما' : 'مشاور'),
            ),
        ],
      ),
    );
  }
}
