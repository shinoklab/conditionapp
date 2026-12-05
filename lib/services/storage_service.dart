// lib/services/storage_service.dart
//
// データの保存・読み込みをまとめたクラス。
// 1日1レコード。同じ日付のログは上書き保存（upsert）。

import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/daily_log.dart';

class StorageService {
  static const _key = 'daily_logs';

  // 全ログを読み込む（新しい順）
  Future<List<DailyLog>> loadLogs() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_key) ?? [];
    return raw
        .map((s) => DailyLog.fromJson(jsonDecode(s)))
        .toList()
      ..sort((a, b) => b.date.compareTo(a.date));
  }

  // 今日のログを取得（なければnull）
  Future<DailyLog?> loadToday() async {
    final logs = await loadLogs();
    final today = DateTime.now();
    try {
      return logs.firstWhere((l) =>
          l.date.year == today.year &&
          l.date.month == today.month &&
          l.date.day == today.day);
    } catch (_) {
      return null;
    }
  }

  // ログを保存（同じ日付があれば上書き、なければ追加）
  Future<void> saveLog(DailyLog log) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_key) ?? [];

    final logs = raw
        .map((s) => DailyLog.fromJson(jsonDecode(s)))
        .toList();

    // 同じ日付があれば置き換え
    final idx = logs.indexWhere((l) => l.dateKey == log.dateKey);
    if (idx >= 0) {
      logs[idx] = log;
    } else {
      logs.add(log);
    }

    await prefs.setStringList(
        _key, logs.map((l) => jsonEncode(l.toJson())).toList());
  }

  // ログを削除（dateKeyで）
  Future<void> deleteLog(String dateKey) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_key) ?? [];
    final logs = raw
        .map((s) => DailyLog.fromJson(jsonDecode(s)))
        .where((l) => l.dateKey != dateKey)
        .toList();
    await prefs.setStringList(
        _key, logs.map((l) => jsonEncode(l.toJson())).toList());
  }
}
