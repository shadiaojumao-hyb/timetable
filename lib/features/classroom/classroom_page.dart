import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../../core/storage/local_cache.dart';
import '../../core/theme/app_theme.dart';
import 'classroom_filters.dart';

import 'classroom_data.dart';
import 'package:my_app/core/storage/exam_credentials.dart';
import 'package:my_app/features/exam/exam_page.dart';
import 'package:my_app/core/network/grade_service.dart';

class ClassroomPage extends StatefulWidget {
  const ClassroomPage({super.key, required this.service});

  final GradeService service;

  @override
  State<ClassroomPage> createState() => ClassroomPageState();
}

class ClassroomPageState extends State<ClassroomPage> {
  final _resultsScroll = ScrollController();
  final _credentials = const ExamCredentialStore();
  late final _today = ClassroomWeek.campusNow;
  late int _week = ClassroomWeek.currentWeek(_today);
  late int _day = _today.weekday;
  String? _building;
  String? _room;
  String? _query;
  String _keyword = '';
  ({int week, ClassroomWeek data})? _loaded;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _resultsScroll.dispose();
    super.dispose();
  }

  Future<void> refresh() async {
    if (_query != null) await _runQuery(_query!, reload: true);
  }

  void _clear() {
    setState(() {
      _building = null;
      _room = null;
      _query = null;
      _error = null;
      _keyword = '';
    });
  }

  void _backToToday() {
    final today = ClassroomWeek.campusNow;
    final week = ClassroomWeek.currentWeek(today);
    final weekChanged = _week != week;
    setState(() {
      _week = week;
      _day = today.weekday;
    });
    final query = _query;
    if (weekChanged && query != null) _runQuery(query);
  }

  Future<void> _runQuery(String value, {bool reload = false}) async {
    final query = value.trim();
    if (_busy || query.isEmpty) return;
    if (_resultsScroll.hasClients) _resultsScroll.jumpTo(0);
    final week = _week;
    final needsLoad = reload || _loaded?.week != week;
    setState(() {
      _query = query;
      _error = null;
      _busy = needsLoad;
    });
    if (!needsLoad) return;
    try {
      final data = await _fetchWithLogin(week);
      if (!mounted || _query == null) return;
      setState(() {
        if (data == null) {
          _error = '请登录教务系统后查询教室';
          return;
        }
        _loaded = (week: week, data: data);
        if (_room != null && !data.rooms.any((room) => room.name == _room)) {
          _room = null;
        }
      });
    } catch (error) {
      if (!mounted || _query == null) return;
      setState(() {
        _error = switch (error) {
          DioException() => '连接教务系统失败，请检查网络后重试',
          FormatException(:final message) => message,
          _ => '获取教室情况失败，请重试',
        };
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<ClassroomWeek?> _fetchWithLogin(int week) async {
    final service = widget.service;
    if (service.hasSession) {
      try {
        return await service.fetchClassrooms(week: week);
      } on LoginRequired {
        // 会话过期后尝试使用已保存的账号。
      }
    }
    SavedLogin? saved;
    String? loginError;
    try {
      saved = await _credentials.read();
    } catch (_) {
      loginError = '无法读取保存的登录信息，请重新登录';
    }
    if (saved != null) {
      try {
        await service.login(saved.account, saved.password);
        final data = await service.fetchClassrooms(week: week);
        await bindAcademicCache(saved.account);
        return data;
      } on LoginRequired {
        loginError = '保存的登录信息已失效，请重新输入账号密码';
      }
    }
    if (!mounted) return null;
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AcademicLoginDialog(
        service: service,
        credentials: _credentials,
        initialAccount: saved?.account ?? '',
        initialError: loginError,
        description: '使用教务账号登录后查询教室使用情况。',
        loadData: () async => {
          'classrooms': await service.fetchClassrooms(week: week),
        },
      ),
    );
    if (result?['account'] case final String account) {
      await bindAcademicCache(account);
    }
    return result?['classrooms'] as ClassroomWeek?;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final actionStyle = FilledButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    );
    final today = ClassroomWeek.campusNow;
    final currentWeek = ClassroomWeek.currentWeek(today);
    final data = _loaded?.week == _week ? _loaded?.data : null;
    final roomChoices = _building == null
        ? const <ClassroomRoom>[]
        : data?.matching(_building!) ?? const <ClassroomRoom>[];
    final matches = _query == null
        ? null
        : (_query == '*' ? data?.rooms : data?.matching(_query!))
              ?.where(
                (room) => classroomSearchKey(
                  room.name,
                ).contains(classroomSearchKey(_keyword)),
              )
              .toList();
    return SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: FittedBox(
                        alignment: AlignmentDirectional.centerStart,
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '今天 ${today.month}月${today.day}日 · 第 $currentWeek 周 · ${classroomDays[today.weekday - 1]}',
                          maxLines: 1,
                          softWrap: false,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.tonal(
                      onPressed: _busy ? null : _backToToday,
                      style: actionStyle,
                      child: const Text('重置'),
                    ),
                    const SizedBox(width: 6),
                    Tooltip(
                      message: '清空查询条件',
                      child: FilledButton(
                        onPressed: _clear,
                        style: actionStyle.copyWith(
                          backgroundColor: const WidgetStatePropertyAll(
                            Color(0xff812f38),
                          ),
                          foregroundColor: const WidgetStatePropertyAll(
                            Colors.white,
                          ),
                        ),
                        child: const Text('清空'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: _picker(
                        label: '教学楼',
                        value: _building,
                        choices: classroomBuildings,
                        onChanged: (value) {
                          setState(() {
                            _building = value;
                            _room = null;
                          });
                          _runQuery(value);
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _picker(
                        label: '教室',
                        value: roomChoices.any((room) => room.name == _room)
                            ? _room
                            : null,
                        choices: roomChoices.map((room) => room.name).toSet(),
                        onChanged: (value) {
                          setState(() => _room = value);
                          _runQuery(value);
                        },
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton.filledTonal(
                      tooltip: '搜索教室',
                      onPressed: _busy ? null : _searchRooms,
                      icon: Icon(
                        _keyword.isEmpty ? Icons.search : Icons.manage_search,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _picker(
                        label: '教学周',
                        value: _week,
                        choices: List.generate(
                          ClassroomWeek.weekCount,
                          (index) => index + 1,
                        ),
                        display: (value) => '第 $value 周',
                        onChanged: (value) {
                          setState(() => _week = value);
                          if (_query != null) _runQuery(_query!);
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _picker(
                        label: '星期',
                        value: _day,
                        choices: List.generate(
                          classroomDays.length,
                          (index) => index + 1,
                        ),
                        display: (value) => ClassroomWeek.weekdayLabel(
                          week: _week,
                          weekday: value,
                          today: today,
                        ),
                        onChanged: (value) => setState(() => _day = value),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: _query == null
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text(
                        '请通过上方下拉选项查询教室空闲情况',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                : _buildResults(data, matches, today),
          ),
        ],
      ),
    );
  }

  Future<void> _searchRooms() async {
    var draft = _keyword;
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('搜索教室'),
        content: TextFormField(
          initialValue: draft,
          autofocus: true,
          decoration: const InputDecoration(labelText: '楼栋或教室关键词'),
          onChanged: (value) => draft = value,
          onFieldSubmitted: (value) => Navigator.pop(context, value.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, draft.trim()),
            child: const Text('搜索'),
          ),
        ],
      ),
    );
    if (!mounted || result == null) return;
    final building = _building;
    setState(() {
      _keyword = result;
      _room = null;
    });
    if (_query != null || result.isNotEmpty) await _runQuery(building ?? '*');
  }

  Widget _picker<T>({
    required String label,
    required T? value,
    required Iterable<T> choices,
    required ValueChanged<T> onChanged,
    String Function(T)? display,
  }) {
    final colors = Theme.of(context).colorScheme;
    final enabled = !_busy && choices.isNotEmpty;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: enabled ? colors.secondaryContainer : colors.surfaceContainer,
        border: Border.all(
          color: enabled
              ? colors.primary.withValues(alpha: 0.45)
              : colors.outlineVariant,
        ),
        borderRadius: BorderRadius.circular(10),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isExpanded: true,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          style: Theme.of(context).textTheme.bodyMedium,
          borderRadius: BorderRadius.circular(10),
          icon: const Icon(Icons.keyboard_arrow_down_rounded),
          iconEnabledColor: colors.primary,
          hint: Text(
            label,
            style: TextStyle(
              color: enabled
                  ? colors.onSecondaryContainer
                  : colors.onSurfaceVariant,
            ),
          ),
          items: [
            for (final option in choices)
              DropdownMenuItem(
                value: option,
                child: Text(
                  display?.call(option) ?? '$option',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: enabled
              ? (option) {
                  if (option != null) onChanged(option);
                }
              : null,
        ),
      ),
    );
  }

  Widget _buildResults(
    ClassroomWeek? data,
    List<ClassroomRoom>? matches,
    DateTime today,
  ) {
    if (_busy) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!),
            TextButton(onPressed: refresh, child: const Text('重试')),
          ],
        ),
      );
    }
    if (data == null || matches == null) return const SizedBox.shrink();
    if (matches.isEmpty) return const Center(child: Text('未找到教室'));
    const periodLabels = ['一', '二', '三', '四', '五'];
    final offset = (_day - 1) * data.periods.length;
    final current = currentClassroomPeriod(data.periods, today);
    final building = _building;
    final isToday =
        _week == ClassroomWeek.currentWeek(today) && _day == today.weekday;
    final occupancy = building == null || current == null || !isToday
        ? null
        : roomAvailability(data.matching(building), offset + current);
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              '${building ?? '全部教学楼'} · 第 $_week 周 · ${classroomDays[_day - 1]} · ${matches.length} 间教室',
            ),
          ),
          if (_keyword.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                '关键词：$_keyword',
                style: TextStyle(color: colors.onSurfaceVariant),
              ),
            ),
          if (building != null && isToday)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: occupancy == null || occupancy.known == 0
                  ? Text('当前空闲率 · ${current == null ? '当前非上课时段' : '暂无可用数据'}')
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '当前空闲率 ${(occupancy.free * 100 / occupancy.known).round()}% · ${occupancy.free}/${occupancy.known} 间',
                        ),
                        const SizedBox(height: 4),
                        LinearProgressIndicator(
                          value: occupancy.free / occupancy.known,
                          color: CampusColors.of(context).available,
                        ),
                      ],
                    ),
            ),
          _tableRow([
            const SizedBox.shrink(),
            for (final label in periodLabels) Text(label),
          ], header: true),
          Expanded(
            child: ListView.builder(
              controller: _resultsScroll,
              itemCount: matches.length,
              itemBuilder: (context, index) {
                final room = matches[index];
                return InkWell(
                  onTap: () => _showRoom(room, data, offset),
                  child: _tableRow([
                    Text(room.name, textAlign: TextAlign.center),
                    for (var period = 0; period < data.periods.length; period++)
                      _PeriodStatus(status: room.statuses[offset + period]),
                  ]),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  void _showRoom(ClassroomRoom room, ClassroomWeek data, int offset) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
          children: [
            Text(room.name, style: Theme.of(context).textTheme.headlineSmall),
            Text('第 $_week 周 · ${classroomDays[_day - 1]}'),
            const SizedBox(height: 12),
            ExcludeSemantics(
              child: Row(
                children: [
                  for (var index = 0; index < data.periods.length; index++)
                    Expanded(
                      child: Container(
                        height: 7,
                        margin: const EdgeInsets.symmetric(horizontal: 2),
                        decoration: BoxDecoration(
                          color: _statusColor(
                            context,
                            room.statuses[offset + index],
                          ),
                          borderRadius: BorderRadius.circular(5),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            for (final (index, period) in data.periods.indexed)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.schedule_outlined),
                title: Text(period.time),
                trailing: _PeriodStatus(status: room.statuses[offset + index]),
              ),
          ],
        ),
      ),
    );
  }

  Widget _tableRow(List<Widget> cells, {bool header = false}) => Table(
    columnWidths: const {0: FlexColumnWidth(2)},
    defaultVerticalAlignment: TableCellVerticalAlignment.middle,
    children: [
      TableRow(
        decoration: BoxDecoration(
          color: header
              ? Theme.of(context).colorScheme.secondaryContainer
              : Theme.of(context).colorScheme.surfaceContainerLow,
          border: Border.all(color: CampusColors.of(context).outline),
        ),
        children: [
          for (final cell in cells)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 9),
              child: Center(child: cell),
            ),
        ],
      ),
    ],
  );
}

Color _statusColor(BuildContext context, ClassroomStatus status) {
  final semantic = CampusColors.of(context);
  final colors = Theme.of(context).colorScheme;
  return switch (status) {
    ClassroomStatus.available => semantic.available,
    ClassroomStatus.classInProgress => semantic.warning,
    ClassroomStatus.borrowed => colors.primary,
    ClassroomStatus.exam => semantic.occupied,
    ClassroomStatus.locked ||
    ClassroomStatus.unknown => colors.onSurfaceVariant,
  };
}

class _PeriodStatus extends StatelessWidget {
  const _PeriodStatus({required this.status});

  final ClassroomStatus status;

  @override
  Widget build(BuildContext context) {
    final foreground = _statusColor(context, status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 6),
      decoration: BoxDecoration(
        color: foreground.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        status.label,
        textAlign: TextAlign.center,
        style: TextStyle(color: foreground),
      ),
    );
  }
}
