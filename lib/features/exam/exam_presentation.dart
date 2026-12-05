enum ExamStage { soon, pending, ended }

class ExamEvent {
  ExamEvent(this.row) {
    final time = _timePattern.firstMatch(value('kssj'));
    if (time == null) return;
    int part(int index) => int.parse(time[index]!);
    final day = DateTime.utc(part(1), part(2), part(3));
    if (day.month != part(2) ||
        day.day != part(3) ||
        part(4) > 23 ||
        part(5) > 59) {
      return;
    }
    start = day.add(Duration(hours: part(4) - 8, minutes: part(5)));
    if (time[6] == null || part(6) > 23 || part(7) > 59) return;
    final finish = day.add(Duration(hours: part(6) - 8, minutes: part(7)));
    end = finish.isBefore(start!)
        ? finish.add(const Duration(days: 1))
        : finish;
  }

  static final _timePattern = RegExp(
    r'(\d{4})[-/.年](\d{1,2})[-/.月](\d{1,2})日?\s*[ T]?\s*(\d{1,2}):(\d{2})(?:\s*[-–—~至]\s*(\d{1,2}):(\d{2}))?',
  );
  final Map row;
  DateTime? start;
  DateTime? end;

  String value(String key) => '${row[key] ?? ''}'.trim();
  String get name => value('kc_mc');
  String get room => value('js_mc');
  String get seat => [
    'zwh',
    'zwbh',
    'kzzwh',
    'seatNumber',
    '座位号',
  ].map(value).firstWhere((seat) => seat.isNotEmpty, orElse: () => '');

  String scheduleLabel(DateTime now) {
    final begins = start;
    if (begins == null) return '时间待定';
    const campusOffset = Duration(hours: 8);
    final campusStart = begins.toUtc().add(campusOffset);
    final campusNow = now.toUtc().add(campusOffset);
    DateTime monday(DateTime day) =>
        DateTime.utc(day.year, day.month, day.day - day.weekday + 1);
    final weeks = monday(campusStart).difference(monday(campusNow)).inDays ~/ 7;
    final prefix = switch (weeks) {
      0 => '这周',
      1 => '下周',
      2 => '下下周',
      > 2 => '$weeks周后 · 周',
      _ => '${campusStart.month}月${campusStart.day}日 · 周',
    };
    const weekdays = ['一', '二', '三', '四', '五', '六', '日'];
    String clock(DateTime time) =>
        '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
    final beginsAt =
        '$prefix${weekdays[campusStart.weekday - 1]} ${clock(campusStart)}';
    final finish = end?.toUtc().add(campusOffset);
    if (finish == null) return beginsAt;
    return '$beginsAt–${finish.day == campusStart.day ? '' : '次日 '}${clock(finish)}';
  }

  ExamStage stageAt(DateTime now) {
    final begins = start;
    if (begins == null) return ExamStage.pending;
    final finishes = end ?? begins.add(const Duration(hours: 2));
    if (!now.isBefore(finishes)) return ExamStage.ended;
    return begins.difference(now) <= const Duration(hours: 24)
        ? ExamStage.soon
        : ExamStage.pending;
  }
}
