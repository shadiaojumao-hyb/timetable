import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import 'package:my_app/core/storage/exam_credentials.dart';
import 'package:my_app/features/exam/exam_page.dart';
import 'package:my_app/core/network/grade_service.dart';

import '../../core/storage/local_cache.dart';
import '../../core/theme/app_theme.dart';
import 'plan_progress.dart';

class TrainingPlanPage extends StatefulWidget {
  const TrainingPlanPage({super.key, required this.service});
  final GradeService service;

  @override
  State<TrainingPlanPage> createState() => TrainingPlanPageState();
}

class TrainingPlanPageState extends State<TrainingPlanPage> {
  static const _credentials = ExamCredentialStore();
  Map<String, dynamic>? _data;
  String? _error;
  bool _busy = false;
  bool _courses = false;
  String? _semester;
  PlanCourseStatus? _status;
  static const _storage = LocalCache();

  @override
  void initState() {
    super.initState();
    academicCacheRevision.addListener(_invalidateCache);
    WidgetsBinding.instance.addPostFrameCallback((_) => _restore());
  }

  @override
  void dispose() {
    academicCacheRevision.removeListener(_invalidateCache);
    super.dispose();
  }

  void _invalidateCache() => setState(() => _data = null);

  Future<void> _restore() async {
    final revision = academicCacheRevision.value;
    try {
      final saved = await _storage.readMap(trainingPlanCacheKey);
      if (!mounted || revision != academicCacheRevision.value) return;
      if (saved?['学分汇总'] is List && saved?['课程明细'] is List) {
        setState(() => _data = saved);
        await revalidateIfStale();
        return;
      }
    } catch (_) {
      // A damaged snapshot can be replaced by a successful fetch.
    }
    if (mounted) await refresh();
  }

  Future<void> revalidateIfStale() async {
    if (_busy || _data == null) return;
    if (await _storage.isStale(trainingPlanCacheKey, const Duration(days: 7)) &&
        mounted) {
      await refresh(silent: true);
    }
  }

