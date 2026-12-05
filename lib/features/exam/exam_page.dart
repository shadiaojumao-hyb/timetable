import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:my_app/core/network/grade_service.dart';
import 'package:my_app/core/storage/exam_credentials.dart';
import 'package:my_app/core/storage/local_cache.dart';

import '../../core/theme/app_theme.dart';
import 'exam_agenda.dart';

export 'package:my_app/core/storage/local_cache.dart'
    show examCacheKey, gradeCacheKey;

typedef _GradeEntry = ({String term, Map? row, bool header});
typedef _GradeIndex = ({
  int count,
  Map<String, List<Map>> groups,
  List<_GradeEntry> entries,
});

class ExamPage extends StatefulWidget {
  const ExamPage({
    super.key,
    this.service,
    this.credentials = const ExamCredentialStore(),
  });
  final GradeService? service;
  final ExamCredentialStore credentials;
  @override
  State<ExamPage> createState() => ExamPageState();
}

class ExamPageState extends State<ExamPage> {
  static const _storage = LocalCache();
  late final GradeService _service = widget.service ?? GradeService();
  Map<String, dynamic>? _cache;
  Map<String, dynamic>? _exams;
  String? _examError;
  bool _busy = true;
  bool _expanded = false;
  bool _privateGrades = false;
  Map<String, dynamic>? _indexedSnapshot;
  _GradeIndex? _gradeIndex;
  String? _error;
  final _vertical = ScrollController();
  final _horizontal = ScrollController();

  @override
  void initState() {
    super.initState();
    academicCacheRevision.addListener(_invalidateCache);
    _restore();
  }

  @override
  void dispose() {
    academicCacheRevision.removeListener(_invalidateCache);
    _vertical.dispose();
    _horizontal.dispose();
    super.dispose();
  }

  void _invalidateCache() => setState(() {
    _cache = null;
    _exams = null;
  });

