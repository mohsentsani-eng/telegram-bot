import 'package:flutter/material.dart';
import '../services/live_plan.dart';
import '../theme/apex_components.dart';

class ReportTaskPicker extends StatelessWidget {
  const ReportTaskPicker(
      {super.key,
      required this.rows,
      required this.selected,
      required this.onChanged});
  final List<LiveRow> rows;
  final LiveRow? selected;
  final ValueChanged<LiveRow?> onChanged;

  String _caption(LiveRow r) {
    final t = r.start;
    final time = t == null
        ? ''
        : '${fa(t ~/ 60)}:${fa((t % 60).toString().padLeft(2, '0'))} · ';
    return '${r.source} · $time${r.title}';
  }

  Future<void> _open(BuildContext context) async {
    FocusScope.of(context).unfocus();
    final index = await showModalBottomSheet<int>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (ctx) => Directionality(
            textDirection: TextDirection.rtl,
            child: SafeArea(
                top: false,
                child: FractionallySizedBox(
                    heightFactor: .84,
                    child: Column(children: [
                      ListTile(
                          title: const Text('تکلیف مربوط به این مطالعه'),
                          trailing:
                              CloseButton(onPressed: () => Navigator.pop(ctx))),
                      Expanded(
                          child: Scrollbar(
                              child: ListView.builder(
                                  itemCount: rows.length + 1,
                                  itemBuilder: (_, i) {
                                    final row = i == 0 ? null : rows[i - 1];
                                    final chosen = row?.ref == selected?.ref;
                                    return ListTile(
                                        selected: chosen,
                                        trailing: chosen
                                            ? const Icon(Icons.check_circle)
                                            : null,
                                        title: Text(row == null
                                            ? 'مطالعهٔ آزاد'
                                            : _caption(row)),
                                        subtitle: row == null
                                            ? null
                                            : Text(
                                                '${row.status} · ${fa(row.studied)} از ${fa(row.minutes)} دقیقه'),
                                        onTap: () => Navigator.pop(ctx, i));
                                  })))
                    ])))));
    if (index != null && context.mounted)
      onChanged(index == 0 ? null : rows[index - 1]);
  }

  @override
  Widget build(BuildContext context) => rows.isEmpty
      ? const SizedBox.shrink()
      : ListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('اتصال گزارش به تکلیف برنامه'),
          subtitle: Text(selected == null
              ? 'مطالعهٔ آزاد یا انتخاب تکلیف'
              : _caption(selected!)),
          trailing: const Icon(Icons.expand_more),
          onTap: () => _open(context));
}
