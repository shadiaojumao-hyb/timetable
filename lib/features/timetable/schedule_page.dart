import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/network/grade_service.dart';
import '../../core/storage/local_cache.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/countdown_text.dart';
import '../../features/classroom/classroom_page.dart';
import '../../features/exam/exam_page.dart';
import '../../features/training_plan/training_plan_page.dart';
import 'schedule_models.dart';
import 'schedule_service.dart';

part 'schedule_grid.dart';
part 'schedule_details.dart';

const _scheduleUrlHint =
    'https://kb.chaoxing.com/res/pc/curriculum/schedule.html?curriculumUuid=你的课表UUID&currentCampusId=';
const _savedScheduleUrlKey = 'saved_schedule_url';
final _timetableActionStyle = FilledButton.styleFrom(
  backgroundColor: const Color(0xff245dab),
  foregroundColor: Colors.white,
);

class SchedulePage extends StatefulWidget {
  const SchedulePage({super.key, this.service, this.onToggleTheme});

  final ScheduleService? service;
  final VoidCallback? onToggleTheme;

  @override
  State<SchedulePage> createState() => _SchedulePageState();
}

class _SchedulePageState extends State<SchedulePage> {
  int _selectedPage = 0;
  final _academicService = GradeService();
  final _planKey = GlobalKey<TrainingPlanPageState>();
  final _classroomKey = GlobalKey<ClassroomPageState>();
  bool _planOpened = false;
  bool _classroomOpened = false;
  bool _examOpened = false;
  final _examKey = GlobalKey<ExamPageState>();
  late final _service = widget.service ?? ScheduleService();
  ScheduleConfig? _config;
  ScheduleData? _schedule;
  CourseLesson? _nextLesson;
  int _selectedWeek = 1;
  bool _loading = true;
  final _showFocus = ValueNotifier(true);
  final _weekPages = PageController();
  final _weeks = <int, ScheduleData>{};
  int _loadVersion = 0;
  int _examLoadVersion = 0;
  String? _error;
  List<ExamSlot> _examSlots = [];

  @override
  void initState() {
    super.initState();
    examCacheRevision.addListener(_loadExamSlots);
    _loadSavedConfigAndSchedule();
    _loadExamSlots();
  }

  /// 考试安排由“考试信息”页获取并缓存到本地，这里只读缓存，
  /// 切回课程表页时重新读取，以便展示最新考试占位。
  Future<void> _loadExamSlots() async {
    final version = ++_examLoadVersion;
    try {
      final data = await const LocalCache().readMap(examCacheKey);
      if (!mounted || version != _examLoadVersion) return;
      setState(() => _examSlots = ExamSlot.fromPayload(data));
    } catch (_) {
      if (mounted && version == _examLoadVersion) {
        setState(() => _examSlots = []);
      }
    }
  }

