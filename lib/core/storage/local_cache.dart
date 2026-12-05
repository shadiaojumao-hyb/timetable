import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class LocalCache {
  const LocalCache();

  Future<String?> readText(String key) async =>
      (await SharedPreferences.getInstance()).getString(key);

  Future<Map<String, dynamic>?> readMap(String key) async {
    final raw = await readText(key);
    if (raw == null) return null;
    return raw.length >= 128 * 1024
        ? compute(_decodeMap, raw)
        : _decodeMap(raw);
  }

  static Map<String, dynamic> _decodeMap(String raw) =>
      jsonDecode(raw) as Map<String, dynamic>;

  Future<void> writeText(String key, String value, {DateTime? now}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, value);
    await prefs.setInt(
      '$key.updated',
      (now ?? DateTime.now()).millisecondsSinceEpoch,
    );
    if (key == examCacheKey) examCacheRevision.value++;
  }

  Future<void> writeMap(String key, Map<String, dynamic> value) =>
      writeText(key, jsonEncode(value));

  Future<bool> isStale(
    String key,
    Duration maxAge, {
    DateTime? now,
    Object? legacySavedAt,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final timestamp = prefs.get('$key.updated');
    final savedAt = timestamp is int
        ? DateTime.fromMillisecondsSinceEpoch(timestamp)
        : legacySavedAt is String
        ? DateTime.tryParse(legacySavedAt)
        : null;
    // Undated legacy snapshots stay available until a manual refresh.
    return savedAt != null &&
        (now ?? DateTime.now()).difference(savedAt) >= maxAge;
  }

  Future<void> remove(String key) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(key);
    await prefs.remove('$key.updated');
    if (key == examCacheKey) examCacheRevision.value++;
  }
}

const gradeCacheKey = 'exam_grades_v1';
const examCacheKey = 'exam_times_v1';
const trainingPlanCacheKey = 'training_plan_v1';
const academicCacheAccountKey = 'exam_cache_account';
final academicCacheRevision = ValueNotifier(0);
final examCacheRevision = ValueNotifier(0);
Future<void>? _pendingAccountChange;

Future<bool> bindAcademicCache(String account) {
  final previous = _pendingAccountChange;
  final change = previous == null
      ? _bindAcademicCache(account)
      : previous.then((_) => _bindAcademicCache(account));
  late final Future<void> completion;
  void clear() {
    if (identical(_pendingAccountChange, completion)) {
      _pendingAccountChange = null;
    }
  }

  completion = change.then<void>(
    (_) => clear(),
    onError: (Object _, StackTrace _) => clear(),
  );
  _pendingAccountChange = completion;
  return change;
}

Future<bool> _bindAcademicCache(String account) async {
  final prefs = await SharedPreferences.getInstance();
  if (prefs.getString(academicCacheAccountKey) == account) return false;
  const cache = LocalCache();
  for (final key in [gradeCacheKey, examCacheKey, trainingPlanCacheKey]) {
    await cache.remove(key);
  }
  await prefs.setString(academicCacheAccountKey, account);
  academicCacheRevision.value++;
  return true;
}
