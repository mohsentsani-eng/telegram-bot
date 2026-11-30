import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

const voiceSampleRate = 16000;
const voiceSeconds = 180;
const maxAdvisorAudioBytes = 640044;
const maxVoicePcmBytes = 20 * voiceSampleRate * 2;

Uint8List advisorWave(Uint8List pcm) {
  if (pcm.isEmpty || pcm.length.isOdd || pcm.length > maxVoicePcmBytes) {
    throw ArgumentError('Invalid PCM length');
  }
  final wave = Uint8List(44 + pcm.length);
  final header = ByteData.sublistView(wave);
  wave.setAll(0, ascii.encode('RIFF'));
  header.setUint32(4, wave.length - 8, Endian.little);
  wave.setAll(8, ascii.encode('WAVEfmt '));
  header.setUint32(16, 16, Endian.little);
  header.setUint16(20, 1, Endian.little);
  header.setUint16(22, 1, Endian.little);
  header.setUint32(24, voiceSampleRate, Endian.little);
  header.setUint32(28, voiceSampleRate * 2, Endian.little);
  header.setUint16(32, 2, Endian.little);
  header.setUint16(34, 16, Endian.little);
  wave.setAll(36, ascii.encode('data'));
  header.setUint32(40, pcm.length, Endian.little);
  wave.setAll(44, pcm);
  return wave;
}

class AdvisorInbox {
  AdvisorInbox(String scope) : _key = 'apex_advisor_inbox_v1_$scope';

  static const _storage = FlutterSecureStorage();
  final String _key;

  Future<Map<String, dynamic>> load() async {
    final raw = await _storage.read(key: _key);
    return raw == null ? {} : jsonDecode(raw) as Map<String, dynamic>;
  }

  Future<void> save(Map<String, dynamic> data) =>
      _storage.write(key: _key, value: jsonEncode(data));

  static Map<String, dynamic> draft(
    int assignmentId,
    String text,
    Uint8List? wave, {
    Uint8List? attachment,
  }) {
    final random = Random.secure();
    return {
      'assignment_id': assignmentId,
      'event_id': List.generate(
        16,
        (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
      ).join(),
      'text': text,
      if (wave != null) 'audio': base64Encode(wave),
      if (attachment != null) 'attachment': base64Encode(attachment),
    };
  }
}

String advisorAudioMime(Uint8List bytes) =>
    bytes.length > 1 && bytes[0] == 0xff && (bytes[1] & 0xf6) == 0xf0
    ? 'audio/aac'
    : 'audio/wav';