  Future<void> _loadSavedConfigAndSchedule() async {
    final prefs = await SharedPreferences.getInstance();
    final savedUrl = prefs.getString(_savedScheduleUrlKey);
    if (savedUrl != null && savedUrl.trim().isNotEmpty) {
      try {
        _config = ScheduleConfig.fromUrl(savedUrl);
      } catch (_) {
        await prefs.remove(_savedScheduleUrlKey);
      }
    }
    if (_config == null) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _error = null;
      });
      return;
    }
    await _loadInitial();
  }

  @override
  void dispose() {
    examCacheRevision.removeListener(_loadExamSlots);
    _showFocus.dispose();
    _weekPages.dispose();
    super.dispose();
  }

  void _applyWeek(ScheduleData data, {required bool focus}) {
    _weeks[data.selectedWeek] = data;
    _schedule = data;
    _selectedWeek = data.selectedWeek;
    _nextLesson = _findNext(data.lessons) ?? data.lessons.firstOrNull;
    _showFocus.value = focus && _nextLesson != null;
  }

  void _syncWeekPage() {
    final week = _selectedWeek;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          _selectedWeek == week &&
          _weekPages.hasClients &&
          _weekPages.page?.round() != week - 1) {
        _weekPages.jumpToPage(week - 1);
      }
    });
  }

  Future<void> _loadInitial() async {
    final config = _config;
    if (config == null) {
      await _changeScheduleUrl();
      return;
    }
    final version = ++_loadVersion;
    setState(() {
      _loading = true;
      _error = null;
    });
    final hadSchedule = _schedule != null;
    if (!hadSchedule) {
      final cached = await _service.readCached(config);
      if (!mounted || version != _loadVersion) return;
      if (cached != null) {
        setState(() => _applyWeek(cached, focus: false));
        _syncWeekPage();
      }
    }
    try {
      final first = await _service.fetchLessons(config: config);
      var data = first;
      var week = first.currentWeek;
      while (_findNext(data.lessons) == null && week < first.maxWeek) {
        if (!mounted || version != _loadVersion) return;
        data = await _service.fetchLessons(config: config, week: ++week);
      }
      if (!mounted || version != _loadVersion) return;
      setState(() {
        _applyWeek(data, focus: !hadSchedule);
        _loading = false;
      });
      _syncWeekPage();
    } catch (_) {
      if (!mounted || version != _loadVersion) return;
      setState(() {
        _error = '无法连接课表服务，请稍后刷新';
        _loading = false;
      });
    }
  }

  Future<void> _loadWeek(int week, {bool retry = false}) async {
    final config = _config;
    final schedule = _schedule;
    if (config == null ||
        schedule == null ||
        week < 1 ||
        week > schedule.maxWeek ||
        (week == _selectedWeek && !retry)) {
      return;
    }

    final version = ++_loadVersion;
    setState(() {
      _selectedWeek = week;
      _loading = true;
      _error = null;
      _showFocus.value = false;
    });
    _syncWeekPage();
    if (!_weeks.containsKey(week)) {
      final cached = await _service.readCached(config, week: week);
      if (!mounted || version != _loadVersion) return;
      if (cached != null) setState(() => _applyWeek(cached, focus: false));
    }
    try {
      final data = await _service.fetchLessons(config: config, week: week);
      if (!mounted || version != _loadVersion) return;
      setState(() {
        _applyWeek(data, focus: false);
        _loading = false;
      });
    } catch (_) {
      if (!mounted || version != _loadVersion) return;
      setState(() {
        _error = '无法更新第$week周，请稍后重试';
        _loading = false;
      });
    }
  }

  Future<void> _changeScheduleUrl() async {
    final currentUrl = _config?.url ?? '';
    final newConfig = await showDialog<ScheduleConfig>(
      context: context,
      builder: (context) => _ScheduleUrlDialog(initialUrl: currentUrl),
    );

    if (newConfig == null) {
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_savedScheduleUrlKey, newConfig.url);
    if (!mounted) {
      return;
    }
    setState(() {
      _loadVersion++;
      _config = newConfig;
      _schedule = null;
      _weeks.clear();
      _nextLesson = null;
      _selectedWeek = 1;
      _showFocus.value = true;
    });
    await Future<void>.delayed(Duration.zero);
    await _loadInitial();
  }

  CourseLesson? _findNext(List<CourseLesson> lessons) {
    final now = DateTime.now();
    for (final lesson in lessons) {
      final start = lesson.startDateTime;
      if (start != null && start.isAfter(now)) {
        return lesson;
      }
    }
    return null;
  }

  void _selectPage(int page) {
    if (page == _selectedPage) return;
    setState(() {
      _selectedPage = page;
      _examOpened |= page == 1;
      _planOpened |= page == 2;
      _classroomOpened |= page == 3;
    });
    if (page == 0) _loadExamSlots();
    if (page == 1) _examKey.currentState?.revalidateIfStale();
    if (page == 2) _planKey.currentState?.revalidateIfStale();
  }

  @override
  Widget build(BuildContext context) {
    final schedule = _schedule;
    final colors = Theme.of(context).colorScheme;
    final wide = MediaQuery.sizeOf(context).width >= 600;
    final pages = IndexedStack(
      index: _selectedPage,
      children: [
        SafeArea(
          child: _config == null && schedule == null
              ? _EmptyScheduleView(onAddUrl: _changeScheduleUrl)
              : schedule == null && _loading
              ? const Center(child: CircularProgressIndicator())
              : schedule == null
              ? _ErrorView(message: _error ?? '暂无课表', onRetry: _loadInitial)
              : Stack(
                  children: [
                    _ScheduleBoard(
                      schedule: schedule,
                      selectedWeek: _selectedWeek,
                      loading: _loading,
                      error: _error,
                      weeks: _weeks,
                      controller: _weekPages,
                      exams: _examSlots,
                      onWeekChanged: (week) => _loadWeek(week),
                      onRetry: () => _loadWeek(_selectedWeek, retry: true),
                      onShowFocus:
                          _nextLesson == null ||
                              !_weeks.containsKey(_selectedWeek)
                          ? null
                          : () => _showFocus.value = true,
                    ),
                    ValueListenableBuilder<bool>(
                      valueListenable: _showFocus,
                      builder: (_, visible, _) => visible && _nextLesson != null
                          ? _NextLessonOverlay(
                              lesson: _nextLesson!,
                              onClose: () => _showFocus.value = false,
                            )
                          : const SizedBox.shrink(),
                    ),
                  ],
                ),
        ),
        if (_examOpened)
          RepaintBoundary(
            child: ExamPage(key: _examKey, service: _academicService),
          )
        else
          const SizedBox.shrink(),
        if (_planOpened)
          RepaintBoundary(
            child: TrainingPlanPage(key: _planKey, service: _academicService),
          )
        else
          const SizedBox.shrink(),
        if (_classroomOpened)
          RepaintBoundary(
            child: ClassroomPage(key: _classroomKey, service: _academicService),
          )
        else
          const SizedBox.shrink(),
      ],
    );
    return Scaffold(
      appBar: AppBar(
        title: const Text('课程助手'),
        actions: [
          if (_selectedPage == 0)
            IconButton(
              tooltip: '切换课表',
              onPressed: _changeScheduleUrl,
              icon: const Icon(Icons.link),
            ),
          IconButton(
            tooltip: '刷新',
            onPressed: switch (_selectedPage) {
              1 => () => _examKey.currentState?.refresh(),
              2 => () => _planKey.currentState?.refresh(),
              3 => () => _classroomKey.currentState?.refresh(),
              _ =>
                schedule == null
                    ? _loadInitial
                    : () => _loadWeek(_selectedWeek, retry: true),
            },
            icon: const Icon(Icons.refresh),
          ),
          if (widget.onToggleTheme != null)
            IconButton(
              tooltip: colors.brightness == Brightness.dark
                  ? '切换浅色模式'
                  : '切换深色模式',
              onPressed: widget.onToggleTheme,
              icon: Icon(
                colors.brightness == Brightness.dark
                    ? Icons.light_mode_outlined
                    : Icons.dark_mode_outlined,
              ),
            ),
        ],
      ),
      body: Row(
        children: [
          if (wide)
            NavigationRail(
              selectedIndex: _selectedPage,
              onDestinationSelected: _selectPage,
              labelType: NavigationRailLabelType.all,
              destinations: [
                for (final item in _destinations)
                  NavigationRailDestination(
                    icon: Icon(item.icon),
                    label: Text(item.label),
                  ),
              ],
            ),
          if (wide)
            VerticalDivider(width: 1, color: CampusColors.of(context).outline),
          Expanded(key: const ValueKey('campus-pages'), child: pages),
        ],
      ),
      bottomNavigationBar: wide
          ? null
          : SafeArea(
              top: false,
              minimum: const EdgeInsets.fromLTRB(10, 4, 10, 8),
              child: Material(
                color: colors.surfaceContainerHigh,
                elevation: 2,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(CampusColors.cardRadius),
                  side: BorderSide(color: CampusColors.of(context).outline),
                ),
                clipBehavior: Clip.antiAlias,
                child: NavigationBar(
                  backgroundColor: Colors.transparent,
                  selectedIndex: _selectedPage,
                  onDestinationSelected: _selectPage,
                  destinations: [
                    for (final item in _destinations)
                      NavigationDestination(
                        icon: Icon(item.icon),
                        label: item.label,
                      ),
                  ],
                ),
              ),
            ),
    );
  }

  static const _destinations = [
    (label: '课程表', icon: Icons.calendar_view_week_outlined),
    (label: '考试信息', icon: Icons.assignment_outlined),
    (label: '完成计划', icon: Icons.school_outlined),
    (label: '教室情况', icon: Icons.meeting_room_outlined),
  ];
}

