import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:taranom_hamdeli/services/encrypted_backup.dart';

void main() {
  test('reads a backup delivered in several chunks without changing bytes', () async {
    final stream = Stream.fromIterable([[1, 2], <int>[], [3, 4]]);
    expect(await EncryptedBackup.readEnvelope(stream), [1, 2, 3, 4]);
  });

  test('rejects oversized streamed imports before reading further', () async {
    Stream<List<int>> oversized() async* {
      yield Uint8List(EncryptedBackup.maxEnvelopeBytes);
      yield [1];
      fail('Unexpected read beyond the limit');
    }

    await expectLater(EncryptedBackup.readEnvelope(oversized()), throwsFormatException);
  });
}
