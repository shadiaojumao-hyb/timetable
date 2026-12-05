part of 'schedule_page.dart';

class _ExamDetailSheet extends StatelessWidget {
  const _ExamDetailSheet({required this.exam});

  final ExamSlot exam;

  @override
  Widget build(BuildContext context) {
    const names = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
    final weekday = exam.dayOfWeek >= 1 && exam.dayOfWeek <= 7
        ? names[exam.dayOfWeek - 1]
        : '周${exam.dayOfWeek}';
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          4,
          20,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.flag, color: Color(0xffe63946)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    exam.courseName,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            _InfoLine(
              icon: Icons.event,
              text: exam.timeText.isEmpty ? '—' : exam.timeText,
            ),
            _InfoLine(
              icon: Icons.location_on,
              text: exam.room.isEmpty ? '—' : exam.room,
              singleLine: true,
            ),
            _InfoLine(
              icon: Icons.calendar_month,
              text:
                  '第${exam.week}周 · $weekday · 第${exam.beginSection}'
                  '-${exam.beginSection + exam.length - 1}节',
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => Navigator.pop(context),
                style: _timetableActionStyle,
                icon: const Icon(Icons.check),
                label: const Text('知道了'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CourseDetailSheet extends StatelessWidget {
  const _CourseDetailSheet({required this.lesson});

  final CourseLesson lesson;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          4,
          20,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              lesson.name,
              style: Theme.of(
                context,
              ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 18),
            _InfoLine(icon: Icons.person, text: lesson.teacherName),
            _InfoLine(icon: Icons.location_on, text: lesson.location),
            _InfoLine(
              icon: Icons.schedule,
              text:
                  '${lesson.wholeDay} ${lesson.startTime}-${lesson.endTime} · ${lesson.sectionText}',
            ),
            _InfoLine(
              icon: Icons.calendar_month,
              text: '第${lesson.week}周 · ${_weekdayName(lesson.dayOfWeek)}',
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => Navigator.pop(context),
                style: _timetableActionStyle,
                icon: const Icon(Icons.check),
                label: const Text('知道了'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _weekdayName(int dayOfWeek) {
    const names = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
    if (dayOfWeek < 1 || dayOfWeek > names.length) {
      return '周$dayOfWeek';
    }
    return names[dayOfWeek - 1];
  }
}

class _NextLessonOverlay extends StatelessWidget {
  const _NextLessonOverlay({required this.lesson, required this.onClose});

  final CourseLesson lesson;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final startsAt = lesson.startDateTime;
    return Positioned.fill(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onClose,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.48),
          ),
          child: Center(
            child: GestureDetector(
              onTap: () {},
              child: Container(
                margin: const EdgeInsets.all(22),
                constraints: const BoxConstraints(maxWidth: 520),
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(CampusColors.cardRadius),
                  border: Border.all(color: CampusColors.of(context).outline),
                  boxShadow: const [
                    BoxShadow(
                      blurRadius: 28,
                      color: Color(0x33000000),
                      offset: Offset(0, 10),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '下一节课',
                      style: TextStyle(
                        color: colors.primary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      lesson.name,
                      style: Theme.of(context).textTheme.headlineMedium
                          ?.copyWith(fontWeight: FontWeight.w900),
                    ),
                    if (startsAt != null &&
                        startsAt.isAfter(DateTime.now())) ...[
                      const SizedBox(height: 6),
                      CountdownText(
                        target: startsAt,
                        style: TextStyle(
                          color: colors.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    _InfoLine(icon: Icons.person, text: lesson.teacherName),
                    _InfoLine(icon: Icons.location_on, text: lesson.location),
                    _InfoLine(
                      icon: Icons.schedule,
                      text:
                          '${lesson.wholeDay} ${lesson.startTime}-${lesson.endTime} · ${lesson.sectionText}',
                    ),
                    const SizedBox(height: 22),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: onClose,
                        style: _timetableActionStyle,
                        icon: const Icon(Icons.table_chart),
                        label: const Text('查看完整课程表'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({
    required this.icon,
    required this.text,
    this.singleLine = false,
  });

  final IconData icon;
  final String text;
  final bool singleLine;

  @override
  Widget build(BuildContext context) {
    final label = Text(
      text,
      softWrap: !singleLine,
      maxLines: singleLine ? 1 : null,
      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Icon(icon, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 10),
          Expanded(
            child: singleLine
                ? FittedBox(
                    alignment: AlignmentDirectional.centerStart,
                    fit: BoxFit.scaleDown,
                    child: label,
                  )
                : label,
          ),
        ],
      ),
    );
  }
}
