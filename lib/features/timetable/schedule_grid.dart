part of 'schedule_page.dart';

class _ScheduleBoard extends StatelessWidget {
  const _ScheduleBoard({
    required this.schedule,
    required this.selectedWeek,
    required this.loading,
    required this.error,
    required this.weeks,
    required this.controller,
    required this.exams,
    required this.onWeekChanged,
    required this.onRetry,
    required this.onShowFocus,
  });

  final ScheduleData schedule;
  final int selectedWeek;
  final bool loading;
  final String? error;
  final Map<int, ScheduleData> weeks;
  final PageController controller;
  final List<ExamSlot> exams;
  final ValueChanged<int> onWeekChanged;
  final VoidCallback onRetry;
  final VoidCallback? onShowFocus;

  @override
  Widget build(BuildContext context) {
    final examCount = exams.where((e) => e.week == selectedWeek).length;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      schedule.termTitle,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '第$selectedWeek周'
                      '${weeks[selectedWeek] == null ? '' : ' · ${weeks[selectedWeek]!.lessons.length}节课'}'
                      '${examCount > 0 ? ' · $examCount场考试' : ''}',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton.filledTonal(
                tooltip: '上一周',
                onPressed: selectedWeek <= 1
                    ? null
                    : () => onWeekChanged(selectedWeek - 1),
                iconSize: 20,
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.chevron_left),
              ),
              const SizedBox(width: 4),
              IconButton.filledTonal(
                tooltip: '下一周',
                onPressed: selectedWeek >= schedule.maxWeek
                    ? null
                    : () => onWeekChanged(selectedWeek + 1),
                iconSize: 20,
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.chevron_right),
              ),
              const SizedBox(width: 4),
              IconButton.filled(
                onPressed: onShowFocus,
                style: _timetableActionStyle,
                iconSize: 20,
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.center_focus_strong),
              ),
            ],
          ),
        ),
        if (loading && !weeks.containsKey(selectedWeek))
          const LinearProgressIndicator(minHeight: 2),
        if (error != null && weeks.containsKey(selectedWeek))
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text(
              '显示本地课表 · $error',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, bounds) => PageView.builder(
              controller: controller,
              // Narrow screens use the horizontal gesture inside the weekly grid.
              physics: bounds.maxWidth < 650
                  ? const NeverScrollableScrollPhysics()
                  : null,
              itemCount: schedule.maxWeek,
              onPageChanged: (index) => onWeekChanged(index + 1),
              itemBuilder: (context, index) {
                final week = weeks[index + 1];
                if (week != null) {
                  return RepaintBoundary(
                    child: _ScheduleGrid(schedule: week, exams: exams),
                  );
                }
                return error == null
                    ? const Center(child: CircularProgressIndicator())
                    : _ErrorView(message: error!, onRetry: onRetry);
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _ScheduleGrid extends StatelessWidget {
  const _ScheduleGrid({required this.schedule, required this.exams});

  final ScheduleData schedule;
  final List<ExamSlot> exams;

  @override
  Widget build(BuildContext context) {
    final groupedLessons = <String, List<CourseLesson>>{};
    for (final lesson in schedule.lessons) {
      groupedLessons
          .putIfAbsent('${lesson.beginNumber}-${lesson.dayOfWeek}', () => [])
          .add(lesson);
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final viewportWidth = constraints.maxWidth - 12;
        final timeColumnWidth = viewportWidth < 480 ? 48.0 : 64.0;
        final dayColumnWidth = viewportWidth < 480 ? 62.0 : 96.0;
        final width = timeColumnWidth + dayColumnWidth * 7;
        final rowHeight = viewportWidth < 480 ? 66.0 : 82.0;
        const headerHeight = 42.0;
        final displayMaxLength = _displayMaxLength();
        final bodyHeight = rowHeight * displayMaxLength;

        return Scrollbar(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(6, 0, 6, 0),
            child: SizedBox(
              width: width,
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(bottom: 18),
                child: Column(
                  children: [
                    _header(
                      context,
                      timeColumnWidth,
                      dayColumnWidth,
                      headerHeight,
                    ),
                    SizedBox(
                      width: width,
                      height: bodyHeight,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          ..._backgroundCells(
                            context,
                            timeColumnWidth,
                            dayColumnWidth,
                            rowHeight,
                            displayMaxLength,
                          ),
                          for (final entry in groupedLessons.entries)
                            ..._lessonCards(
                              context,
                              entry.value,
                              timeColumnWidth,
                              dayColumnWidth,
                              rowHeight,
                              displayMaxLength,
                            ),
                          ..._examCards(
                            context,
                            timeColumnWidth,
                            dayColumnWidth,
                            rowHeight,
                            displayMaxLength,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _header(
    BuildContext context,
    double timeColumnWidth,
    double dayColumnWidth,
    double headerHeight,
  ) {
    const days = ['节次', '周一', '周二', '周三', '周四', '周五', '周六', '周日'];
    final today = DateTime.now();
    return Row(
      children: [
        for (var index = 0; index < days.length; index++)
          _GridCell(
            width: index == 0 ? timeColumnWidth : dayColumnWidth,
            height: headerHeight,
            color: index > 0 && _isSameDay(schedule.weekDates[index - 1], today)
                ? Theme.of(context).colorScheme.tertiaryContainer
                : Theme.of(context).colorScheme.secondaryContainer,
            child: index == 0
                ? Text(
                    days[index],
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  )
                : _DayHeader(
                    dayText: days[index],
                    date: schedule.weekDates[index - 1],
                    compact: dayColumnWidth < 47,
                    isToday: _isSameDay(schedule.weekDates[index - 1], today),
                  ),
          ),
      ],
    );
  }

  bool _isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  List<Widget> _backgroundCells(
    BuildContext context,
    double timeColumnWidth,
    double dayColumnWidth,
    double rowHeight,
    int displayMaxLength,
  ) {
    final cells = <Widget>[];
    for (var section = 1; section <= displayMaxLength; section++) {
      final top = (section - 1) * rowHeight;
      final time = section <= schedule.timeConfig.length
          ? _normalizeTimeRange(schedule.timeConfig[section - 1])
          : '';
      cells.add(
        Positioned(
          left: 0,
          top: top,
          child: _TimeCell(
            width: timeColumnWidth,
            height: rowHeight,
            section: section,
            time: time,
          ),
        ),
      );

      for (var day = 1; day <= 7; day++) {
        cells.add(
          Positioned(
            left: timeColumnWidth + (day - 1) * dayColumnWidth,
            top: top,
            child: _GridCell(
              width: dayColumnWidth,
              height: rowHeight,
              color: Theme.of(context).colorScheme.surface,
            ),
          ),
        );
      }
    }
    return cells;
  }

  List<Widget> _lessonCards(
    BuildContext context,
    List<CourseLesson> lessons,
    double timeColumnWidth,
    double dayColumnWidth,
    double rowHeight,
    int displayMaxLength,
  ) {
    final cards = <Widget>[];
    for (var index = 0; index < lessons.length; index++) {
      final lesson = lessons[index];
      if (lesson.beginNumber > displayMaxLength) {
        continue;
      }
      final visibleRows = displayMaxLength - lesson.beginNumber + 1;
      final spanRows = visibleRows >= 2 ? 2 : 1;
      final cardGap = dayColumnWidth < 50 ? 2.0 : 4.0;
      final totalGap = cardGap * (lessons.length - 1);
      final cardWidth = (dayColumnWidth - 6 - totalGap) / lessons.length;
      cards.add(
        Positioned(
          left:
              timeColumnWidth +
              (lesson.dayOfWeek - 1) * dayColumnWidth +
              3 +
              index * (cardWidth + cardGap),
          top: (lesson.beginNumber - 1) * rowHeight + 3,
          width: cardWidth,
          height: spanRows * rowHeight - 6,
          child: _CourseBlock(
            lesson: lesson,
            color: _colorForCourse(lesson.name),
            compact: dayColumnWidth < 58,
            onTap: () => _showCourseDetail(context, lesson),
          ),
        ),
      );
    }
    return cards;
  }

  Color _colorForCourse(String courseName) {
    // 已分配过的课程直接返回，APP运行期内颜色固定不变
    if (_courseColorCache.containsKey(courseName)) {
      return _courseColorCache[courseName]!;
    }
    // 按顺序从色池取色，22门课以内绝对不会出现重复颜色
    final color = _courseColors[_nextColorIndex % _courseColors.length];
    _courseColorCache[courseName] = color;
    _nextColorIndex++;
    return color;
  }

  String _normalizeTimeRange(String rawRange) {
    return rawRange;
  }

  int _displayMaxLength() {
    final firstLateIndex = schedule.timeConfig.indexWhere((time) {
      final start = time.split('-').first.trim();
      final hour = int.tryParse(start.split(':').first);
      return hour != null && hour >= 21;
    });
    if (firstLateIndex < 0) {
      return schedule.maxLength;
    }
    return firstLateIndex.clamp(1, schedule.maxLength);
  }

  void _showCourseDetail(BuildContext context, CourseLesson lesson) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => _CourseDetailSheet(lesson: lesson),
    );
  }

  List<Widget> _examCards(
    BuildContext context,
    double timeColumnWidth,
    double dayColumnWidth,
    double rowHeight,
    int displayMaxLength,
  ) {
    final cards = <Widget>[];
    for (final exam in exams) {
      // 只在与课表选中周次一致时展示；超出可视节次的考试不落块。
      if (exam.week != schedule.selectedWeek) continue;
      if (exam.beginSection > displayMaxLength) continue;
      final visibleRows = displayMaxLength - exam.beginSection + 1;
      final spanRows = visibleRows < exam.length ? visibleRows : exam.length;
      cards.add(
        Positioned(
          left: timeColumnWidth + (exam.dayOfWeek - 1) * dayColumnWidth + 3,
          top: (exam.beginSection - 1) * rowHeight + 3,
          width: dayColumnWidth - 6,
          height: spanRows * rowHeight - 6,
          child: _ExamBlock(
            exam: exam,
            compact: dayColumnWidth < 58,
            onTap: () => _showExamDetail(context, exam),
          ),
        ),
      );
    }
    return cards;
  }

  void _showExamDetail(BuildContext context, ExamSlot exam) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => _ExamDetailSheet(exam: exam),
    );
  }
}

class _GridCell extends StatelessWidget {
  const _GridCell({
    required this.width,
    required this.height,
    required this.color,
    this.child,
  });

  final double width;
  final double height;
  final Color color;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color,
        border: Border.all(color: CampusColors.of(context).outline, width: 0.5),
      ),
      child: child,
    );
  }
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({
    required this.dayText,
    required this.date,
    required this.compact,
    required this.isToday,
  });

  final String dayText;
  final DateTime date;
  final bool compact;
  final bool isToday;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              dayText,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: compact ? 11 : 13,
              ),
            ),
            if (isToday && !compact) ...[
              const SizedBox(width: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: const Color(0xffd68b00),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Text(
                  '今',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 2),
        Text(
          '${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')}',
          style: TextStyle(
            color: isToday
                ? CampusColors.of(context).warning
                : Theme.of(context).colorScheme.onSurfaceVariant,
            fontSize: compact ? 10 : 11,
            fontWeight: isToday ? FontWeight.w800 : FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

class _TimeCell extends StatelessWidget {
  const _TimeCell({
    required this.width,
    required this.height,
    required this.section,
    required this.time,
  });

  final double width;
  final double height;
  final int section;
  final String time;

  @override
  Widget build(BuildContext context) {
    return _GridCell(
      width: width,
      height: height,
      color: Theme.of(context).colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '$section',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
            ),
            const SizedBox(height: 3),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                time,
                maxLines: 1,
                softWrap: false,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 10,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CourseBlock extends StatelessWidget {
  const _CourseBlock({
    required this.lesson,
    required this.color,
    required this.compact,
    required this.onTap,
  });

  final CourseLesson lesson;
  final Color color;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final base = HSLColor.fromColor(color);
    final background = isDark
        ? base
              .withSaturation(base.saturation * 0.48)
              .withLightness(0.30)
              .toColor()
        : color;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(7),
        child: Ink(
          padding: EdgeInsets.all(compact ? 4 : 7),
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(7),
            boxShadow: const [
              BoxShadow(
                blurRadius: 6,
                color: Color(0x1f000000),
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: DefaultTextStyle(
            style: TextStyle(
              color: Colors.white,
              fontSize: compact ? 8.5 : 10.5,
              height: 1.08,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Flexible(
                        flex: 2,
                        child: Text(
                          lesson.name,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                          maxLines: compact ? 4 : 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Flexible(
                        child: Text(
                          lesson.teacherName,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                _GridRoomLabel(text: lesson.locationForGrid, compact: compact),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _GridRoomLabel extends StatelessWidget {
  const _GridRoomLabel({required this.text, required this.compact});

  final String text;
  final bool compact;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: EdgeInsets.symmetric(
      horizontal: compact ? 3 : 5,
      vertical: compact ? 2 : 3,
    ),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.22),
      borderRadius: BorderRadius.circular(5),
      border: Border.all(color: Colors.white.withValues(alpha: 0.55)),
    ),
    child: FittedBox(
      alignment: AlignmentDirectional.centerStart,
      fit: BoxFit.scaleDown,
      child: Text(
        text,
        softWrap: false,
        style: TextStyle(
          fontSize: compact ? 8.5 : 10.5,
          height: 1.08,
          fontWeight: FontWeight.w900,
        ),
      ),
    ),
  );
}

/// 考试占位块：警示红 + 白色斜纹 + “考试”角标，与彩色课程块明确区分。
class _ExamBlock extends StatelessWidget {
  const _ExamBlock({
    required this.exam,
    required this.compact,
    required this.onTap,
  });

  final ExamSlot exam;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final location = exam.locationForGrid;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(7),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: const Color(0xffe63946),
            borderRadius: BorderRadius.circular(7),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.9),
              width: 1.4,
            ),
            boxShadow: const [
              BoxShadow(
                blurRadius: 6,
                color: Color(0x4d000000),
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: CustomPaint(
              painter: _DiagonalStripePainter(),
              child: Padding(
                padding: EdgeInsets.all(compact ? 4 : 7),
                child: DefaultTextStyle(
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: compact ? 8.5 : 10,
                    height: 1.12,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, constraints) =>
                              _buildHeading(constraints),
                        ),
                      ),
                      if (location.isNotEmpty)
                        _GridRoomLabel(text: location, compact: compact),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeading(BoxConstraints constraints) {
    final showBadge = constraints.maxHeight >= 42;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showBadge) ...[
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.flag, size: compact ? 9 : 11, color: Colors.white),
              const SizedBox(width: 2),
              const Text('考试', style: TextStyle(fontWeight: FontWeight.w900)),
            ],
          ),
          const SizedBox(height: 2),
        ],
        Expanded(
          child: FittedBox(
            alignment: AlignmentDirectional.topStart,
            fit: BoxFit.scaleDown,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: constraints.maxWidth),
              child: Text(
                exam.courseName,
                semanticsLabel: showBadge ? null : '考试：${exam.courseName}',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// 白色半透明斜纹，强化考试块与课程块的视觉差异。
class _DiagonalStripePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.16)
      ..strokeWidth = 5;
    const spacing = 13.0;
    for (var x = -size.height; x < size.width + size.height; x += spacing) {
      canvas.drawLine(
        Offset(x, size.height),
        Offset(x + size.height, 0),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

const _courseColors = [
  Color(0xff0052cc),
  Color(0xff00a676),
  Color(0xff0e7490),
  Color(0xff6f2dbd),
  Color(0xff4d7c0f),
  Color(0xff0081a7),
  Color(0xff4f46a5),
  Color(0xff2d6a4f),
  Color(0xff0f766e),
  Color(0xff3a0ca3),
  Color(0xff297373),
  Color(0xff7209b7),
  Color(0xff5c717f),
  Color(0xff2563ad),
  Color(0xff457b9d),
  Color(0xff55a630),
  Color(0xff6354a4),
  Color(0xff023e8a),
  Color(0xff036666),
  Color(0xff38b000),
  Color(0xff354f52),
  Color(0xff560bad),
];
final Map<String, Color> _courseColorCache = {};
int _nextColorIndex = 0;
