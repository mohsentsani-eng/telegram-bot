import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum ApexStyle {
  energetic('پرانرژی', 'رنگ‌های آبی آسمانی و نارنجی ملایم'),
  calm('آرامش‌بخش', 'فیروزه‌ای ملایم و حرکت کمتر'),
  minimal('مینیمال', 'سطح‌های ساده و حرکت کمتر');

  const ApexStyle(this.label, this.detail);

  final String label, detail;
}

enum ApexGuide {
  ava('آوا'),
  arman('آرمان'),
  hidden('بدون شخصیت');

  const ApexGuide(this.label);

  final String label;
}

typedef Appearance = ({ApexStyle style, ApexGuide guide});

class ScopedAppearance extends ThemeExtension<ScopedAppearance> {
  const ScopedAppearance(this.settings);
  final ValueNotifier<Appearance> settings;

  static ValueNotifier<Appearance> of(BuildContext context) =>
      Theme.of(context).extension<ScopedAppearance>()?.settings ?? ApexAppearance.current;

  @override
  ScopedAppearance copyWith({ValueNotifier<Appearance>? settings}) =>
      ScopedAppearance(settings ?? this.settings);

  @override
  ScopedAppearance lerp(ScopedAppearance? other, double t) => t < .5 ? this : other ?? this;
}

abstract final class ApexAppearance {
  static const _key = 'apex360_appearance_v1';
  static final current = ValueNotifier<Appearance>(
    (style: ApexStyle.energetic, guide: ApexGuide.ava),
  );
  static bool _changed = false;
  static Future<void> _writes = Future.value();

  static void restore(SharedPreferences prefs) {
    final value = prefs.getStringList(_key);
    if (value == null || value.length != 2 || _changed) return;
    current.value = (
      style: ApexStyle.values.firstWhere(
        (style) => style.name == value.first,
        orElse: () => ApexStyle.energetic,
      ),
      guide: ApexGuide.values.firstWhere(
        (guide) => guide.name == value.last,
        orElse: () => ApexGuide.ava,
      ),
    );
  }

  static Future<bool> select(Appearance appearance) async {
    _changed = true;
    current.value = appearance;
    var saved = false;
    _writes = _writes.then((_) async {
      try {
        final prefs = await SharedPreferences.getInstance();
        saved = await prefs.setStringList(
          _key,
          [appearance.style.name, appearance.guide.name],
        );
      } on Exception {
        saved = false;
      }
    });
    await _writes;
    return saved;
  }
}
