import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_app/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('uses a manual theme and remembers it across restarts', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final platform = tester.binding.platformDispatcher;
    platform.platformBrightnessTestValue = Brightness.dark;
    addTearDown(platform.clearPlatformBrightnessTestValue);

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
    expect(find.text('课程助手'), findsOneWidget);
    ColorScheme appColors() =>
        Theme.of(tester.element(find.text('课程助手'))).colorScheme;
    _expectGrayColors(appColors());
    final action = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, '输入课表链接'),
    );
    expect(action.style?.backgroundColor?.resolve({}), const Color(0xff245dab));
    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
      ThemeMode.light,
    );

    await tester.tap(find.byTooltip('切换深色模式'));
    await tester.pumpAndSettle();
    platform.platformBrightnessTestValue = Brightness.light;
    await tester.pumpAndSettle();
    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
      ThemeMode.dark,
    );
    _expectGrayColors(appColors());

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
    expect(find.byTooltip('切换浅色模式'), findsOneWidget);
  });
  test(
    'formats section range and splits the classroom location on the grid',
    () {
      const lesson = CourseLesson(
        name: '数字图像处理',
        teacherName: '韩轶龙',
        location: 'J14-334室',
        dayOfWeek: 5,
        beginNumber: 1,
        length: 2,
        wholeDay: '2026-04-24',
        week: 7,
        startTime: '8:00',
        endTime: '10:00',
      );

      expect(lesson.sectionText, '第1-2节');
      expect(lesson.locationForGrid, 'J14-\n334室');
    },
  );
}

void _expectGrayColors(ColorScheme colors) {
  for (final color in [
    colors.primary,
    colors.surface,
    colors.surfaceContainerHigh,
    colors.secondaryContainer,
    colors.tertiaryContainer,
  ]) {
    expect(color.r, color.g);
    expect(color.g, color.b);
  }
}
