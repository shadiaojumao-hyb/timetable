const classroomBuildings = ['J1', 'J14', 'J3', 'J7', 'JS1', 'J9'];
const classroomDays = ['星期一', '星期二', '星期三', '星期四', '星期五', '星期六', '星期日'];

String classroomSearchKey(String value) => value
    .trim()
    .toUpperCase()
    .replaceAll('－', '-')
    .replaceFirst(RegExp(r'室$'), '');

enum ClassroomStatus {
  available('空闲'),
  classInProgress('上课'),
  borrowed('借用'),
  exam('考试'),
  locked('锁定'),
  unknown('未知');

  const ClassroomStatus(this.label);
  final String label;

  static final _iconName = RegExp(r'''\bname\s*=\s*["']([^"']+)["']''');

  static ClassroomStatus parse(Object? cell) {
    if (cell == null || (cell is String && cell.trim().isEmpty)) {
      return available;
    }
    return switch (cell is String
        ? _iconName.firstMatch(cell)?.group(1)
        : null) {
      'shangke' => classInProgress,
      'jieyong' => borrowed,
      'kaoshi' => exam,
      'suoding' => locked,
      _ => unknown,
    };
  }
}

typedef ClassroomPeriod = ({String name, String time});

class ClassroomRoom {
  const ClassroomRoom(this.name, this.building, this.statuses);
  final String name;
  final String building;
  final List<ClassroomStatus> statuses;
}

class ClassroomWeek {
  const ClassroomWeek(this.periods, this.rooms);
  final List<ClassroomPeriod> periods;
  final List<ClassroomRoom> rooms;

  static const term = '2026-2027-1';
  static const weekCount = 20;
  // 校历第 1 周从 2026 年 8 月 31 日开始。
  static final _firstMonday = DateTime.utc(2026, 8, 31);

  static DateTime get campusNow =>
      DateTime.now().toUtc().add(const Duration(hours: 8));

  static int currentWeek(DateTime campusDate) {
    return (_calendarDay(campusDate).difference(_firstMonday).inDays ~/ 7 + 1)
        .clamp(1, weekCount);
  }

  static DateTime _calendarDay(DateTime date) =>
      DateTime.utc(date.year, date.month, date.day);

  static String weekdayLabel({
    required int week,
    required int weekday,
    required DateTime today,
  }) {
    final date = _firstMonday.add(Duration(days: (week - 1) * 7 + weekday - 1));
    final relative = switch (date.difference(_calendarDay(today)).inDays) {
      -2 => '前天',
      -1 => '昨天',
      0 => '今天',
      1 => '明天',
      2 => '后天',
      _ => null,
    };
    final label = classroomDays[weekday - 1];
    return relative == null ? label : '$label（$relative）';
  }

  List<ClassroomRoom> matching(String query) {
    final key = classroomSearchKey(query);
    if (classroomBuildings.contains(key)) {
      return rooms.where((room) => room.building == key).toList();
    }
    return rooms.where((room) => classroomSearchKey(room.name) == key).toList();
  }

  static ClassroomWeek fromResponse(Object? data) {
    if (data is! List ||
        data.length < 5 ||
        data[0] is! List ||
        data[3] is! List ||
        data[4] is! List) {
      throw const FormatException('教室接口未返回有效数据，请稍后重试');
    }
    final days = data[3] as List;
    final headers = data[0] as List;
    if (days.length != classroomDays.length + 1 ||
        !Iterable<int>.generate(
          classroomDays.length,
        ).every((i) => days[i + 1] == classroomDays[i]) ||
        headers.length != 5 ||
        headers.any((header) => header is! Map)) {
      throw const FormatException('教室节次格式异常，请稍后重试');
    }
    final periods = <ClassroomPeriod>[
      for (final (index, header) in headers.cast<Map>().indexed)
        (
          name: '${header['djmc'] ?? '第${index + 1}大节'}',
          time: header['kssj'] is String && header['jssj'] is String
              ? '${header['kssj']}–${header['jssj']}'
              : '时间未知',
        ),
    ];
    final slotCount = classroomDays.length * periods.length;
    final rooms = <ClassroomRoom>[];
    for (final row in (data[4] as List).whereType<List>()) {
      if (row.isEmpty || row.first is! String) continue;
      final name = (row.first as String).trim();
      final building = classroomSearchKey(name).split('-').first;
      if (!classroomBuildings.contains(building)) continue;
      // 教室编号、容量和类型在节次列之后。
      final hasRoomDetails =
          row.length >= 4 &&
          RegExp(r'^\(\d+/\d+\)$').hasMatch('${row[row.length - 2]}');
      final end = hasRoomDetails ? row.length - 3 : row.length;
      rooms.add(
        ClassroomRoom(name, building, [
          for (var column = 1; column <= slotCount; column++)
            if (column < end)
              ClassroomStatus.parse(row[column])
            else
              ClassroomStatus.unknown,
        ]),
      );
    }
    return ClassroomWeek(periods, rooms);
  }
}
