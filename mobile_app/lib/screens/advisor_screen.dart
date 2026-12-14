import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:record/record.dart';
import 'package:shamsi_date/shamsi_date.dart';

import '../services/advisor_inbox.dart';
import '../services/mobile_auth_service.dart';
import '../theme/apex_components.dart';
import '../theme/world_scene.dart';

class AdvisorScreen extends StatefulWidget {
  const AdvisorScreen({
    super.key,
    this.studentId,
    this.onSignIn,
    this.simulation = false,
    this.demoScope,
    required this.onPlan,this.onPlanDetails,this.onReport,this.reportSummary,
    this.navigation,
    this.auth,
  });

  final Widget? navigation;
  final VoidCallback? onReport;
  final String? reportSummary;
  final int? studentId;
  final VoidCallback? onSignIn;
  final bool simulation;
  final String? demoScope;
  final FutureOr<void> Function() onPlan;
  final Future<void> Function()? onPlanDetails;
  final MobileAuthService? auth;

  @override
  State<AdvisorScreen> createState() => _AdvisorScreenState();
}

class _AdvisorScreenState extends State<AdvisorScreen>
    with WidgetsBindingObserver {
  late final _auth = widget.auth ?? MobileAuthService();
  late final _inbox = AdvisorInbox(
    widget.demoScope ??
        (widget.studentId == null
            ? 'personal_voice'
            : _auth.studyToolScope(widget.studentId!)),
  );
  bool get _local => widget.studentId == null;
  final _text = TextEditingController();
  int _shownMessages = 5;
  AudioRecorder? _recorder;
  AudioPlayer? _player;
  StreamSubscription<Uint8List>? _audioSubscription;
  Timer? _recordingLimit;
  Timer? _retry;
  final _encoded = BytesBuilder(copy: false);
  Uint8List? _draft;
  Uint8List? _attachment;
  String? _attachmentName;
  Map<String, dynamic> _data = {};
  Map<String, dynamic>? _assignment;
  bool _busy = false;
  bool _refreshing = false;
  Future<void> _writes = Future.value();
  Map<String, dynamic>? _plan;
  List<dynamic>? _meetings;
  bool _confirming = false;
  bool _recording = false;
  bool _audioBusy = false;
  bool _ready = false;
  bool _storageAvailable = false;
  bool _offline = false;
  bool _playing = false;
  StreamSubscription<PlayerState>? _playerState;
  String? _notice;

  List<Map<String, dynamic>> _rows(String key) =>
      (_data[key] as List? ?? []).cast<Map<String, dynamic>>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    _retry = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!_local &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        unawaited(_refresh());
      }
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
    unawaited(_playerState?.cancel());
    unawaited(_player?.dispose());
    _text.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final id = widget.studentId;
      final saved = widget.simulation && widget.demoScope == null
          ? <String, dynamic>{}
          : await _inbox.load();
      final stored = widget.simulation && saved.isEmpty
          ? <String, dynamic>{
              'messages': <Map<String, dynamic>>[
                {
                  'author': 'counselor',
                  'text': 'سلام! برای امروز یک هدف کوچک انتخاب کنیم؟'
                },
                {
                  'author': 'student',
                  'text': 'می‌خواهم با مرور معادله شروع کنم.'
                },
              ],
            }
          : saved;
      final cached = id == null ? null : await _auth.cachedCounselor(id);
      final rawDraft = stored['draft_audio'];
      final draft = rawDraft is String ? base64Decode(rawDraft) : null;
      if (!mounted) return;
      setState(() {
        _data = stored;
        _assignment = cached?['assignment'] as Map<String, dynamic>?;
        _meetings = cached?['meetings'] as List?;
        _plan = cached?['plan'] as Map<String, dynamic>?;
        _draft = draft;
        _ready = true;
        _storageAvailable = true;
        _offline = true;
      });
      await _refresh();
    } catch (_) {
      if (mounted)
        setState(() {
          _ready = true;
          _offline = true;
          _notice =
              'خواندن پیام‌های ذخیره‌شده ممکن نشد. می‌توانی ضبط کنی؛ برای پیام‌ها دوباره تلاش کن.';
        });
    }
  }

  Future<void> _save(
      Map<String, dynamic> Function(Map<String, dynamic>) change) {
    final write = _writes.then((_) async {
      if ((!widget.simulation || widget.demoScope != null) &&
          !_storageAvailable) {
        throw StateError('Draft storage unavailable');
      }
      final data = change(_data);
      if (!widget.simulation || widget.demoScope != null)
        await _inbox.save(data);
      if (mounted) {
        setState(() => _data = data);
      } else {
        _data = data;
      }
    });
    _writes = write.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return write;
  }

  Future<void> _refresh() async {
    if (!mounted ||
        _local ||
        !_storageAvailable ||
        _busy ||
        _refreshing ||
        _recording ||
        _audioBusy) return;
    if (ModalRoute.of(context)?.isCurrent != true) return;
    setState(() {
      _refreshing = true;
      _notice = null;
    });
    try {
      final id = widget.studentId!;
      final context = await _auth.fetchCounselor(id);
      final assignment = context['assignment'] as Map<String, dynamic>?;
      if (!mounted) return;
      setState(() {
        _assignment = assignment;
        _meetings = context['meetings'] as List?;
        _plan = context['plan'] as Map<String, dynamic>?;
      });
      final assignmentId = assignment?['id'];
      final thread = await _auth.fetchAdvisorMessages(id);
      if (!mounted) return;
      if (thread['assignment_id'] != assignmentId) {
        throw StateError(
          'تخصیص مشاور هنگام دریافت پیام تغییر کرد. صفحه را تازه‌سازی کن.',
        );
      }
      await _save((current) => {
            ...current,
            'assignment_id': assignmentId,
            'messages': thread['messages'],
            'last_sync':DateTime.now().toUtc().toIso8601String(),
          });
      final eligible = _rows('queue')
          .where((row) => row['assignment_id'] == assignmentId)
          .toList();
      var legacyAck = false;
      for (final message in eligible) {
        if (!mounted) return;
        if (message['attachment'] != null && thread['attachments'] != true) {
          setState(
            () => _notice =
                'پیوست تا فعال شدن این قابلیت در سامانه در صف می‌ماند.',
          );
          continue;
        }
        final messageId = await _auth.sendAdvisorMessage(id, message);
        legacyAck = legacyAck || messageId == null;
        await _save((current) => {
              ...current,
              'queue': _rows('queue')
                  .where((row) => row['event_id'] != message['event_id'])
                  .toList(),
              'messages': [
                {
                  'author': 'student',
                  'text': message['text'],
                  'has_audio': message['audio'] != null,
                  'attachment_type': switch (message['attachment']) {
                    String value when value.startsWith('iVBORw0KGgo') =>
                      'image/png',
                    String value when value.startsWith('/9j/') => 'image/jpeg',
                    String value when value.startsWith('JVBERi0') =>
                      'application/pdf',
                    _ => null,
                  },
                  'event_id': message['event_id'],
                  if (messageId != null) 'id': messageId,
                },
                ..._rows('messages').where((row) =>
                    row['author'] != 'student' ||
                    row['event_id'] != message['event_id']),
              ],
            });
      }
      if (legacyAck && mounted) {
        final delivered = await _auth.fetchAdvisorMessages(id);
        if (!mounted) return;
        if (delivered['assignment_id'] == assignmentId &&
            (delivered['messages'] as List).isNotEmpty) {
          await _save(
              (current) => {...current, 'messages': delivered['messages']});
        }
      }
      if (mounted) setState(() => _offline = false);
    } catch (error) {
      if (mounted)
        setState(() {
          _offline = true;
          _notice = error is StateError
              ? error.message
              : _rows('queue').isEmpty
                  ? 'ارتباط با سامانه برقرار نشد. ضبط و پیش‌نمایش روی گوشی در دسترس است.'
                  : 'ارسال تأیید نشد. پیام در صف مانده است. پس از اتصال تازه‌سازی کن.';
        });
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  Future<void> _markRead(int messageId) async {
    try {
      await _auth.markAdvisorMessageRead(widget.studentId!, messageId);
      await _refresh();
    } catch (_) {
      if (mounted)
        setState(() => _notice = 'تأیید خواندن ثبت نشد. دوباره تلاش کن.');
    }
  }

  Future<void> _showFeedback() async {
    if (_local && !widget.simulation) {
      await _details('بازخوردهای مشاور', [_requiresAccount]);
      return;
    }
    late final feedback = widget.simulation
        ? Future.value([
            <String, dynamic>{
              'subject': 'ریاضی · نمونه',
              'message': 'مرور کوتاه معادله را فردا هم تکرار کن.'
            }
          ])
        : _auth.fetchReportFeedback(widget.studentId!);
    await showAdvisorFeedback(context,feedback);
  }

  static const _requiresAccount =
      'برای گفتگو با مشاورت، با کد دانش‌آموزی وارد شو.';

  Future<void> _details(String title, List<String> lines) =>
      showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (_) => Directionality(
            textDirection: TextDirection.rtl,
            child: SafeArea(
              child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
                  children: [
                    Text(title, style: Theme.of(context).textTheme.titleLarge),
                    for (final line in lines) ListTile(title: Text(line)),
                  ]),
            )),
      );

  String _meetingTime(DateTime local) {
    final day = Jalali.fromDateTime(local);
    final minute = local.minute.toString().padLeft(2, '0');
    return fa('${day.year}/${day.month}/${day.day} · ${local.hour}:$minute');
  }

  List<DateTime> _upcoming() {
    final now = DateTime.now();
    final dates = widget.simulation
        ? [DateTime(now.year, now.month, now.day + 1, 16)]
        : [
            for (final value in _meetings ?? [])
              if (DateTime.tryParse(value.toString())
                  case final DateTime parsed)
                if (parsed.isAfter(now)) parsed.toLocal(),
          ];
    return dates..sort();
  }

  Future<void> _showMeetings() {
    final dates=_upcoming();
    return _details('جلسات مشاوره', [
      if (widget.simulation) 'زمان ساختگی برای تمرین',
      if (!_local && _offline) 'آخرین اطلاعات ذخیره‌شده روی گوشی',
      if (dates.isNotEmpty) 'به وقت دستگاه',
      ...dates.map(_meetingTime),
      if (dates.isEmpty)
        _local
            ? _requiresAccount
            : _meetings == null && _assignment != null
                ? 'زمان جلسات از سامانه دریافت نشده است.'
                : 'جلسهٔ آینده‌ای ثبت نشده است.',
    ]);
  }

  Future<void> _openPlan() async {
    if (widget.simulation && widget.demoScope != null) {
      await widget.onPlan();
      return;
    }
    if (widget.simulation) {
      await _details('برنامهٔ امروز و هفته', [
        'امروز · مشاور · تمرین معادله، ۲۰ دقیقه',
        'امروز · شخصی · مرور لغت‌ها، ۱۰ دقیقه'
      ]);
      return;
    }
    await widget.onPlan();
    if (mounted && !_local) await _refresh();
  }

  Future<void> _checkConnection() async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    var reachable = false;
    try {
      await _auth.checkCentralWorkflow(requireAdvisor: true);
      reachable = true;
    } catch (error) {
      if (mounted)
        setState(() => _notice = error is StateError
            ? error.message
            : 'سامانه پاسخ نداد. اتصال اینترنت را بررسی کن.');
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
    if (reachable && mounted) await _refresh();
  }

  Future<void> _saveTextDraft(int assignmentId) async {
    final text = _text.text.trim();
    if (text.isEmpty || _busy) return;
    try {
      await _save((current) => {
            ...current,
            'draft_text': {'assignment_id': assignmentId, 'text': text},
          });
      if (mounted) setState(() => _notice = 'پیش‌نویس پیام روی گوشی ذخیره شد.');
    } catch (_) {
      if (mounted) setState(() => _notice = 'ذخیرهٔ پیش‌نویس پیام ممکن نشد.');
    }
  }

  Future<void> _enqueue() async {
    final assignmentId = _assignment?['id'] as int?;
    final text = _text.text.trim();
    if (_busy || _audioBusy || _recording) return;
    if (widget.simulation) {
      if (text.isEmpty && _draft == null) {
        setState(() => _notice = 'متن نمونه بنویس یا صدا ضبط کن.');
        return;
      }
      final audio = _draft;
      setState(() => _busy = true);
      try {
        await _save((current) => {
              ...current,
              'draft_audio': null,
              'messages': [
                ...(current['messages'] as List? ?? []),
                {
                  'author': 'student',
                  'text': text,
                  if (audio != null) 'sample_audio': base64Encode(audio)
                },
                {
                  'author': 'counselor',
                  'text': 'پاسخ نمونه: پیام تمرینی‌ات رسید.'
                },
              ]
            });
        if (!mounted) return;
        setState(() {
          _draft = null;
          _text.clear();
          _notice = 'پیام تمرینی در حساب نمونه ثبت شد.';
        });
      } catch (_) {
        if (mounted)
          setState(
              () => _notice = 'ذخیرهٔ پیام نمونه ممکن نشد. دوباره تلاش کن.');
      } finally {
        if (mounted) setState(() => _busy = false);
      }
      return;
    }
    if (assignmentId == null) {
      setState(() => _notice = _local
          ? 'برای ارسال با حساب دانش‌آموز وارد شو و مشاور تخصیص‌یافته داشته باش.'
          : 'مشاور تخصیص‌یافته در دسترس نیست. پس از اتصال، صفحه را تازه‌سازی کن.');
      return;
    }
    if (text.isEmpty && _draft == null && _attachment == null) {
      setState(
          () => _notice = 'پیش از ارسال، متن بنویس یا صدا و پیوست اضافه کن.');
      return;
    }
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
            'این پیام برای ${_assignment?['name']} ثبت شود؟ اگر آفلاین باشی، پس از اتصال ارسال می‌شود.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('انصراف'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('تأیید ارسال'),
            ),
          ],
        ),
      );
      if (!mounted || approved != true) return;
      setState(() => _confirming = false);
      final message = AdvisorInbox.draft(
        assignmentId,
        text,
        _draft,
        attachment: _attachment,
      );
      await _save((current) => {
            ...current,
            'queue': [..._rows('queue'), message],
            'draft_audio': null,
            if (current['draft_text'] case {'assignment_id': int owner}
                when owner == assignmentId)
              'draft_text': null,
          });
      if (!mounted) return;
      _text.clear();
      setState(() {
        _attachment = null;
        _attachmentName = null;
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
    if (_busy || _refreshing) return;
    setState(() => _busy = true);
    try {
      await _save((current) => {
            ...current,
            'queue': _rows('queue')
                .where((row) => row['event_id'] != eventId)
                .toList(),
          });
    } catch (_) {
      if (mounted) setState(() => _notice = 'حذف پیام ممکن نشد.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _startRecording() async {
    if (_recording || _audioBusy || _attachment != null) return;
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
      _encoded.clear();
      final stream = await recorder.startStream(
        const RecordConfig(
          encoder: AudioEncoder.aacLc,
          bitRate: 24000,
          sampleRate: voiceSampleRate,
          numChannels: 1,
        ),
      );
      if (!mounted) return;
      setState(() {
        _draft = null;
        _notice = null;
        _recording = true;
      });
      _audioSubscription = stream.listen((bytes) {
        if (_encoded.length + bytes.length <= maxAdvisorAudioBytes) {
          _encoded.add(bytes);
        } else {
          unawaited(_stopRecording());
        }
      }, onError: (Object _) => unawaited(_stopRecording()));
      _recordingLimit = Timer(
        const Duration(seconds: voiceSeconds),
        _stopRecording,
      );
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
      final bytes = _encoded.takeBytes();
      if (!mounted) return;
      if (bytes.isEmpty) {
        setState(() => _notice = 'صدایی ثبت نشد. دوباره تلاش کن.');
      } else {
        setState(() => _draft = bytes);
        await _save(
            (current) => {...current, 'draft_audio': base64Encode(bytes)});
        if (mounted)
          setState(() => _notice = widget.simulation
              ? 'پیش‌نویس این نمایش آماده است.'
              : 'صدا روی گوشی ذخیره شد. برای شنیدن، پیش‌نمایش را بزن.');
      }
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
        () => _notice = 'پیش‌نمایش خصوصی صدا در نسخهٔ اندروید در دسترس است.',
      );
      return;
    }
    try {
      final player = _player ??= AudioPlayer();
      _playerState ??= player.onPlayerStateChanged.listen((state) {
        if (mounted) setState(() => _playing = state == PlayerState.playing);
      });
      await player.stop();
      await player.play(BytesSource(wave, mimeType: advisorAudioMime(wave)));
    } catch (_) {
      if (mounted) setState(() => _notice = 'پخش پیش‌نمایش ممکن نشد.');
    }
  }

  Future<void> _stopPreview() async {
    try {
      await _player?.stop();
    } catch (_) {
      if (mounted) setState(() => _notice = 'توقف پخش ممکن نشد.');
    }
  }

  Future<void> _importLocalDraft() async {
    if (_audioBusy ||
        _busy ||
        _draft != null ||
        _recording ||
        _attachment != null) return;
    final allow = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('آوردن پیش‌نویس محلی'),
        content: const Text(
            'فقط اگر ضبط محلی متعلق به خودت است، آن را به این حساب کپی کن. ارسال دوباره تأیید جداگانه می‌خواهد.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('انصراف')),
          FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('کپی پیش‌نویس')),
        ],
      ),
    );
    if (!mounted || allow != true || _audioBusy || _busy || _draft != null)
      return;
    setState(() => _audioBusy = true);
    try {
      final local = await AdvisorInbox('personal_voice').load();
      final raw = local['draft_audio'];
      if (raw is! String) {
        if (mounted)
          setState(() => _notice = 'پیش‌نویس محلی روی این گوشی پیدا نشد.');
        return;
      }
      final bytes = base64Decode(raw);
      await _save((current) => {...current, 'draft_audio': raw});
      if (mounted)
        setState(() {
          _draft = bytes;
          _notice = 'پیش‌نویس کپی شد. پیش از ارسال آن را بشنو.';
        });
    } catch (_) {
      if (mounted) setState(() => _notice = 'خواندن پیش‌نویس محلی ممکن نشد.');
    } finally {
      if (mounted) setState(() => _audioBusy = false);
    }
  }

  Future<void> _deleteDraft() async {
    if (_audioBusy || _busy) return;
    setState(() => _audioBusy = true);
    try {
      await _save((current) => {...current, 'draft_audio': null});
      if (mounted)
        setState(() {
          _draft = null;
          _notice = 'ضبط پاک شد.';
        });
      await _player?.release();
    } catch (_) {
      if (mounted) setState(() => _notice = 'پاک کردن ضبط ممکن نشد.');
    } finally {
      if (mounted) setState(() => _audioBusy = false);
    }
  }

  Future<void> _pickAttachment() async {
    if (_audioBusy || _recording || _draft != null) return;
    setState(() => _audioBusy = true);
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['png', 'jpg', 'jpeg', 'pdf'],
        withData: false,
        withReadStream: true,
      );
      final file = result?.files.single;
      if (file == null || !mounted) return;
      final stream = file.readStream;
      if (stream == null || file.size > maxAdvisorAudioBytes) {
        throw const FormatException('Attachment size');
      }
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in stream) {
        if (bytes.length + chunk.length > maxAdvisorAudioBytes) {
          throw const FormatException('Attachment size');
        }
        bytes.add(chunk);
      }
      if (bytes.isEmpty) throw const FormatException('Empty attachment');
      if (mounted)
        setState(() {
          _attachment = bytes.takeBytes();
          _attachmentName = file.name;
          _notice = null;
        });
    } catch (_) {
      if (mounted)
        setState(() => _notice = 'یک تصویر یا PDF تا ۶۴۰ کیلوبایت انتخاب کن.');
    } finally {
      if (mounted) setState(() => _audioBusy = false);
    }
  }

  Future<void> _downloadAttachment(int id, String type) async {
    if (_audioBusy || _recording) return;
    setState(() => _audioBusy = true);
    try {
      final bytes = await _auth.fetchAdvisorMedia(
        widget.studentId!,
        id,
        attachment: true,
      );
      const extensions = {
        'image/png': 'png',
        'image/jpeg': 'jpg',
        'application/pdf': 'pdf',
      };
      final extension = extensions[type];
      if (!mounted || extension == null) return;
      await FilePicker.platform.saveFile(
        fileName: 'apex360.$extension',
        bytes: bytes,
      );
    } catch (_) {
      if (mounted) setState(() => _notice = 'دریافت یا ذخیرهٔ پیوست ممکن نشد.');
    } finally {
      if (mounted) setState(() => _audioBusy = false);
    }
  }

  Widget? _mediaAction(Map<String, dynamic> item) {
    if (item['sample_audio'] case final String audio) {
      return IconButton(
          tooltip: 'پخش پیام صوتی نمونه',
          icon: const Icon(Icons.play_arrow),
          onPressed: _audioBusy || _recording
              ? null
              : () => _play(base64Decode(audio)));
    }
    final id = item['id'];
    if (id is! int) return null;
    final type = item['attachment_type'];
    if (type is String) {
      return IconButton(
        tooltip: 'دریافت پیوست',
        onPressed: _audioBusy || _recording
            ? null
            : () => _downloadAttachment(id, type),
        icon: const Icon(Icons.download),
      );
    }
    if (item['has_audio'] == true || item['has_audio'] == 1) {
      return IconButton(
        tooltip: 'پخش پیام صوتی',
        onPressed: _audioBusy || _recording ? null : () => _playMessage(id),
        icon: const Icon(Icons.play_arrow),
      );
    }
    return null;
  }

  Future<void> _playMessage(int messageId) async {
    if (_audioBusy || _recording) return;
    setState(() => _audioBusy = true);
    try {
      final audio = await _auth.fetchAdvisorMedia(widget.studentId!, messageId);
      if (mounted) await _play(audio);
    } catch (_) {
      if (mounted)
        setState(() => _notice =
            'صدا در دسترس نیست. پس از ورود و اتصال، صفحه را تازه‌سازی کن.');
    } finally {
      if (mounted) setState(() => _audioBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final assignmentId = _assignment?['id'];
    final messages = _data['assignment_id'] == assignmentId
        ? _rows('messages')
        : <Map<String, dynamic>>[];
    final queue = _rows('queue');
    final savedText = switch (_data['draft_text']) {
      {'assignment_id': int owner, 'text': String text}
          when owner == assignmentId =>
        text,
      _ => null,
    };
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final chat = (!_local && assignmentId!=null) || widget.simulation;
    final nextMeeting=_upcoming().firstOrNull;
    final lastSync=assignmentId!=null && _data['assignment_id']==assignmentId?
        DateTime.tryParse(_data['last_sync']?.toString()??'')?.toLocal():null;
    final pending=queue.where((r)=>r['assignment_id']==assignmentId).length;
    final title = widget.simulation
        ? 'مشاور نمونه'
        : _assignment?['name']?.toString() ?? 'مشاور من';
    final state = widget.simulation
        ? 'گفت‌وگوی آزمایشی'
        : _local
            ? 'یادداشت صوتی روی گوشی'
            : _offline
                ? (_assignment==null?'آفلاین · بدون اطلاعات مشاور':'آفلاین · ذخیره‌شده')
                : _assignment == null
                    ? (_ready?'در انتظار تخصیص مشاور':'در حال بررسی اتصال')
                    : 'متصل به مرکز';
    final shown = widget.simulation
        ? messages
            .skip((messages.length - _shownMessages).clamp(0, messages.length))
        : messages.take(_shownMessages).toList().reversed;
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Scaffold(
      bottomNavigationBar: typing ? null : widget.navigation,
      appBar: AppBar(
        titleSpacing: 8,
        toolbarHeight:
            MediaQuery.textScalerOf(context).scale(14) > 18 ? 82 : 62,
        title: InkWell(onTap:()=>_details('مشاور من',[
          title,state,
          if(nextMeeting!=null)'جلسهٔ بعد · ${_meetingTime(nextMeeting)}',
          if(_plan?['title']!=null)'برنامه · ${_plan!['title']}',
        ]),child:Row(children: [
          CircleAvatar(
              radius: 20,
              backgroundColor: c.secondaryContainer,
              foregroundColor: c.onSecondaryContainer,
              child:
                  Icon(_recording ? Icons.mic : Icons.support_agent_rounded)),
          const SizedBox(width: 9),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium),
                if (state != title)
                  Text(state,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: c.secondary),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis)
              ])),
        ])),
        actions: [
          if (_local && !widget.simulation)
            PopupMenuButton<String>(
              tooltip: 'تنظیمات مشاور',
              enabled: !_recording && !_audioBusy,
              itemBuilder: (_) => const [
                PopupMenuItem(
                    value: 'demo', child: Text('آزمایش با دادهٔ ساختگی')),
              ],
              onSelected: (_) =>
                  Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => Directionality(
                    textDirection: TextDirection.rtl,
                    child:
                        AdvisorScreen(simulation: true, onPlan: widget.onPlan)),
              )),
            ),
          if (!_local && _ready && _draft == null && !_recording)
            IconButton(
              onPressed: _busy || _audioBusy || _attachment != null
                  ? null
                  : _importLocalDraft,
              tooltip: 'آوردن پیش‌نویس محلی',
              icon: const Icon(Icons.drafts_outlined),
            ),
          if (!_local)
            IconButton(
              tooltip: 'تازه‌سازی پیام‌ها',
              onPressed: _busy || _refreshing || _recording || _audioBusy
                  ? null
                  : _storageAvailable
                      ? _refresh
                      : _load,
              icon: const Icon(Icons.refresh),
            ),
        ],
      ),
      body: DecoratedBox(
          decoration: BoxDecoration(
              gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                c.surfaceContainerLow,
                Color.alphaBlend(c.secondary.withValues(alpha: .08), c.surface)
              ])),
          child: SafeArea(
              top: false,
              bottom: widget.navigation == null,
              child: LayoutBuilder(builder: (_, box) {
                final compact = typing || box.maxHeight < 400;
                return Column(children: [
                  if (!typing)
                    ConstrainedBox(
                        constraints: BoxConstraints(
                            maxHeight: box.maxHeight * (compact ? .34 : .43)),
                        child: SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(12, 2, 12, 4),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if(!_local && assignmentId!=null)
                                    Padding(padding:const EdgeInsets.symmetric(vertical:4),
                                      child:Wrap(spacing:8,runSpacing:4,children:[
                                        Icon(_offline?Icons.cloud_off_outlined:Icons.cloud_done_outlined,
                                          color:_offline?c.onSurfaceVariant:c.secondary,size:17),
                                        Text(lastSync==null?'هنوز همگام نشده':'آخرین همگام‌سازی · ${_meetingTime(lastSync)}',
                                          style:theme.textTheme.bodySmall),
                                        if(pending>0) Text(fa('$pending پیام در صف'),style:theme.textTheme.bodySmall),
                                      ])),
                                  if(nextMeeting!=null)
                                    InkWell(onTap:_recording || _audioBusy?null:_showMeetings,
                                      child:Padding(padding:const EdgeInsets.symmetric(vertical:6),
                                        child:Text('جلسهٔ بعد · ${_meetingTime(nextMeeting)}',style:theme.textTheme.labelLarge))),
                                  Wrap(spacing:4,runSpacing:2,children:[
                                    if(_plan==null)TextButton.icon(
                                      icon:const Icon(Icons.calendar_today_outlined,size:17),
                                      label:Text(_local&&!widget.simulation?'برنامهٔ شخصی':'برنامهٔ امروز و هفته'),
                                      onPressed:_recording||_audioBusy?null:_openPlan),
                                    if(_local&&!widget.simulation)TextButton(
                                      onPressed:()=>_details('برنامهٔ مشاور',[_requiresAccount]),
                                      child:const Text('برنامهٔ مشاور')),
                                    TextButton(onPressed:_recording||_audioBusy?null:_showMeetings,
                                      child:const Text('جلسات مشاوره')),
                                    TextButton(onPressed:_recording||_audioBusy?null:_showFeedback,
                                      child:const Text('بازخوردهای مشاور')),
                                  ]),
                                  if (_plan
                                      case final Map<String, dynamic> plan)
                                    ListTile(
                                      tileColor:c.secondaryContainer.withValues(alpha:.5),
                                      shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(16)),
                                      contentPadding:const EdgeInsets.symmetric(horizontal:10),
                                      title: Text(plan['title']?.toString() ??
                                          'برنامهٔ مشاور'),
                                      subtitle: Text(plan['received_at'] == null
                                          ? 'جدول هفتگی · در انتظار تأیید دریافت'
                                          : 'جدول هفتگی · دریافت برنامه تأیید شد'),
                                      leading: const WorldMark(World.calendar,
                                          size: 33),
                                      trailing: widget.onPlanDetails==null?const Icon(Icons.chevron_left_rounded):
                                        IconButton(tooltip:'جزئیات و تأیید دریافت برنامه',
                                          icon:const Icon(Icons.fact_check_outlined),
                                          onPressed:_recording || _audioBusy?null:()async{
                                            await widget.onPlanDetails!();
                                            if(mounted)await _refresh();
                                          }),
                                      onTap: _recording || _audioBusy
                                          ? null
                                          : _openPlan,
                                    ),
                                  if(widget.onReport!=null)ListTile(
                                    dense:true,contentPadding:const EdgeInsets.symmetric(horizontal:8),
                                    leading:Icon(Icons.insights_rounded,color:c.secondary),
                                    title:Text(widget.reportSummary??'گزارش عملکرد امروز'),
                                    trailing:const Icon(Icons.edit_note_rounded),
                                    onTap:_busy||_recording||_audioBusy?null:widget.onReport),
                                ]))),
                  if (_busy && !_confirming) const LinearProgressIndicator(),
                  if (_refreshing)
                    const LinearProgressIndicator(
                        semanticsLabel: 'دریافت پیام و برنامه'),
                  Flexible(fit:chat && shown.length>=4?FlexFit.tight:FlexFit.loose,child: LayoutBuilder(builder:(_,space)=>
                      SingleChildScrollView(
                          reverse: chat,
                          keyboardDismissBehavior:
                              ScrollViewKeyboardDismissBehavior.onDrag,
                          padding: const EdgeInsets.symmetric(horizontal:14),
                          child: ConstrainedBox(constraints:BoxConstraints(minWidth:space.maxWidth-28),
                            child:Column(
                              mainAxisAlignment:MainAxisAlignment.start,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (_local && widget.onSignIn != null)
                                  TextButton(
                                      onPressed: widget.onSignIn,
                                      child:
                                          const Text('رفتن به ورود دانش‌آموز')),
                                if (_ready && assignmentId == null && !_local && !_offline)
                                  const Text(
                                    'هنوز مشاوری به حسابت اختصاص داده نشده است. پس از تخصیص، پیام‌ها و برنامه اینجا نمایش داده می‌شوند.',
                                  ),
                                if (messages.isEmpty &&
                                    _ready &&
                                    !_local &&
                                    assignmentId != null)
                                  const Text(
                                      'اولین پیام را برای مشاورت بنویس.'),
                                if (messages.length > _shownMessages)
                                  TextButton(
                                      onPressed: () =>
                                          setState(() => _shownMessages += 15),
                                      child: const Text('پیام‌های قبلی')),
                                if(chat && shown.isNotEmpty)
                                  Padding(padding:const EdgeInsets.symmetric(vertical:12),child:Row(children:[
                                    const Expanded(child:Divider()),Padding(padding:const EdgeInsets.symmetric(horizontal:12),
                                    child:Text('گفت‌وگو · ${fa(messages.length)} پیام',style:theme.textTheme.labelMedium?.copyWith(color:c.onSurfaceVariant))),
                                    const Expanded(child:Divider())
                                  ])),
                                for (final item in shown)
                                  _AdvisorBubble(
                                    item: item,
                                    simulation: widget.simulation,
                                    media: _mediaAction(item),
                                    onRead: !_local &&
                                            item['author'] == 'counselor' &&
                                            item.containsKey('read_at') &&
                                            item['read_at'] == null &&
                                            item['id'] is int
                                        ? () => _markRead(item['id'] as int)
                                        : null,
                                  ),
                                if (queue.isNotEmpty) ...[
                                  ApexSection('در انتظار ارسال',
                                      detail:
                                          '${fa(queue.length)} پیام روی گوشی در صف است.'),
                                  if (!_local)
                                    OutlinedButton.icon(
                                      onPressed: _busy ||
                                              _refreshing ||
                                              _recording ||
                                              _audioBusy
                                          ? null
                                          : _refresh,
                                      icon: const Icon(Icons.sync_rounded),
                                      label:
                                          const Text('تلاش دوباره برای ارسال'),
                                    ),
                                ],
                                for (final item in queue)
                                  ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    title: Text(
                                      item['audio'] == null
                                          ? (item['attachment'] != null
                                              ? 'پیوست'
                                              : item['text'] as String)
                                          : 'گزارش صوتی',
                                    ),
                                    subtitle: Text(
                                      item['assignment_id'] == assignmentId
                                          ? (_offline
                                              ? 'در انتظار اتصال یا تلاش دوباره'
                                              : 'در صف ارسال')
                                          : 'متعلق به تخصیص قبلی مشاور',
                                    ),
                                    leading: item['audio'] == null
                                        ? null
                                        : IconButton(
                                            tooltip: 'پخش پیام در صف',
                                            onPressed: _recording || _audioBusy
                                                ? null
                                                : () => _play(base64Decode(
                                                    item['audio'] as String)),
                                            icon: const Icon(Icons.play_arrow),
                                          ),
                                    trailing: IconButton(
                                      tooltip: 'حذف از صف',
                                      onPressed: _busy || _refreshing
                                          ? null
                                          : () => _discardQueued(
                                              item['event_id'] as String),
                                      icon: const Icon(Icons.delete_outline),
                                    ),
                                  ),
                                if (!_local && _offline)
                                  TextButton(
                                    onPressed:
                                        _refreshing || _recording || _audioBusy
                                            ? null
                                            : _checkConnection,
                                    child: const Text('بررسی اتصال سامانه'),
                                  ),
                                if (_notice != null)
                                  Semantics(
                                      liveRegion: true, child: Text(_notice!)),
                                const SizedBox(height:8),
                              ]))))),
                  if (_ready)
                    ConstrainedBox(
                        constraints: BoxConstraints(
                            maxHeight: box.maxHeight * (typing ? .67 : .46)),
                        child: Material(
                            color: c.surface,
                            elevation: 4,
                            shadowColor: c.shadow.withValues(alpha: .2),
                            borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(22)),
                            child: SingleChildScrollView(
                                reverse: true,
                                padding:
                                    const EdgeInsets.fromLTRB(10, 4, 10, 9),
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (!chat)
                                        const ApexSection('گزارش صوتی محلی'),
                                      if (chat)
                                        ValueListenableBuilder<
                                            TextEditingValue>(
                                          valueListenable: _text,
                                          builder: (context, value, _) =>
                                              SingleChildScrollView(
                                                  scrollDirection:
                                                      Axis.horizontal,
                                                  child: Wrap(
                                                    spacing: 8,
                                                    runSpacing: 4,
                                                    children: [
                                                      if (value.text.isEmpty &&
                                                          savedText != null)
                                                        TextButton(
                                                            onPressed: _busy
                                                                ? null
                                                                : () => _text
                                                                        .text =
                                                                    savedText,
                                                            child: const Text(
                                                                'باز کردن پیش‌نویس')),
                                                      if (!compact &&
                                                          value.text
                                                              .trim()
                                                              .isEmpty)
                                                        for (final (label, text)
                                                            in const [
                                                          (
                                                            'قدم بعدی',
                                                            'برای ادامهٔ مطالعه از کدام قدم شروع کنم؟'
                                                          ),
                                                          (
                                                            'رفع اشکال',
                                                            'در این مبحث گیر کرده‌ام: '
                                                          ),
                                                          (
                                                            'بازخورد برنامه',
                                                            'برای اجرای برنامه این هفته، به راهنمایی دربارهٔ این مورد نیاز دارم: '
                                                          ),
                                                        ])
                                                          ActionChip(
                                                            label: Text(label),
                                                            onPressed: _busy
                                                                ? null
                                                                : () {
                                                                    _text.value =
                                                                        TextEditingValue(
                                                                      text:
                                                                          text,
                                                                      selection:
                                                                          TextSelection.collapsed(
                                                                              offset: text.length),
                                                                    );
                                                                  },
                                                          ),
                                                      if (assignmentId is int &&
                                                          value.text
                                                              .trim()
                                                              .isNotEmpty &&
                                                          value.text.trim() !=
                                                              savedText)
                                                        TextButton.icon(
                                                          onPressed: _busy ||
                                                                  !_storageAvailable
                                                              ? null
                                                              : () => _saveTextDraft(
                                                                  assignmentId),
                                                          icon: const Icon(Icons
                                                              .save_outlined),
                                                          label: const Text(
                                                              'ذخیرهٔ پیش‌نویس'),
                                                        ),
                                                    ],
                                                  )),
                                        ),
                                      if (_draft != null ||
                                          _attachmentName != null)
                                        Wrap(spacing: 6, children: [
                                          if (_draft
                                              case final Uint8List audio) ...[
                                            TextButton(
                                              onPressed: _busy || _audioBusy
                                                  ? null
                                                  : _startRecording,
                                              child: const Text('ضبط مجدد'),
                                            ),
                                            OutlinedButton.icon(
                                              onPressed: _busy || _audioBusy
                                                  ? null
                                                  : _playing
                                                      ? _stopPreview
                                                      : () => _play(audio),
                                              icon:
                                                  const Icon(Icons.play_arrow),
                                              label: Text(_playing
                                                  ? 'توقف پخش'
                                                  : 'پیش‌نمایش'),
                                            ),
                                            TextButton(
                                              onPressed: _busy || _audioBusy
                                                  ? null
                                                  : _deleteDraft,
                                              child: const Text('حذف ضبط'),
                                            ),
                                          ],
                                          if (_attachmentName
                                              case final String name)
                                            InputChip(
                                              label: Text(
                                                name,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                              onDeleted: _busy
                                                  ? null
                                                  : () => setState(() {
                                                        _attachment = null;
                                                        _attachmentName = null;
                                                      }),
                                            ),
                                        ]),
                                      Row(children: [
                                        if (!chat && _draft == null)
                                          Expanded(
                                              child: Tooltip(
                                                message: _recording ? 'پایان ضبط' : 'ضبط صدا، تا ۳ دقیقه',
                                                excludeFromSemantics: true,
                                                child: FilledButton.tonalIcon(
                                                  onPressed: _audioBusy || _busy
                                                      ? null
                                                      : _recording
                                                          ? _stopRecording
                                                          : _startRecording,
                                                  icon: Icon(_recording
                                                      ? Icons
                                                          .stop_circle_outlined
                                                      : Icons.mic_none),
                                                  label: Text(_recording
                                                      ? 'پایان ضبط'
                                                      : 'ضبط صدا، تا ۳ دقیقه')))),
                                        if (chat) ...[
                                          if (_draft == null &&
                                              _attachment == null)
                                            IconButton.filledTonal(
                                                tooltip: _recording
                                                    ? 'پایان ضبط'
                                                    : 'ضبط صدا، تا ۳ دقیقه',
                                                onPressed: _audioBusy || _busy
                                                    ? null
                                                    : _recording
                                                        ? _stopRecording
                                                        : _startRecording,
                                                icon: Icon(
                                                    _recording
                                                        ? Icons
                                                            .stop_circle_outlined
                                                        : Icons.mic_none,
                                                    semanticLabel:'گزارش صوتی',
                                                    color: _recording
                                                        ? c.error
                                                        : c.secondary)),
                                          Expanded(
                                              child: TextField(
                                                  controller: _text,
                                                  enabled: !_busy,
                                                  minLines: 1,
                                                  maxLines: compact ? 2 : 4,
                                                  maxLength: 1000,
                                                  keyboardType:
                                                      TextInputType.multiline,
                                                  decoration: InputDecoration(
                                                      counterText: '',
                                                      hintText: _recording
                                                          ? 'در حال ضبط…'
                                                          : 'پیامت را بنویس',
                                                      suffixIcon: !_local &&
                                                              _draft == null &&
                                                              !_recording
                                                          ? IconButton(
                                                              tooltip:
                                                                  'تصویر یا PDF',
                                                              icon: const Icon(Icons
                                                                  .attach_file_rounded),
                                                              onPressed: _busy ||
                                                                      _audioBusy
                                                                  ? null
                                                                  : _pickAttachment)
                                                          : null))),
                                          IconButton.filled(
                                              tooltip: widget.simulation
                                                  ? 'ارسال آزمایشی'
                                                  : 'ارسال به مشاور',
                                              icon: const Icon(
                                                  Icons.send_rounded),
                                              onPressed: _busy ||
                                                      _audioBusy ||
                                                      _recording
                                                  ? null
                                                  : _enqueue)
                                        ]
                                      ]),
                                      if (!chat)
                                        TextButton(
                                            onPressed: _busy ||
                                                    _audioBusy ||
                                                    _recording
                                                ? null
                                                : _enqueue,
                                            child: const Text(
                                                'شرایط ارسال به مشاور')),
                                    ])))),
                ]);
              }))),
    );
  }
}

