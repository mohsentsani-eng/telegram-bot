import 'package:flutter/cupertino.dart' show CupertinoPicker;
import 'package:flutter/material.dart';
import '../theme/apex_components.dart';
import '../theme/day_timeline.dart' show clockLabel;

/// Keep only the start and duration in storage. The displayed end is derived.
class LessonTime extends StatelessWidget {
  const LessonTime(
      {super.key,
      required this.start,
      required this.minutes,
      required this.onChanged});
  final int? start;
  final int minutes;
  final void Function(int?, int)? onChanged;
  bool get valid => minutes > 0 && minutes <= 600;

  Future<void> pick(BuildContext context, bool ending) async {
    FocusScope.of(context).unfocus();
    final now = TimeOfDay.now();
    final base = start ?? now.hour * 60 + now.minute;
    final length = valid ? minutes : 45;
    final initial = (base + (ending ? length : 0)) % 1440;
    final value = await showModalBottomSheet<int>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        builder: (_) =>
            _ClockSheet(initial: initial, ending: ending, start: start));
    if (value == null || !context.mounted) return;
    if (ending) {
      final first = start ?? (value - length) % 1440;
      onChanged!(first, (value - first) % 1440);
    } else {
      final remaining = (base + length - value) % 1440;
      onChanged!(
          value,
          start != null && valid && remaining > 0 && remaining <= 600
              ? remaining
              : length);
    }
  }

  @override
  Widget build(BuildContext context) {
    final until = start == null || !valid ? null : start! + minutes;
    Widget button(String title, int? value, bool ending) => Expanded(
        child: OutlinedButton(
            key: ValueKey(title),
            style: OutlinedButton.styleFrom(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 6)),
            onPressed: onChanged == null ? null : () => pick(context, ending),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(title, style: Theme.of(context).textTheme.labelMedium),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                const Icon(Icons.access_time_rounded, size: 17),
                const SizedBox(width: 4),
                Flexible(
                    child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(value == null ? '––:––' : clockLabel(value),
                            textDirection: TextDirection.ltr,
                            style: Theme.of(context).textTheme.titleMedium))),
              ]),
            ])));
    return Column(children: [
      Row(children: [
        button('شروع', start, false),
        const SizedBox(width: 8),
        button('پایان', until, true),
        if (start != null && onChanged != null)
          IconButton(
              tooltip: 'حذف ساعت',
              icon: const Icon(Icons.close),
              onPressed: () => onChanged!(null, minutes)),
      ]),
      if (until != null && until >= 1440) const Text('پایان در روز بعد'),
      if (start != null && !valid)
        Text('مدت باید بین ۱ تا ۶۰۰ دقیقه باشد.',
            style: TextStyle(color: Theme.of(context).colorScheme.error)),
      const SizedBox(height: 10),
    ]);
  }
}

class _ClockSheet extends StatefulWidget {
  const _ClockSheet(
      {required this.initial, required this.ending, required this.start});
  final int? start;
  final int initial;
  final bool ending;
  @override
  State<_ClockSheet> createState() => _ClockSheetState();
}

class _ClockSheetState extends State<_ClockSheet> {
  bool invalid = false;
  late final hour =
      FixedExtentScrollController(initialItem: widget.initial ~/ 60);
  late final minute =
      FixedExtentScrollController(initialItem: widget.initial % 60);

  void confirm() {
    final value = hour.selectedItem * 60 + minute.selectedItem;
    if (widget.ending && widget.start != null) {
      final length = (value - widget.start!) % 1440;
      if (length == 0 || length > 600) {
        setState(() => invalid = true);
        return;
      }
    }
    Navigator.pop(context, value);
  }

  @override
  void dispose() {
    hour.dispose();
    minute.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget wheel(
            String label, FixedExtentScrollController controller, int count) =>
        Expanded(
            child: Column(children: [
          Text(label, style: theme.textTheme.labelLarge),
          Expanded(
              child: CupertinoPicker(
                  key: ValueKey('clock-$label'),
                  scrollController: controller,
                  itemExtent: 48,
                  diameterRatio: 1.55,
                  onSelectedItemChanged: (_) {
                    if (invalid) setState(() => invalid = false);
                  },
                  children: List.generate(
                      count,
                      (n) => Center(
                          child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(fa(n.toString().padLeft(2, '0')),
                                  style: theme.textTheme.headlineSmall)))))),
        ]));
    return SafeArea(
        child: Directionality(
            textDirection: TextDirection.rtl,
            child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(widget.ending ? 'ساعت پایان' : 'ساعت شروع',
                          style: theme.textTheme.titleMedium)),
                  Flexible(
                      child: SizedBox(
                          height: 252,
                          child: Directionality(
                              textDirection: TextDirection.ltr,
                              child: Row(children: [
                                wheel('ساعت', hour, 24),
                                const Text('∶'),
                                wheel('دقیقه', minute, 60)
                              ])))),
                  if (invalid)
                    Text('پایان را ۱ تا ۶۰۰ دقیقه بعد از شروع انتخاب کن.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall
                            ?.copyWith(color: theme.colorScheme.error)),
                  Padding(
                      padding: const EdgeInsets.all(8),
                      child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            Flexible(
                                flex: 2,
                                child: FilledButton(
                                    onPressed: confirm,
                                    child: const FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text('تأیید ساعت')))),
                            Flexible(
                                child: TextButton(
                                    onPressed: () => Navigator.pop(context),
                                    child: const FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text('لغو')))),
                          ])),
                ]))));
  }
}