class _ScheduleUrlDialog extends StatefulWidget {
  const _ScheduleUrlDialog({required this.initialUrl});

  final String initialUrl;

  @override
  State<_ScheduleUrlDialog> createState() => _ScheduleUrlDialogState();
}

class _ScheduleUrlDialogState extends State<_ScheduleUrlDialog> {
  late final TextEditingController _controller;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialUrl);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('切换课表'),
      content: TextField(
        controller: _controller,
        minLines: 4,
        maxLines: 6,
        decoration: InputDecoration(
          labelText: '超星课表链接',
          hintText: _scheduleUrlHint,
          errorText: _errorText,
          border: const OutlineInputBorder(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: _submit,
          style: _timetableActionStyle,
          child: const Text('保存并查看'),
        ),
      ],
    );
  }

  void _submit() {
    try {
      Navigator.pop(context, ScheduleConfig.fromUrl(_controller.text));
    } catch (error) {
      setState(() => _errorText = error.toString());
    }
  }
}

class _EmptyScheduleView extends StatelessWidget {
  const _EmptyScheduleView({required this.onAddUrl});

  final VoidCallback onAddUrl;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.link_off, size: 56, color: muted),
            const SizedBox(height: 14),
            const Text(
              '还没有课表链接',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 8),
            Text(
              '点击下方按钮输入超星课表链接，保存后会自动记住。',
              textAlign: TextAlign.center,
              style: TextStyle(color: muted),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: onAddUrl,
              style: _timetableActionStyle,
              icon: const Icon(Icons.add_link),
              label: const Text('输入课表链接'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off, size: 52, color: Color(0xffd9534f)),
            const SizedBox(height: 12),
            const Text(
              '课程表加载失败',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.onSurfaceVariant),
            ),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: onRetry,
              style: _timetableActionStyle,
              child: const Text('重试'),
            ),
          ],
        ),
      ),
    );
  }
}