class _AdvisorBubble extends StatelessWidget {
  const _AdvisorBubble(
      {required this.item,
      required this.onRead,
      required this.media,
      required this.simulation});
  final Map<String, dynamic> item;
  final Widget? media;
  final bool simulation;
  final VoidCallback? onRead;

  String? _stamp() {
    final raw = item['created_at']?.toString();
    if (raw == null) return null;
    final instant = DateTime.tryParse(raw);
    if (instant == null) return null;
    // SQLite CURRENT_TIMESTAMP is UTC without an explicit zone.
    final date =
        (!instant.isUtc ? DateTime.tryParse('${raw}Z') : instant)?.toLocal();
    if (date == null) return null;
    final day = Jalali.fromDateTime(date);
    final time = fa(
        '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}');
    return DateUtils.isSameDay(date, DateTime.now())
        ? time
        : '${fa(day.day)} ${day.formatter.mN} · $time';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final outgoing = item['author'] == 'student';
    final read = item['read_at'] != null;
    final stamp = _stamp();
    final foreground = outgoing ? c.onPrimary : c.onSurface;
    final shape = BorderRadiusDirectional.only(
        topStart: const Radius.circular(19),
        topEnd: const Radius.circular(19),
        bottomStart: Radius.circular(outgoing ? 4 : 19),
        bottomEnd: Radius.circular(outgoing ? 19 : 4));
    return Align(
        alignment: outgoing
            ? AlignmentDirectional.centerStart
            : AlignmentDirectional.centerEnd,
        child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: ConstrainedBox(
                constraints: BoxConstraints(
                    maxWidth: MediaQuery.sizeOf(context).width * .81),
                child: Material(
                    color: outgoing ? c.primary : c.surface,
                    shape: RoundedRectangleBorder(borderRadius: shape),
                    elevation: 1,
                    shadowColor: c.shadow.withValues(alpha: .14),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                        onTap: onRead,
                        child: Padding(
                            padding: const EdgeInsets.fromLTRB(15, 14, 15, 11),
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                      item['text'] == ''
                                          ? (item['attachment_type'] != null
                                              ? 'پیوست'
                                              : 'گزارش صوتی ارسال‌شده')
                                          : item['text'] as String,
                                      style: theme.textTheme.bodyLarge
                                          ?.copyWith(color: foreground)),
                                  if (media != null)
                                    IconTheme(
                                        data: IconThemeData(color: foreground),
                                        child: media!),
                                  const SizedBox(height: 4),
                                  DefaultTextStyle(
                                      style: theme.textTheme.labelSmall!
                                          .copyWith(
                                              color: foreground.withValues(
                                                  alpha: .88)),
                                      child: Wrap(
                                          spacing: 5,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          children: [
                                            if (stamp != null)
                                              Text(stamp,
                                                  textDirection:
                                                      TextDirection.ltr),
                                            if (outgoing)
                                              Icon(
                                                  read
                                                      ? Icons.done_all_rounded
                                                      : Icons.done_rounded,
                                                  size: 16,
                                                  color: foreground),
                                            if (read)
                                              const Text('خوانده شد')
                                            else if (onRead != null)
                                              Text('برای تأیید خواندن لمس کن',
                                                  style: TextStyle(
                                                      color: c.secondary))
                                            else if (outgoing)
                                              Text(simulation
                                                  ? 'شما · نمونه'
                                                  : 'شما · ثبت در سامانه')
                                            else
                                              const Text('پاسخ مشاور'),
                                          ]))
                                ])))))));
  }
}

Future<void> showAdvisorFeedback(BuildContext context,
  Future<List<Map<String,dynamic>>> feedback,
  {String title = 'بازخوردهای مشاور',String empty='هنوز بازخوردی ثبت نشده است.'}) async {
    await showModalBottomSheet<void>(
      useSafeArea:true,
      context: context,
      showDragHandle: true,
      builder: (context) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
            child: ListView(
          shrinkWrap:true,
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
          children: [
            Text(title,
                style: Theme.of(context).textTheme.titleLarge),
            FutureBuilder<List<Map<String, dynamic>>>(
              future: feedback,
              builder: (context, snapshot) {
                if (snapshot.hasError)
                  return const Text(
                      'دریافت بازخورد ممکن نشد. اتصال را بررسی کن.');
                if (!snapshot.hasData) return const LinearProgressIndicator();
                if (snapshot.data!.isEmpty)
                  return Text(empty);
                return Column(children: [
                  for (final item in snapshot.data!)
                    ListTile(
                      title: Text(item['subject'] as String),
                      subtitle: Text(item['message'] as String),
                    ),
                ]);
              },
            ),
          ],
        )),
      ),
    );
  }
