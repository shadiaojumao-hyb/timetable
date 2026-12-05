import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:html/parser.dart' as html;

import 'package:my_app/features/classroom/classroom_data.dart';

class LoginRequired implements Exception {}

class GradeService {
  GradeService({Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 15),
              receiveTimeout: const Duration(seconds: 20),
            ),
          );
  final Dio _dio;
  final Map<String, ({String name, String value, String path})> _cookies = {};
  String? _sessionAccount;
  String? get sessionAccount => _sessionAccount;
  bool get hasSession => _cookies.isNotEmpty;
  static const host = 'https://jwglxt.sdust.edu.cn';

  static String encodeLogin(
    String account,
    String password,
    String scode,
    String sxh,
  ) {
    final code = '$account%%%$password%%% ';
    final digits = sxh.replaceAll(RegExp(r'\D'), '');
    final result = StringBuffer();
    for (var i = 0; i < code.length; i++) {
      if (i >= 55 || i >= digits.length) {
        result.write(code.substring(i));
        break;
      }
      final step = int.parse(digits[i]).clamp(0, scode.length);
      result.write(code[i]);
      result.write(scode.substring(0, step));
      scode = scode.substring(step);
    }
    return result.toString();
  }

  Future<Response<String>> _request(
    String path, {
    Map<String, String>? data,
    int redirects = 0,
  }) async {
    final uri = Uri.parse(host).resolve(path);
    if (uri.origin != host || redirects > 8) {
      throw const FormatException('教务系统重定向异常');
    }
    final cookies =
        _cookies.values
            .where(
              (c) =>
                  uri.path == c.path ||
                  uri.path.startsWith(
                    c.path.endsWith('/') ? c.path : '${c.path}/',
                  ),
            )
            .toList()
          ..sort((a, b) => b.path.length.compareTo(a.path.length));
    final cookie = cookies.map((c) => '${c.name}=${c.value}').join('; ');
    final response = await _dio.request<String>(
      kIsWeb
          ? 'http://localhost:8787/jw${uri.path}?${uri.query}'
          : uri.toString(),
      data: data,
      options: Options(
        method: data == null ? 'GET' : 'POST',
        responseType: ResponseType.plain,
        followRedirects: false,
        validateStatus: (s) => s != null && s < 500,
        contentType: Headers.formUrlEncodedContentType,
        headers: kIsWeb
            ? {'X-JW-Cookie': cookie}
            : {
                'Cookie': cookie,
                'Referer': '$host/jsxsd/framework/xsrxkz.html',
              },
      ),
    );
    final rawCookies = kIsWeb
        ? (jsonDecode(response.headers.value('x-jw-set-cookie') ?? '[]')
                  as List)
              .cast<String>()
        : response.headers['set-cookie'] ?? <String>[];
    for (final raw in rawCookies) {
      final parts = raw.split(';');
      final pair = parts.first.split('=');
      if (pair.length < 2) continue;
      final pathAttr = parts
          .skip(1)
          .map((p) => p.trim())
          .where((p) => p.toLowerCase().startsWith('path='))
          .firstOrNull;
      final cookiePath =
          pathAttr?.substring(5) ??
          uri.path.substring(0, uri.path.lastIndexOf('/') + 1);
      _cookies['${pair.first}|$cookiePath'] = (
        name: pair.first,
        value: pair.skip(1).join('='),
        path: cookiePath,
      );
    }
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw LoginRequired();
    }
    final location = response.headers.value(
      kIsWeb ? 'x-jw-location' : 'location',
    );
    if (location != null && (response.statusCode! >= 300 || kIsWeb)) {
      return _request(
        uri.resolve(location).toString(),
        redirects: redirects + 1,
      );
    }
    return response;
  }

  Future<void> login(String account, String password) async {
    _sessionAccount = null;
    _cookies.clear();
    final key =
        (await _request(
          '/Logon.do?method=logon&flag=sess',
          data: {},
        )).data?.trim().split('#') ??
        [];
    if (key.length < 2) throw const FormatException('获取登录密钥失败，请稍后重试');
    await _request(
      '/Logon.do?method=logon',
      data: {
        'loginMethod': 'logon',
        'userlanguage': '0',
        'userAccount': account,
        'userPassword': '',
        'encoded': encodeLogin(account, password, key[0], key[1]),
      },
    );
    // The grades endpoint validates the subsystem session, not just a redirect.
    _sessionAccount = account;
  }

  Future<Map<String, dynamic>> fetchGrades() =>
      _fetchList('/jsxsd/kscj/cjcx_list', {'kksj': ''}, '成绩');

  static const planSummaryColumns = ['通选课类别', '应修学分', '已修学分', '正修读学分'];
  static const planCourseColumns = [
    '修读学期',
    '课程编号',
    '课程名称',
    '学分',
    '通选课类别',
    '课程性质',
    '修读情况',
    '课程成绩',
  ];

  Future<Map<String, dynamic>> fetchTrainingPlan() async {
    final response = await _request('/jsxsd/xxwcqk/xxwcqkOnszklb.do?isdb=0');
    final body = response.data ?? '';
    if (!body.contains('专业培养方案及教学计划')) {
      if (body.contains('请先登录') ||
          response.realUri.path.toLowerCase().contains('logon') ||
          RegExp(
            r'<input\b[^>]*type\s*=\s*["\x27]?password',
            caseSensitive: false,
          ).hasMatch(body)) {
        throw LoginRequired();
      }
      throw const FormatException('未取得培养方案页面，请稍后刷新');
    }
    return compute(_parseTrainingPlan, body);
  }

  static Map<String, dynamic> _parseTrainingPlan(String body) {
    final document = html.parse(body);
    final summary = <Map<String, String>>[];
    final courses = <Map<String, String>>[];
    Map<String, String>? total;
    for (final row in document.querySelectorAll(
      '.total-list .list-tr, .sub-table .list-tr',
    )) {
      var inSummary = false;
      for (var parent = row.parent; parent != null; parent = parent.parent) {
        if (parent.classes.contains('total-list')) {
          inSummary = true;
          break;
        }
      }
      final fields = inSummary ? planSummaryColumns : planCourseColumns;
      final cells = row.querySelectorAll('span.list-td-cell');
      if (cells.length != fields.length) {
        throw const FormatException('培养方案表格格式已变化，无法读取');
      }
      final record = {
        for (var i = 0; i < fields.length; i++)
          fields[i]: cells[i].text.replaceAll(RegExp(r'\s+'), ' ').trim(),
      };
      if (!inSummary) {
        courses.add(record);
      } else if (row.classes.contains('total-tr')) {
        total = record;
      } else {
        summary.add(record);
      }
    }
    if (summary.isEmpty || total == null) {
      throw const FormatException('未找到完整的学分汇总');
    }
    return {'学分汇总': summary, '学分合计': total, '课程明细': courses};
  }

  static String currentExamTerm([DateTime? date]) {
    final now = date ?? DateTime.now();
    final startYear = now.month >= 8 ? now.year : now.year - 1;
    final semester = now.month >= 2 && now.month <= 7 ? 2 : 1;
    return '$startYear-${startYear + 1}-$semester';
  }

  Future<Map<String, dynamic>> fetchExams({String? term}) => _fetchList(
    '/jsxsd/xsks/xsstk_list',
    {'xnxqid': term ?? currentExamTerm()},
    '考试安排',
  );

  Future<ClassroomWeek> fetchClassrooms({required int week}) async {
    final query = Uri(
      queryParameters: {
        'xnxqh': ClassroomWeek.term,
        'xqbh': '1',
        'jxqbh': '',
        'jxlbh': '',
        'jsbh': '',
        'jslx': '',
        'bjfh': 'PQ==',
        'rnrs': '',
        'yx': '',
        'kbjcmsid': '16FD8C2BE55E15F9E0630100007FF6B5',
        'selectZc': '$week',
        'startdate': '',
        'enddate': '',
        'selectXq': '1,2,3,4,5,6,7',
        'selectJc': '0102,0304,0506,0708,0910',
        'syjs0601id': '',
        'typewhere': 'jszq',
        'qsxq': '1',
        'jyms': '0',
      },
    ).query;
    final response = await _request('/jsxsd/kbxx/jsjy_query2?$query');
    final body = response.data ?? '';
    if (body.contains('请先登录') ||
        RegExp(
          r'userAccount|Logon\.do|type\s*=\s*["\x27]?password',
          caseSensitive: false,
        ).hasMatch(body)) {
      throw LoginRequired();
    }
    return compute(_parseClassrooms, body);
  }

  static ClassroomWeek _parseClassrooms(String body) {
    final Object? decoded;
    try {
      decoded = jsonDecode(body.trim());
    } on FormatException {
      throw const FormatException('教室接口未返回有效数据，请稍后重试');
    }
    return ClassroomWeek.fromResponse(decoded);
  }

  Future<Map<String, dynamic>> _fetchList(
    String path,
    Map<String, String> parameters,
    String label,
  ) async {
    final rows = <dynamic>[];
    Map<String, dynamic>? result;
    for (var page = 1; page <= 500; page++) {
      final query = Uri(
        queryParameters: {
          'pageNum': '$page',
          'pageSize': '100',
          ...parameters,
          'kcxz': '',
          'kcsx': '',
          'kcmc': '',
          'xsfs': 'all',
          'sfxsbcxq': '1',
        },
      ).query;
      final text = (await _request('$path?$query')).data ?? '';
      if (text.contains('请先登录') ||
          RegExp(
            r'logon|userAccount|type\s*=\s*["\x27]password',
            caseSensitive: false,
          ).hasMatch(text)) {
        throw LoginRequired();
      }
      final decoded = await compute(_parsePage, (text: text, label: label));
      result ??= decoded;
      final batch = decoded['data'] as List;
      rows.addAll(batch);
      final count = int.tryParse('${decoded['count']}');
      if ((count != null && rows.length >= count) ||
          (count == null && batch.length < 100)) {
        return {
          ...result,
          'data': rows,
          ...parameters,
          'savedAt': DateTime.now().toIso8601String(),
        };
      }
      if (batch.isEmpty) throw FormatException('$label分页不完整，请重试');
    }
    throw FormatException('$label分页数量异常');
  }

  static Map<String, dynamic> _parsePage(({String text, String label}) input) {
    final (:text, :label) = input;
    final Object? decoded;
    try {
      decoded = jsonDecode(text);
    } catch (_) {
      throw FormatException('$label接口未返回有效数据，请稍后刷新');
    }
    if (decoded is! Map<String, dynamic>) throw FormatException('$label数据格式异常');
    if ('${decoded['code']}' != '0') {
      final message = '${decoded['msg'] ?? '获取$label失败'}';
      if (RegExp('登录|会话|超时|认证').hasMatch(message)) throw LoginRequired();
      throw FormatException(message);
    }
    if (decoded['data'] is! List) throw FormatException('$label列表格式异常');
    return decoded;
  }
}
