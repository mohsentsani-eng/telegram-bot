import 'dart:convert';
import 'dart:io';
import 'package:cryptography/cryptography.dart';
import 'package:http/io_client.dart';

/// The administrator compares a separate fingerprint in person. The file
/// contains no credentials. Check it before making even an anonymous request.
class CenterPairing {
  const CenterPairing._(this.origin, this.id, this.certificate);
  final String origin;
  final String id;
  final String? certificate;

  static Future<CenterPairing> verify(List<int> raw, String confirmation) async {
    if (raw.isEmpty || raw.length > 8192) throw const FormatException();
    final digest = await Sha256().hash(raw);
    final expected = digest.bytes.take(8)
        .map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    if (confirmation.replaceAll(' ', '').toLowerCase() != expected) {
      throw StateError('کد با فایل تطبیق ندارد. از مدیر مرکز کمک بگیر.');
    }
    return restore(utf8.decode(raw));
  }

  static CenterPairing restore(String raw) {
    final card = jsonDecode(raw);
    if (card is! Map || card['version'] != 1 || card['origin'] is! String ||
        card['center'] is! String || raw.length > 8192) {
      throw const FormatException();
    }
    final origin = card['origin'] as String;
    final id = card['center'] as String;
    final uri = Uri.parse(origin);
    final pem = card['certificate'];
    if (uri.scheme != 'https' || uri.host.isEmpty || origin != uri.origin ||
        uri.userInfo.isNotEmpty || !uri.host.contains('.') ||
        !RegExp(r'^[a-z0-9.-]+$').hasMatch(uri.host) ||
        uri.host.endsWith('.up.railway.app') && uri.host.contains('staging') ||
        !RegExp(r'^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$').hasMatch(id) ||
        pem != null && (pem is! String ||
          !RegExp(r'^-----BEGIN CERTIFICATE-----[a-zA-Z0-9+/=\r\n]+-----END CERTIFICATE-----$').hasMatch(pem))) {
      throw const FormatException();
    }
    return CenterPairing._(origin, id, pem as String?);
  }

  IOClient client() {
    final pem = certificate;
    final context = pem == null ? SecurityContext.defaultContext
        : (SecurityContext(withTrustedRoots: false)
           ..setTrustedCertificatesBytes(ascii.encode(pem)));
    return IOClient(HttpClient(context: context)
      ..connectionTimeout = const Duration(seconds: 8)
      ..idleTimeout = const Duration(seconds: 3));
  }
}
