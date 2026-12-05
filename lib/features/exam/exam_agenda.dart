import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import 'exam_presentation.dart';

class ExamAgenda extends StatefulWidget {
  const ExamAgenda({super.key, required this.rows});
  final List<Map> rows;

  @override
  State<ExamAgenda> createState() => _ExamAgendaState();
}

class _ExamAgendaState extends State<ExamAgenda> {
  bool _pastExpanded = true;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final events = widget.rows.map(ExamEvent.new).toList()
      ..sort((a, b) {
        if (a.start == null) return b.start == null ? 0 : 1;
        if (b.start == null) return -1;
        return a.start!.compareTo(b.start!);
      });
    final groups = {for (final stage in ExamStage.values) stage: <ExamEvent>[]};
    for (final event in events) {
      groups[event.stageAt(now)]!.add(event);
    }
    final upcoming = events
        .where((event) => event.start?.isAfter(now) ?? false)
        .firstOrNull;
    final ended = groups[ExamStage.ended]!;
    return CustomScrollView(
      key: const PageStorageKey('exam-times'),
      slivers: [
        if (upcoming != null)
          SliverToBoxAdapter(
            child: _ExamHighlight(event: upcoming, now: now),
          ),
        for (final (stage, label) in [
          (ExamStage.soon, '即将开考'),
          (ExamStage.pending, '待考'),
        ])
          if (groups[stage]!.isNotEmpty) ...[
            SliverToBoxAdapter(
              child: _heading(context, '$label · ${groups[stage]!.length}'),
            ),
            SliverList.builder(
              itemCount: groups[stage]!.length,
              itemBuilder: (_, index) =>
                  _ExamEntry(event: groups[stage]![index], awaiting: true),
            ),
          ],
        if (ended.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: ListTile(
              title: Text('已结束 · ${ended.length}'),
              trailing: Icon(
                _pastExpanded ? Icons.expand_less : Icons.expand_more,
              ),
              onTap: () => setState(() => _pastExpanded = !_pastExpanded),
            ),
          ),
          if (_pastExpanded)
            SliverList.builder(
              itemCount: ended.length,
              itemBuilder: (_, index) =>
                  _ExamEntry(event: ended[ended.length - 1 - index]),
            ),
        ],
      ],
    );
  }

  Widget _heading(BuildContext context, String label) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
    child: Text(label, style: Theme.of(context).textTheme.titleSmall),
  );
}

typedef _ExamTone = ({Color background, Color foreground, Color outline});

_ExamTone _examTone(Brightness brightness, {required bool highlight}) =>
    switch ((brightness, highlight)) {
      (Brightness.light, true) => (
        background: const Color(0xfff5e1e2),
        foreground: const Color(0xff652d35),
        outline: const Color(0xffdcb8bc),
      ),
      (Brightness.dark, true) => (
        background: const Color(0xff482b33),
        foreground: const Color(0xfff5d4d8),
        outline: const Color(0xff75424d),
      ),
      (Brightness.light, false) => (
        background: const Color(0xfff6edce),
        foreground: const Color(0xff574519),
        outline: const Color(0xffdac990),
      ),
      (Brightness.dark, false) => (
        background: const Color(0xff403623),
        foreground: const Color(0xfff2e4ba),
        outline: const Color(0xff706044),
      ),
    };

ShapeBorder _examCardShape(Color outline) => RoundedRectangleBorder(
  borderRadius: BorderRadius.circular(CampusColors.cardRadius),
  side: BorderSide(color: outline),
);

class _ExamHighlight extends StatelessWidget {
  const _ExamHighlight({required this.event, required this.now});
  final ExamEvent event;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tone = _examTone(theme.brightness, highlight: true);
    final details = [
      if (event.room.isNotEmpty) event.room,
      if (event.seat.isNotEmpty) '座位 ${event.seat}',
    ];
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 4),
      color: tone.background,
      shape: _examCardShape(tone.outline),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: DefaultTextStyle.merge(
          style: TextStyle(
            color: tone.foreground,
            fontSize: 15,
            fontWeight: FontWeight.w600,
            height: 1.35,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '最近一场考试',
                style: theme.textTheme.titleLarge?.copyWith(
                  color: tone.foreground,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              _detailLine(
                Icons.menu_book_outlined,
                tone.foreground,
                event.name,
              ),
              const SizedBox(height: 6),
              _detailLine(
                Icons.schedule_outlined,
                tone.foreground,
                event.scheduleLabel(now),
              ),
              if (details.isNotEmpty) ...[
                const SizedBox(height: 6),
                _detailLine(
                  event.room.isEmpty
                      ? Icons.event_seat_outlined
                      : Icons.location_on_outlined,
                  tone.foreground,
                  details.join(' · '),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _detailLine(IconData icon, Color color, String text) => Row(
    children: [
      Icon(icon, size: 17, color: color),
      const SizedBox(width: 8),
      Expanded(child: Text(text)),
    ],
  );
}

class _ExamEntry extends StatelessWidget {
  const _ExamEntry({required this.event, this.awaiting = false});
  final ExamEvent event;
  final bool awaiting;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final tone = awaiting
        ? _examTone(colors.brightness, highlight: false)
        : null;
    String value(String key) =>
        event.value(key).isEmpty ? '—' : event.value(key);
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 6),
      color: tone?.background ?? colors.surfaceContainerHighest,
      shape: tone == null ? null : _examCardShape(tone.outline),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: DefaultTextStyle.merge(
          style: TextStyle(color: tone?.foreground ?? colors.onSurface),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value('kc_mc'),
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                value('kssj'),
                style: TextStyle(
                  color: tone?.foreground ?? colors.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text('地点：${value('js_mc')}'),
              if (event.seat.isNotEmpty) Text('座位：${event.seat}'),
              Text('${value('ks_mc')} · ${value('xnxq01id')}'),
              Text(
                '第${value('kszc')}周 · 星期${value('ksxq')} · 第${value('ksjc')}节',
                style: TextStyle(
                  color: tone?.foreground ?? colors.onSurfaceVariant,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
