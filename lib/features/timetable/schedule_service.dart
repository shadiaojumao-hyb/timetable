import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../core/storage/local_cache.dart';
import 'schedule_models.dart';

class ScheduleService {
  ScheduleService({Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: kIsWeb
                  ? 'http://localhost:8787'
                  : 'https://kb.chaoxing.com',
              connectTimeout: const Duration(seconds: 12),
              receiveTimeout: const Duration(seconds: 12),
              headers: const {
                'User-Agent':
                    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) Flutter Dio',
                'Referer':
                    'https://kb.chaoxing.com/res/pc/curriculum/schedule.html',
              },
              responseType: ResponseType.bytes,
            ),
          );

  final Dio _dio;
  final _inFlight = <String, Future<ScheduleData>>{};
  static const _cache = LocalCache();

  String _cacheKey(ScheduleConfig config, int? week) =>
      'timetable_v1:${jsonEncode([config.curriculumUuid, config.currentCampusId, config.fidEnc, config.unitText, week])}';

  Future<ScheduleData?> readCached(ScheduleConfig config, {int? week}) async {
    try {
      final body = await _cache.readText(_cacheKey(config, week));
      return body == null
          ? null
          : (await compute(_decode, (body: body, week: week))).schedule;
    } catch (_) {
      return null;
    }
  }

  Future<ScheduleData> fetchLessons({
    required ScheduleConfig config,
    int? week,
  }) {
    final key = _cacheKey(config, week);
    return _inFlight.putIfAbsent(
      key,
      () => _fetchLessons(config, week).whenComplete(() {
        _inFlight.remove(key);
      }),
    );
  }

  Future<ScheduleData> _fetchLessons(ScheduleConfig config, int? week) async {
    final queryParameters = <String, Object?>{
      'curriculumUuid': config.curriculumUuid,
      'curTime': DateTime.now().millisecondsSinceEpoch,
      'week': ?week,
    };
    if (config.currentCampusId != null && config.currentCampusId!.isNotEmpty) {
      queryParameters['currentCampusId'] = config.currentCampusId;
    }
    if (config.fidEnc != null && config.fidEnc!.isNotEmpty) {
      queryParameters['kd_fidenc'] = config.fidEnc;
    }
    if (config.unitText != null && config.unitText!.isNotEmpty) {
      queryParameters['text'] = config.unitText;
    }

    final response = await _dio.get<dynamic>(
      '/curriculum/getOtherLessons',
      queryParameters: queryParameters,
    );

    final result = await compute(_decode, (
      body: response.data as Object?,
      week: week,
    ));
    try {
      await _cache.writeText(_cacheKey(config, week), result.body);
      if (week == null) {
        await _cache.writeText(
          _cacheKey(config, result.schedule.selectedWeek),
          result.body,
        );
      }
    } catch (_) {
      // An unavailable cache does not discard a successful response.
    }
    return result.schedule;
  }

  static ({String body, ScheduleData schedule}) _decode(
    ({Object? body, int? week}) input,
  ) {
    final body = switch (input.body) {
      final List<int> bytes => utf8.decode(bytes),
      final String text => text,
      final Object value => jsonEncode(value),
      null => '',
    };
    final json = jsonDecode(body) as Map<String, dynamic>;
    if (json['result'] != 1) {
      throw Exception(json['msg'] ?? '课程表接口返回异常');
    }

    final data = json['data'] as Map<String, dynamic>;
    final curriculum = data['curriculum'] as Map<String, dynamic>;
    final timeConfig = (curriculum['lessonTimeConfigArray'] as List? ?? [])
        .map((item) => item.toString())
        .toList();
    final currentWeek = _asInt(curriculum['currentWeek'], fallback: 1);
    final maxWeek = _asInt(curriculum['maxWeek'], fallback: 25);
    final maxLength = _asInt(
      curriculum['maxLength'],
      fallback: timeConfig.length,
    );
    final selectedWeek = input.week ?? currentWeek;
    final schoolYear = _asInt(curriculum['schoolYear'], fallback: 2025);
    final semester = _asInt(curriculum['semester'], fallback: 1);
    final firstWeekDate = _asDate(curriculum['firstWeekDate']);

    final lessons =
        (data['lessonArray'] as List? ?? [])
            .whereType<Map>()
            .map(
              (raw) => _toLesson(
                raw.cast<String, dynamic>(),
                selectedWeek,
                timeConfig,
              ),
            )
            .toList()
          ..sort((a, b) {
            final dateCompare = (a.startDateTime ?? DateTime(2099)).compareTo(
              b.startDateTime ?? DateTime(2099),
            );
            if (dateCompare != 0) {
              return dateCompare;
            }
            return a.beginNumber.compareTo(b.beginNumber);
          });

    return (
      body: body,
      schedule: ScheduleData(
        lessons: lessons,
        timeConfig: timeConfig,
        currentWeek: currentWeek,
        selectedWeek: selectedWeek,
        maxWeek: maxWeek,
        maxLength: maxLength == 0 ? timeConfig.length : maxLength,
        weekDates: _weekDates(firstWeekDate, selectedWeek),
        termTitle: '$schoolYear-${schoolYear + 1} 第$semester学期',
      ),
    );
  }

  static CourseLesson _toLesson(
    Map<String, dynamic> raw,
    int week,
    List<String> timeConfig,
  ) {
    final beginNumber = _asInt(raw['beginNumber'], fallback: 1);
    final length = _asInt(raw['length'], fallback: 1);
    final startEnd = timeConfig.isEmpty
        ? ['', '']
        : timeConfig[(beginNumber - 1).clamp(0, timeConfig.length - 1)].split(
            '-',
          );
    final startTime = startEnd.isNotEmpty ? startEnd.first : '';

    return CourseLesson(
      name: _clean(raw['name']),
      teacherName: _clean(raw['teacherName']),
      location: _clean(raw['location']),
      dayOfWeek: _asInt(raw['dayOfWeek'], fallback: 1),
      beginNumber: beginNumber,
      length: length,
      wholeDay: _clean(raw['wholeDay']),
      week: week,
      startTime: startTime,
      endTime: _addHours(startTime, 2),
    );
  }

  static int _asInt(Object? value, {required int fallback}) {
    if (value is int) {
      return value;
    }
    return int.tryParse(value?.toString() ?? '') ?? fallback;
  }

  static String _clean(Object? value) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty || text == 'null' ? '未填写' : text;
  }

  static DateTime _asDate(Object? value) {
    if (value is int) {
      return DateTime.fromMillisecondsSinceEpoch(value);
    }
    final millis = int.tryParse(value?.toString() ?? '');
    if (millis != null) {
      return DateTime.fromMillisecondsSinceEpoch(millis);
    }
    final now = DateTime.now();
    return DateTime(
      now.year,
      now.month,
      now.day,
    ).subtract(Duration(days: now.weekday - 1));
  }

  static List<DateTime> _weekDates(DateTime firstWeekDate, int selectedWeek) {
    final firstMonday = DateTime(
      firstWeekDate.year,
      firstWeekDate.month,
      firstWeekDate.day,
    );
    final monday = firstMonday.add(Duration(days: (selectedWeek - 1) * 7));
    return List.generate(7, (index) => monday.add(Duration(days: index)));
  }

  static String _addHours(String time, int hours) {
    final parts = time.split(':');
    if (parts.length < 2) {
      return '';
    }
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null || minute == null) {
      return '';
    }

    final totalMinutes = hour * 60 + minute + hours * 60;
    final endHour = (totalMinutes ~/ 60) % 24;
    final endMinute = totalMinutes % 60;
    return '${endHour.toString().padLeft(2, '0')}:${endMinute.toString().padLeft(2, '0')}';
  }
}
