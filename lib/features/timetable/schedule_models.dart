String _splitRoomLocation(String location) {
  final text = location.trim();
  final building = RegExp(
    r'^([A-Za-z]+\d+)\s*([-－–—])\s*(?=\S)',
  ).firstMatch(text);
  if (building == null) return text;
  return '${building.group(1)}${building.group(2)}\n${text.substring(building.end)}';
}

class CourseLesson {
  const CourseLesson({
    required this.name,
    required this.teacherName,
    required this.location,
    required this.dayOfWeek,
    required this.beginNumber,
    required this.length,
    required this.wholeDay,
    required this.week,
    required this.startTime,
    required this.endTime,
  });

  final String name;
  final String teacherName;
  final String location;
  final int dayOfWeek;
  final int beginNumber;
  final int length;
  final String wholeDay;
  final int week;
  final String startTime;
  final String endTime;

  String get locationForGrid => _splitRoomLocation(location);

  String get sectionText {
    final end = beginNumber + length - 1;
    return beginNumber == end ? '第$beginNumber节' : '第$beginNumber-$end节';
  }

  DateTime? get startDateTime => _parseDateTime(wholeDay, startTime);

  static DateTime? _parseDateTime(String date, String time) {
    final parts = time.split(':');
    if (parts.length < 2) {
      return null;
    }
    return DateTime.tryParse(
      '$date ${parts[0].padLeft(2, '0')}:${parts[1].padLeft(2, '0')}:00',
    );
  }
}

class ScheduleData {
  const ScheduleData({
    required this.lessons,
    required this.timeConfig,
    required this.currentWeek,
    required this.selectedWeek,
    required this.maxWeek,
    required this.maxLength,
    required this.weekDates,
    required this.termTitle,
  });

  final List<CourseLesson> lessons;
  final List<String> timeConfig;
  final int currentWeek;
  final int selectedWeek;
  final int maxWeek;
  final int maxLength;
  final List<DateTime> weekDates;
  final String termTitle;
}

/// 教务系统“考试安排”在课程表上的占位块。
class ExamSlot {
  const ExamSlot({
    required this.week,
    required this.dayOfWeek,
    required this.beginSection,
    required this.length,
    required this.courseName,
    required this.room,
    required this.timeText,
  });

  final int week;
  final int dayOfWeek; // 1 = 周一 … 7 = 周日
  final int beginSection;
  final int length; // 占几节课的高度
  final String courseName;
  final String room;
  final String timeText;

  String get locationForGrid => _splitRoomLocation(room);

  /// 从教务系统“考试安排”缓存中解析出可落到课程表上的考试块。
  static List<ExamSlot> fromPayload(Map<String, dynamic>? payload) {
    final rows = (payload?['data'] as List? ?? []).whereType<Map>();
    final slots = <ExamSlot>[];
    for (final row in rows) {
      final week = int.tryParse('${row['kszc'] ?? ''}');
      final day = int.tryParse('${row['ksxq'] ?? ''}');
      final sectionRaw = '${row['ksjc'] ?? ''}'.trim();
      if (week == null || day == null || day < 1 || day > 7) continue;
      final range = sectionRaw.split(RegExp(r'[-—–~至]'));
      final begin = int.tryParse(range.first.trim()) ?? 0;
      if (begin <= 0) continue;
      var end = range.length > 1 ? int.tryParse(range.last.trim()) : null;
      // 按考试时长估算占几行：N 小时即占 N 节（begin … begin+N-1）。
      end ??= begin + _defaultLengthFromTime('${row['kssj'] ?? ''}') - 1;
      if (end < begin) end = begin;
      final name = '${row['kc_mc'] ?? ''}'.trim();
      slots.add(
        ExamSlot(
          week: week,
          dayOfWeek: day,
          beginSection: begin,
          length: (end - begin + 1).clamp(1, 4).toInt(),
          courseName: name.isEmpty ? '考试' : name,
          room: '${row['js_mc'] ?? ''}'.trim(),
          timeText: '${row['kssj'] ?? ''}'.trim(),
        ),
      );
    }
    return slots;
  }

  /// 根据 “09:00-11:00” 这类时间段估算占几行；课程表里 2 行约 2 小时。
  static int _defaultLengthFromTime(String kssj) {
    final match = RegExp(
      r'(\d{1,2}):(\d{2})\s*[-–~]\s*(\d{1,2}):(\d{2})',
    ).firstMatch(kssj);
    if (match == null) return 2;
    final start = int.parse(match.group(1)!) * 60 + int.parse(match.group(2)!);
    final end = int.parse(match.group(3)!) * 60 + int.parse(match.group(4)!);
    var minutes = end - start;
    if (minutes <= 0) minutes += 24 * 60;
    return (minutes / 60).round().clamp(1, 4).toInt();
  }
}

class ScheduleConfig {
  const ScheduleConfig({
    required this.url,
    required this.curriculumUuid,
    this.currentCampusId,
    this.fidEnc,
    this.unitText,
  });

  final String url;
  final String curriculumUuid;
  final String? currentCampusId;
  final String? fidEnc;
  final String? unitText;

  factory ScheduleConfig.fromUrl(String input) {
    final uri = Uri.tryParse(input.trim());
    if (uri == null || !uri.hasAbsolutePath) {
      throw const FormatException('请输入完整的课表链接');
    }

    final curriculumUuid = uri.queryParameters['curriculumUuid'] ?? '';
    final currentCampusId = uri.queryParameters['currentCampusId'] ?? '';
    final fidEnc = uri.queryParameters['kd_fidenc'] ?? '';
    final unitText = uri.queryParameters['text'] ?? '';
    if (curriculumUuid.isEmpty) {
      throw const FormatException('链接里缺少 curriculumUuid');
    }

    return ScheduleConfig(
      url: input.trim(),
      curriculumUuid: curriculumUuid,
      currentCampusId: currentCampusId.isEmpty ? null : currentCampusId,
      fidEnc: fidEnc.isEmpty ? null : fidEnc,
      unitText: unitText.isEmpty ? null : unitText,
    );
  }
}
