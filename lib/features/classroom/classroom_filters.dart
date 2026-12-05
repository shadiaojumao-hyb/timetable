import 'classroom_data.dart';

final _times = RegExp(r'(\d{1,2}):(\d{2})');

int? currentClassroomPeriod(
  List<ClassroomPeriod> periods,
  DateTime campusTime,
) {
  final minute = campusTime.hour * 60 + campusTime.minute;
  for (final (index, period) in periods.indexed) {
    final parts = _times.allMatches(period.time).toList();
    if (parts.length != 2) continue;
    int minutes(Match part) => int.parse(part[1]!) * 60 + int.parse(part[2]!);
    if (minutes(parts.first) <= minute && minute < minutes(parts.last)) {
      return index;
    }
  }
  return null;
}

({int free, int known}) roomAvailability(
  Iterable<ClassroomRoom> rooms,
  int slot,
) {
  var free = 0, known = 0;
  for (final room in rooms) {
    if (slot >= room.statuses.length) continue;
    if (room.statuses[slot] != ClassroomStatus.unknown) known++;
    if (room.statuses[slot] == ClassroomStatus.available) free++;
  }
  return (free: free, known: known);
}