  Future<void> _restore() async {
    final revision = academicCacheRevision.value;
    try {
      for (final key in [gradeCacheKey, examCacheKey]) {
        try {
          final data = await _storage.readMap(key);
          if (!mounted || revision != academicCacheRevision.value) break;
          if (data == null) continue;
          if (data['data'] is! List) throw const FormatException();
          if (key == gradeCacheKey) {
            _cache = data;
          } else {
            _exams = data;
          }
        } catch (_) {
          if (key == gradeCacheKey) {
            _error = '本地成绩无法读取，请刷新重试';
          } else {
            _examError = '本地考试安排无法读取，请刷新重试';
          }
        }
      }
    } catch (_) {
      _error = '本地缓存无法读取，请刷新重试';
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (_cache == null && _exams == null) {
      if (revision == academicCacheRevision.value) await refresh();
    } else {
      await revalidateIfStale();
    }
  }

  Future<void> revalidateIfStale() async {
    if (_busy || (_cache == null && _exams == null)) return;
    final stale =
        await _storage.isStale(
          examCacheKey,
          const Duration(hours: 12),
          legacySavedAt: _exams?['savedAt'],
        ) ||
        await _storage.isStale(
          gradeCacheKey,
          const Duration(days: 7),
          legacySavedAt: _cache?['savedAt'],
        );
    if (mounted && stale) await refresh(silent: true);
  }

  Future<void> refresh({bool silent = false}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _examError = null;
    });
    try {
      Map<String, dynamic>? data;
      String initialAccount = '';
      String? loginError;
      if (_service.hasSession) {
        try {
          data = await _fetchInformation(_service);
        } on LoginRequired {
          /* Attempt saved login below. */
        }
      }
      if (data == null) {
        SavedLogin? saved;
        try {
          saved = await widget.credentials.read();
        } catch (_) {
          loginError = '无法读取保存的登录信息，请重新登录';
        }
        if (saved != null) {
          initialAccount = saved.account;
          try {
            await _service.login(saved.account, saved.password);
            data = {
              ...await _fetchInformation(_service),
              'account': saved.account,
            };
          } on LoginRequired {
            try {
              await widget.credentials.clear();
            } catch (_) {
              /* Manual login remains available. */
            }
            loginError = '保存的登录信息已失效，请重新输入账号密码';
          } catch (error) {
            loginError = '自动登录未完成：${_friendlyError(error)}';
          }
        }
      }
      if (data == null) {
        if (!mounted) return;
        if (silent) {
          _error = '显示本地数据 · ${loginError ?? '登录后可更新'}';
          _examError = _error;
          return;
        }
        data = await showDialog<Map<String, dynamic>>(
          context: context,
          barrierDismissible: false,
          builder: (_) => AcademicLoginDialog(
            service: _service,
            credentials: widget.credentials,
            initialAccount: initialAccount,
            initialError: loginError,
          ),
        );
      }
      if (data != null) {
        if (!mounted) return;
        final account = data['account'] as String? ?? _service.sessionAccount;
        if (account != null && await bindAcademicCache(account)) {
          _cache = null;
          _exams = null;
        }
        if (!mounted) return;
        setState(() {
          _cache = data!['grades'] as Map<String, dynamic>? ?? _cache;
          _exams = data['exams'] as Map<String, dynamic>? ?? _exams;
          _error = data['gradeError'] as String?;
          _examError = data['examError'] as String?;
        });
        try {
          if (data['grades'] != null) {
            await _storage.writeMap(
              gradeCacheKey,
              data['grades'] as Map<String, dynamic>,
            );
          }
          if (data['exams'] != null) {
            await _storage.writeMap(
              examCacheKey,
              data['exams'] as Map<String, dynamic>,
            );
          }
        } catch (_) {
          _error = '已获取数据，但本地保存失败，请稍后刷新重试';
        }
      }
    } catch (error) {
      _error = _friendlyError(error);
      _examError = _friendlyError(error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _examTimes() {
    final rows = (_exams?['data'] as List? ?? []).whereType<Map>().toList();
    return Column(
      children: [
        if (_busy && _exams == null)
          const LinearProgressIndicator(minHeight: 2),
        if (_examError != null)
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text(
              _examError!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        Expanded(
          child: rows.isEmpty
              ? Center(
                  child: Text(_exams == null ? '点击右上角刷新获取考试安排' : '暂无结课考试安排'),
                )
              : ExamAgenda(rows: rows),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final grades = _panel(
      '考试成绩',
      _expanded ? _grades() : null,
      actions: [
        if (_expanded && _indexGrades().count > 0)
          IconButton(
            tooltip: _privateGrades ? '显示分数' : '隐藏分数',
            onPressed: () => setState(() => _privateGrades = !_privateGrades),
            icon: Icon(
              _privateGrades
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
            ),
          ),
        IconButton(
          tooltip: _expanded ? '缩小' : '放大',
          onPressed: () => setState(() => _expanded = !_expanded),
          icon: Icon(_expanded ? Icons.fullscreen_exit : Icons.fullscreen),
        ),
      ],
    );
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            if (_expanded)
              Expanded(child: grades)
            else ...[
              Expanded(child: _panel('考试时间', _examTimes())),
              const SizedBox(height: 12),
              grades,
            ],
          ],
        ),
      ),
    );
  }

  Widget _panel(
    String title,
    Widget? content, {
    List<Widget> actions = const [],
  }) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(CampusColors.cardRadius),
      border: Border.all(color: CampusColors.of(context).outline),
    ),
    child: Column(
      mainAxisSize: content == null ? MainAxisSize.min : MainAxisSize.max,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 8, 2),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 42),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                ...actions,
              ],
            ),
          ),
        ),
        if (content != null) Expanded(child: content),
      ],
    ),
  );

  _GradeIndex _indexGrades() {
    if (_gradeIndex != null && identical(_indexedSnapshot, _cache)) {
      return _gradeIndex!;
    }
    final rows = (_cache?['data'] as List? ?? []).whereType<Map>().toList();
    final groups = <String, List<Map>>{};
    for (final row in rows) {
      final term =
          ['xnxqid', 'xqmc', 'xqstr']
              .map((key) => '${row[key] ?? ''}'.trim())
              .where((value) => value.isNotEmpty)
              .firstOrNull ??
          '未知学期';
      groups.putIfAbsent(term, () => []).add(row);
    }
    final terms = groups.keys.toList()..sort(_compareTerms);
    final entries = <_GradeEntry>[
      for (final term in terms) ...[
        (term: term, row: null, header: false),
        (term: term, row: const {}, header: true),
        for (final row in groups[term]!) (term: term, row: row, header: false),
      ],
    ];
    _indexedSnapshot = _cache;
    return _gradeIndex = (count: rows.length, groups: groups, entries: entries);
  }

  Widget _grades() {
    final (:count, :groups, :entries) = _indexGrades();
    final colors = Theme.of(context).colorScheme;
    return Column(
      children: [
        if (_busy && _cache == null)
          const LinearProgressIndicator(minHeight: 2),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text(
              _error!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        if (_cache != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '共 $count 门 · 更新于 ${_savedTime()}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
              ),
            ),
          ),
        Expanded(
          child: _cache == null
              ? Center(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('登录教务系统后查看成绩'),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: _busy ? null : refresh,
                          child: const Text('登录'),
                        ),
                      ],
                    ),
                  ),
                )
              : count == 0
              ? const Center(child: Text('暂无考试成绩'))
              : LayoutBuilder(
                  builder: (context, constraints) => Scrollbar(
                    controller: _horizontal,
                    thumbVisibility: true,
                    notificationPredicate: (n) =>
                        n.metrics.axis == Axis.horizontal,
                    child: SingleChildScrollView(
                      key: const PageStorageKey('exam-grades-horizontal'),
                      controller: _horizontal,
                      scrollDirection: Axis.horizontal,
                      child: SizedBox(
                        width: constraints.maxWidth < 1350
                            ? 1350
                            : constraints.maxWidth,
                        child: Scrollbar(
                          controller: _vertical,
                          thumbVisibility: true,
                          child: ListView.builder(
                            key: const PageStorageKey('exam-grades-vertical'),
                            controller: _vertical,
                            itemExtent: 72,
                            cacheExtent: 216,
                            padding: const EdgeInsets.only(bottom: 16),
                            itemCount: entries.length,
                            itemBuilder: (context, index) {
                              final entry = entries[index];
                              if (entry.row == null) {
                                return ColoredBox(
                                  color: colors.secondaryContainer,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                    ),
                                    child: Align(
                                      alignment: Alignment.centerLeft,
                                      child: Text(
                                        '${entry.term} · ${groups[entry.term]!.length} 门',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          color: colors.onSecondaryContainer,
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              }
                              return _gradeRow(
                                entry.row!,
                                header: entry.header,
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  static const _columns = <({String label, String key, double width})>[
    (label: '课程名称', key: 'kc_mc', width: 260),
    (label: '成绩', key: 'zcjstr', width: 80),
    (label: '学分', key: 'xf', width: 70),
    (label: '绩点', key: 'jd', width: 70),
    (label: '学期', key: 'xqmc', width: 150),
    (label: '课程属性', key: 'kcsx', width: 100),
    (label: '课程性质', key: 'kcxzmc', width: 150),
    (label: '考核方式', key: 'ksfs', width: 100),
    (label: '考试性质', key: 'ksxz', width: 110),
    (label: '学时', key: 'zxs', width: 80),
    (label: '课程编号', key: 'kch', width: 180),
  ];

  Widget _gradeRow(Map row, {required bool header}) => DecoratedBox(
    decoration: BoxDecoration(
      color: header
          ? Theme.of(context).colorScheme.surfaceContainerHigh
          : Theme.of(context).colorScheme.surface,
      border: Border(
        bottom: BorderSide(color: CampusColors.of(context).outline),
      ),
    ),
    child: Row(
      children: [
        for (final column in _columns)
          SizedBox(
            width: column.width,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Semantics(
                header: header,
                child: Text(
                  header
                      ? column.label
                      : _privateGrades &&
                            (column.key == 'zcjstr' || column.key == 'jd')
                      ? '•••'
                      : _value(
                          row,
                          column.key,
                          fallback: column.key == 'zcjstr'
                              ? 'zcj'
                              : column.key == 'xqmc'
                              ? 'xnxqid'
                              : null,
                        ),
                  maxLines: column.key == 'kc_mc' ? 3 : 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: header || column.key == 'zcjstr'
                        ? FontWeight.w700
                        : FontWeight.normal,
                    color: !header && column.key == 'zcjstr'
                        ? Theme.of(context).colorScheme.primary
                        : null,
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
  String _savedTime() => '${_cache?['savedAt'] ?? _cache?['tjsj'] ?? '—'}'
      .replaceFirst('T', ' ')
      .split('.')
      .first;

  static int _compareTerms(String a, String b) {
    if (a == b) return 0;
    if (a == '未知学期') return 1;
    if (b == '未知学期') return -1;
    final aParts = RegExp(
      r'\d+',
    ).allMatches(a).map((m) => int.parse(m[0]!)).toList();
    final bParts = RegExp(
      r'\d+',
    ).allMatches(b).map((m) => int.parse(m[0]!)).toList();
    for (var i = 0; i < aParts.length && i < bParts.length; i++) {
      final comparison = bParts[i].compareTo(aParts[i]);
      if (comparison != 0) return comparison;
    }
    return b.compareTo(a);
  }

  String _value(Map row, String key, {String? fallback}) {
    final value = row[key];
    return '${value == null || value == '' ? row[fallback] ?? '—' : value}';
  }
}

Future<Map<String, dynamic>> _fetchInformation(GradeService service) async {
  final result = <String, dynamic>{};
  try {
    result['grades'] = await service.fetchGrades();
  } on LoginRequired {
    rethrow;
  } catch (error) {
    result['gradeError'] = _friendlyError(error);
  }
  try {
    result['exams'] = await service.fetchExams();
  } on LoginRequired {
    rethrow;
  } catch (error) {
    result['examError'] = _friendlyError(error);
  }
  if (result['grades'] == null && result['exams'] == null) {
    throw FormatException('${result['gradeError']}；${result['examError']}');
  }
  return result;
}

String _friendlyError(Object error) {
  if (error is LoginRequired) return '账号或密码错误，或登录已失效，请重新登录';
  if (error is DioException) return '连接教务系统失败，请检查网络后重试';
  if (error is FormatException) return error.message;
  return '获取考试信息失败，请稍后重试';
}

class AcademicLoginDialog extends StatefulWidget {
  const AcademicLoginDialog({
    super.key,
    required this.service,
    required this.credentials,
    this.initialAccount = '',
    this.initialError,
    this.loadData,
    this.description,
  });
  final ExamCredentialStore credentials;
  final String initialAccount;
  final String? initialError;
  final Future<Map<String, dynamic>> Function()? loadData;
  final String? description;
  final GradeService service;
  @override
  State<AcademicLoginDialog> createState() => AcademicLoginDialogState();
}

class AcademicLoginDialogState extends State<AcademicLoginDialog> {
  late final _account = TextEditingController(text: widget.initialAccount);
  final _password = TextEditingController();
  bool _busy = false;
  late String? _error = widget.initialError;
  bool _remember = false;
  @override
  void dispose() {
    _account.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (_account.text.trim().isEmpty || _password.text.isEmpty) {
      setState(() => _error = '请输入账号和密码');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.service.login(_account.text.trim(), _password.text);
      final data = {
        ...await (widget.loadData?.call() ?? _fetchInformation(widget.service)),
        'account': _account.text.trim(),
      };
      try {
        if (_remember) {
          await widget.credentials.save(
            SavedLogin(_account.text.trim(), _password.text),
          );
        } else {
          await widget.credentials.clear();
        }
      } catch (_) {
        if (mounted) setState(() => _error = '登录成功，但保存登录设置失败，请重试或取消勾选');
        return;
      }
      if (mounted) Navigator.pop(context, data);
    } catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: AlertDialog(
      title: const Text('登录教务系统'),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.description ??
                    (widget.loadData == null
                        ? '登录后获取成绩和结课考试安排，查询结果将保存在本机。'
                        : '使用考试信息的教务账号登录后，查看培养方案和学分完成情况。'),
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 20),
              TextField(
                controller: _account,
                enabled: !_busy,
                decoration: const InputDecoration(
                  labelText: '账号 / 学号',
                  border: OutlineInputBorder(),
                ),
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _password,
                enabled: !_busy,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                decoration: const InputDecoration(
                  labelText: '密码',
                  border: OutlineInputBorder(),
                ),
                onSubmitted: (_) => _submit(),
              ),
              CheckboxListTile(
                value: _remember,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text('保存账号密码，下次自动登录'),
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _remember = value ?? false),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: Text(_busy ? '正在获取…' : '登录并获取信息'),
        ),
      ],
    ),
  );
}
