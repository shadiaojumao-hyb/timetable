import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_app/core/storage/local_cache.dart';
import 'package:my_app/features/timetable/schedule_models.dart';
import 'package:my_app/features/timetable/schedule_page.dart';
import 'package:my_app/features/timetable/schedule_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _OfflineSchedule extends ScheduleService {
  @override
  Future<ScheduleData?> readCached(ScheduleConfig config, {int? week}) async {
    return ScheduleData(
      lessons: const [],
      timeConfig: const ['08:00-09:00'],
      currentWeek: 2,
      selectedWeek: week ?? 2,
      maxWeek: 2,
      maxLength: 1,
      weekDates: List.generate(7, (index) => DateTime(2026, 12, index + 1)),
      termTitle: '离线学期',
    );
  }

  @override
  Future<ScheduleData> fetchLessons({
    required ScheduleConfig config,
    int? week,
  }) async {
    throw StateError('offline');
  }
}

void main() {
  const cache = LocalCache();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'reads legacy data and expires timestamped snapshots at max age',
    () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(gradeCacheKey, '{"data":[]}');
      expect(await cache.readMap(gradeCacheKey), {'data': []});
      final now = DateTime.utc(2026, 12, 5);
      const age = Duration(hours: 12);
      expect(await cache.isStale(gradeCacheKey, age, now: now), isFalse);
      await cache.writeText(examCacheKey, '{"data":[]}', now: now);
      expect(await cache.isStale(examCacheKey, age, now: now), isFalse);
      expect(await cache.isStale(examCacheKey, age, now: now.add(age)), isTrue);
    },
  );

  test(
    'account change clears all academic snapshots and keeps other data',
    () async {
      expect(await bindAcademicCache('first'), isTrue);
      for (final key in [
        gradeCacheKey,
        examCacheKey,
        trainingPlanCacheKey,
        'timetable',
      ]) {
        await cache.writeMap(key, {'course': 'sample'});
      }
      expect(await bindAcademicCache('first'), isFalse);
      expect(await cache.readMap(trainingPlanCacheKey), isNotNull);
      expect(await bindAcademicCache('second'), isTrue);
      for (final key in [gradeCacheKey, examCacheKey, trainingPlanCacheKey]) {
        expect(await cache.readMap(key), isNull);
      }
      expect(await cache.readMap('timetable'), isNotNull);
    },
  );

  test(
    'failed timetable refresh keeps a previously parsed week and isolates other schedules',
    () async {
      var offline = false;
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (request, handler) {
              if (offline) {
                handler.reject(
                  DioException.connectionError(
                    requestOptions: request,
                    reason: 'offline',
                  ),
                );
                return;
              }
              handler.resolve(
                Response(
                  requestOptions: request,
                  data: jsonEncode({
                    'result': 1,
                    'data': {
                      'curriculum': {
                        'currentWeek': 4,
                        'maxWeek': 18,
                        'lessonTimeConfigArray': ['08:00-09:00'],
                      },
                      'lessonArray': [
                        {'name': '样例课程', 'location': 'J14-334室'},
                      ],
                    },
                  }),
                ),
              );
            },
          ),
        );
      final service = ScheduleService(dio: dio);
      const config = ScheduleConfig(url: 'sample', curriculumUuid: 'first');
      const other = ScheduleConfig(url: 'sample', curriculumUuid: 'second');
      await service.fetchLessons(config: config);
      offline = true;
      await expectLater(
        service.fetchLessons(config: config, week: 4),
        throwsA(isA<DioException>()),
      );
      expect(
        (await service.readCached(config, week: 4))!.lessons.single.name,
        '样例课程',
      );
      expect(await service.readCached(config, week: 5), isNull);
      expect(await service.readCached(other, week: 4), isNull);
    },
  );

  testWidgets(
    'shows the cached week offline and opens an adjacent cached page',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'saved_schedule_url':
            'https://example.test/schedule?curriculumUuid=sample',
      });
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(home: SchedulePage(service: _OfflineSchedule())),
      );
      await tester.pumpAndSettle();
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byType(PageView), findsOneWidget);
      expect(find.text('离线学期'), findsOneWidget);
      expect(find.textContaining('显示本地课表'), findsOneWidget);
      await tester.tap(find.byTooltip('上一周'));
      await tester.pumpAndSettle();
      expect(find.textContaining('第1周 ·'), findsOneWidget);
      expect(tester.takeException(), isNull);
      tester.view.physicalSize = const Size(800, 844);
      await tester.pumpAndSettle();
      expect(find.byType(NavigationRail), findsOneWidget);
      expect(find.textContaining('第1周 ·'), findsOneWidget);
    },
  );
}
