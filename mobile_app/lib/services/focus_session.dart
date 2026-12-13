import 'dart:convert';

class FocusSession {
  const FocusSession(
      {required this.total,
      required this.paused,
      this.endsAt,
      this.subject,
      this.ref,
      this.day});

  factory FocusSession.start(int minutes, DateTime now,
          {String? subject, String? ref, String? day}) =>
      FocusSession(
        subject: subject,
        ref: ref,
        day: day,
        total: minutes * 60,
        paused: minutes * 60,
        endsAt: now.add(Duration(minutes: minutes)),
      );

  factory FocusSession.decode(String raw) {
    final data = jsonDecode(raw) as Map<String, dynamic>;
    final total = data['total'] as int;
    final paused = data['paused'] as int;
    if (total <= 0 || paused < 0 || paused > total) {
      throw const FormatException('Invalid focus session');
    }
    return FocusSession(
      subject: data['subject'] as String?,
      ref: data['ref'] as String?,
      day: data['day'] as String?,
      total: total,
      paused: paused,
      endsAt: data['endsAt'] == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(
              data['endsAt'] as int,
              isUtc: true,
            ),
    );
  }

  final String? subject, ref, day;
  FocusSession withSubject(String value) => FocusSession(
      subject: value,
      ref: value == subject ? ref : null,
      day: value == subject ? day : null,
      total: total,
      paused: paused,
      endsAt: endsAt);
  final int total;
  final int paused;
  final DateTime? endsAt;

  int remaining(DateTime now) {
    final deadline = endsAt;
    if (deadline == null) return paused;
    return ((deadline.difference(now).inMilliseconds + 999) ~/ 1000)
        .clamp(0, total)
        .toInt();
  }

  int elapsedMinutes(DateTime now) => (total - remaining(now)) ~/ 60;

  FocusSession pause(DateTime now) => FocusSession(
      subject: subject,
      ref: ref,
      day: day,
      total: total,
      paused: remaining(now));

  FocusSession resume(DateTime now) => FocusSession(
        total: total,
        paused: paused,
        subject: subject,
        ref: ref,
        day: day,
        endsAt: now.add(Duration(seconds: paused)),
      );

  String encode() => jsonEncode({
        if (subject != null) 'subject': subject,
        if (ref != null) 'ref': ref,
        if (day != null) 'day': day,
        'total': total,
        'paused': paused,
        'endsAt': endsAt?.millisecondsSinceEpoch,
      });
}
