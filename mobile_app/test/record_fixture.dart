import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:record_platform_interface/record_platform_interface.dart';
import 'package:taranom_hamdeli/services/advisor_inbox.dart';

class RecorderFixture extends RecordPlatform {
  late StreamController<Uint8List> samples;

  @override
  Future<void> create(String recorderId) async {}

  @override
  Future<bool> hasPermission(String recorderId, {bool request = true}) async =>
      true;

  @override
  Stream<RecordState> onStateChanged(String recorderId) => const Stream.empty();

  @override
  Future<Stream<Uint8List>> startStream(
    String recorderId,
    RecordConfig config,
  ) async {
    expectSync(config.sampleRate, voiceSampleRate);
    expectSync(config.encoder, AudioEncoder.aacLc);
    expectSync(config.bitRate, 24000);
    samples = StreamController<Uint8List>.broadcast();
    return samples.stream;
  }

  @override
  Future<String?> stop(String recorderId) async {
    unawaited(samples.close());
    return null;
  }

  @override
  Future<void> dispose(String recorderId) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