  Future<void> refresh({bool silent = false}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final service = widget.service;
    try {
      Map<String, dynamic>? data;
      if (service.hasSession) {
        try {
          data = await service.fetchTrainingPlan();
        } on LoginRequired {
          // Reuse the saved academic login below.
        }
      }
      SavedLogin? saved;
      String? loginError;
      String? account;
      if (data == null) {
        try {
          saved = await _credentials.read();
        } catch (_) {
          loginError = '无法读取已保存的登录信息，请手动登录';
        }
        if (saved != null) {
          try {
            await service.login(saved.account, saved.password);
            data = await service.fetchTrainingPlan();
            account = saved.account;
          } on LoginRequired {
            loginError = '保存的登录信息已失效，请重新登录';
          }
        }
      }
      if (data == null && silent) {
        if (mounted) setState(() => _error = loginError ?? '显示本地培养方案 · 登录后可更新');
        return;
      }
      if (data == null && mounted) {
        data = await showDialog<Map<String, dynamic>>(
          context: context,
          barrierDismissible: false,
          builder: (_) => AcademicLoginDialog(
            service: service,
            credentials: _credentials,
            initialAccount: saved?.account ?? '',
            initialError: loginError,
            loadData: service.fetchTrainingPlan,
          ),
        );
      }
      if (data != null && mounted) {
        account =
            data['account'] as String? ?? account ?? service.sessionAccount;
        final snapshot = {...data}..remove('account');
        if (account != null) await bindAcademicCache(account);
        if (!mounted) return;
        setState(() => _data = snapshot);
        await _storage.writeMap(trainingPlanCacheKey, snapshot);
      }
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = switch (error) {
            FormatException(:final message) => message,
            DioException() => '连接教务系统失败，请检查网络后刷新',
            _ => '获取完成计划失败，请刷新重试',
          },
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              if (_busy && data == null)
                const LinearProgressIndicator(minHeight: 2),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              if (data == null)
                Expanded(
                  child: Center(
                    child: _busy
                        ? const Text('正在获取完成计划…')
                        : TextButton(
                            onPressed: refresh,
                            child: const Text('获取完成计划'),
                          ),
                  ),
                )
              else ...[
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: false, label: Text('学分汇总')),
                      ButtonSegment(value: true, label: Text('课程明细')),
                    ],
                    selected: {_courses},
                    onSelectionChanged: (value) =>
                        setState(() => _courses = value.single),
                  ),
                ),
                Expanded(child: _courses ? _courseList(data) : _overview(data)),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _overview(Map<String, dynamic> data) {
    final colors = Theme.of(context).colorScheme;
    final semantic = CampusColors.of(context);
    final accent = _planAccent(colors.brightness);
    final total = summaryCredits(data['学分合计'] as Map?);
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Card(
          color: Color.alphaBlend(
            accent.withValues(alpha: 0.12),
            colors.surfaceContainerLow,
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                SizedBox.square(
                  dimension: 68,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      SizedBox.expand(
                        child: CircularProgressIndicator(
                          value: _ratio(total),
                          strokeWidth: 6,
                          color: accent,
                          backgroundColor: accent.withValues(alpha: 0.18),
                        ),
                      ),
                      Text(
                        total.required == null
                            ? '—'
                            : '${(_ratio(total) * 100).round()}%',
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '通选总学分',
                        style: Theme.of(
                          context,
                        ).textTheme.titleMedium?.copyWith(color: accent),
                      ),
                      Text(
                        '${_number(total.completed)} / ${total.required == null ? '—' : _number(total.required!)} 学分',
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        for (final category in PlanCreditCategory.values)
          _progressRow(
            category.label,
            creditsFor(category, data),
            switch (category) {
              PlanCreditCategory.required => semantic.available,
              PlanCreditCategory.majorElective => accent,
              PlanCreditCategory.generalElective => semantic.warning,
            },
          ),
        const SizedBox(height: 8),
        for (final row in (data['学分汇总'] as List? ?? []).whereType<Map>())
          _progressRow(
            '${row['通选课类别'] ?? '通选课'}',
            summaryCredits(row),
            semantic.warning,
          ),
      ],
    );
  }

  static Color _planAccent(Brightness brightness) =>
      brightness == Brightness.dark
      ? const Color(0xffd8b8ef)
      : const Color(0xff744c93);

  Widget _progressRow(String label, PlanCredits credits, Color accent) {
    final required = credits.required;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 5, 8, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: label,
                  style: TextStyle(color: accent, fontWeight: FontWeight.w700),
                ),
                TextSpan(
                  text:
                      ' · ${required == null ? (credits.completed == 0 ? '教务未提供学分要求' : '已通过 ${_number(credits.completed)} 学分 · 要求未提供') : '${_number(credits.completed)} / ${_number(required)} 学分'}',
                ),
              ],
            ),
          ),
          if (required != null) ...[
            const SizedBox(height: 5),
            LinearProgressIndicator(
              value: _ratio(credits),
              color: accent,
              backgroundColor: accent.withValues(alpha: 0.14),
            ),
          ],
        ],
      ),
    );
  }

  Widget _courseList(Map<String, dynamic> data) {
    final rows = (data['课程明细'] as List? ?? []).whereType<Map>();
    final terms =
        rows
            .map((row) => '${row['修读学期'] ?? ''}'.trim())
            .where((term) => term.isNotEmpty)
            .toSet()
            .toList()
          ..sort();
    final selectedTerm = terms.contains(_semester) ? _semester : null;
    final courses = rows
        .where(
          (row) =>
              (selectedTerm == null ||
                  '${row['修读学期'] ?? ''}'.trim() == selectedTerm) &&
              (_status == null || PlanCourseStatus.of(row) == _status),
        )
        .toList();
    final theme = Theme.of(context);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Row(
            children: [
              Expanded(
                child: DropdownButton<String>(
                  value: selectedTerm,
                  isExpanded: true,
                  hint: const Text('全部学期'),
                  items: [
                    const DropdownMenuItem(value: '', child: Text('全部学期')),
                    for (final term in terms)
                      DropdownMenuItem(
                        value: term,
                        child: Text(term, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (value) => setState(
                    () => _semester = value?.isEmpty ?? true ? null : value,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButton<PlanCourseStatus?>(
                  value: _status,
                  isExpanded: true,
                  hint: const Text('全部状态'),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('全部状态')),
                    for (final status in PlanCourseStatus.values)
                      DropdownMenuItem(
                        value: status,
                        child: Text(status.label),
                      ),
                  ],
                  onChanged: (value) => setState(() => _status = value),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: courses.isEmpty
              ? const Center(child: Text('暂无符合条件的课程'))
              : ListView.builder(
                  padding: const EdgeInsets.all(8),
                  itemCount: courses.length,
                  itemBuilder: (context, index) {
                    final row = courses[index];
                    final status = PlanCourseStatus.of(row);
                    final semantic = CampusColors.of(context);
                    final color = switch (status) {
                      PlanCourseStatus.passed => semantic.available,
                      PlanCourseStatus.studying => _planAccent(
                        theme.brightness,
                      ),
                      PlanCourseStatus.missing => semantic.warning,
                    };
                    final detail = GradeService.planCourseColumns
                        .where((field) => field != '课程名称' && field != '修读情况')
                        .map((field) => '${row[field] ?? ''}'.trim())
                        .where((value) => value.isNotEmpty && value != '—')
                        .join(' · ');
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${row['课程名称'] ?? '—'}',
                                    style: theme.textTheme.titleSmall,
                                  ),
                                  if (detail.isNotEmpty)
                                    Text(
                                      detail,
                                      style: TextStyle(
                                        color:
                                            theme.colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            DecoratedBox(
                              decoration: BoxDecoration(
                                color: color.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                child: Text(
                                  status.label,
                                  style: TextStyle(color: color),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  static double _ratio(PlanCredits credits) => (credits.required ?? 0) <= 0
      ? 0
      : (credits.completed / credits.required!).clamp(0.0, 1.0);

  static String _number(double value) =>
      value.toString().replaceFirst(RegExp(r'\.0$'), '');
}
