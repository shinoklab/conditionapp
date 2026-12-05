// lib/services/feature_service.dart
//
// 生のDailyLogリストから機械学習用の特徴量ベクトルを計算する。
// 遅延特徴（昨日・一昨日の睡眠）や睡眠負債などを導出する。

import '../models/daily_log.dart';

/// 1日分の特徴量ベクトル（正規化済み）
class DayFeatures {
  final double sleep0;      // 今日の睡眠時間 / 8h
  final double sleep1;      // 昨日の睡眠時間 / 8h（なければ平均値0.875）
  final double sleep2;      // 一昨日の睡眠時間 / 8h
  final double sleepDebt;   // 睡眠負債: 過去7日間の不足合計 / 14h（最大2h/日×7日）
  final double hrv;         // HRV / 60ms（健康な成人の目安）
  final double exercise;    // 運動時間 / 60分
  final double caffeine;    // カフェイン / 200mg
  final double alcohol;     // アルコール / 3ドリンク
  final double steps;       // 歩数 / 8000歩

  const DayFeatures({
    required this.sleep0,
    required this.sleep1,
    required this.sleep2,
    required this.sleepDebt,
    required this.hrv,
    required this.exercise,
    required this.caffeine,
    required this.alcohol,
    required this.steps,
  });

  /// モデルに渡すベクトル（バイアス項を先頭に含む）
  List<double> toVector() => [
        1.0, // バイアス項
        sleep0,
        sleep1,
        sleep2,
        sleepDebt,
        hrv,
        exercise,
        caffeine,
        alcohol,
        steps,
      ];

  static const featureNames = [
    'バイアス',
    '睡眠（今日）',
    '睡眠（昨日）',
    '睡眠（一昨日）',
    '睡眠負債',
    'HRV',
    '運動',
    'カフェイン',
    'アルコール',
    '歩数',
  ];
}

class FeatureService {
  static const _refSleep = 8.0;
  static const _refHrv = 60.0;
  static const _refExercise = 60.0;
  static const _refCaffeine = 200.0;
  static const _refAlcohol = 3.0;
  static const _refSteps = 8000.0;
  static const _maxSleepDebt = 14.0; // 2h/日×7日

  /// ログリストから指定日の特徴量を計算する
  /// logsは新しい順でもOK（内部でソートする）
  DayFeatures? computeForDate(DateTime date, List<DailyLog> logs) {
    // 日付でソート（古い順）
    final sorted = [...logs]..sort((a, b) => a.date.compareTo(b.date));

    // 対象日のログを探す
    final todayIdx = sorted.indexWhere((l) => _sameDay(l.date, date));
    if (todayIdx < 0) return null;

    final today = sorted[todayIdx];
    final yesterday = todayIdx > 0 ? sorted[todayIdx - 1] : null;
    final dayBefore = todayIdx > 1 ? sorted[todayIdx - 2] : null;

    // 昨日・一昨日が本当に前日かチェック
    final yestLog = (yesterday != null &&
            _dayDiff(today.date, yesterday.date) == 1)
        ? yesterday
        : null;
    final dbLog = (dayBefore != null &&
            _dayDiff(today.date, dayBefore.date) == 2)
        ? dayBefore
        : null;

    // 睡眠負債: 過去7日間の(8h - 実睡眠)の合計（負にはならない）
    final past7 = sorted
        .where((l) =>
            _dayDiff(today.date, l.date) >= 1 &&
            _dayDiff(today.date, l.date) <= 7)
        .toList();
    final debt = past7.fold<double>(
        0, (sum, l) => sum + (_refSleep - l.sleepHours).clamp(0, 4));

    // HRVはnullの場合、中立値（60ms相当→0.0正規化）を使う
    final hrv = today.hrvMs ?? _refHrv;

    return DayFeatures(
      sleep0: (today.sleepHours / _refSleep).clamp(0, 2),
      sleep1: yestLog != null
          ? (yestLog.sleepHours / _refSleep).clamp(0, 2)
          : 1.0, // データなし→中立
      sleep2: dbLog != null
          ? (dbLog.sleepHours / _refSleep).clamp(0, 2)
          : 1.0,
      sleepDebt: (debt / _maxSleepDebt).clamp(0, 1),
      hrv: (hrv / _refHrv).clamp(0, 3),
      exercise: (today.exerciseMinutes / _refExercise).clamp(0, 3),
      caffeine: (today.caffeineMg / _refCaffeine).clamp(0, 4),
      alcohol: (today.alcoholDrinks / _refAlcohol).clamp(0, 4),
      steps: (today.steps / _refSteps).clamp(0, 3),
    );
  }

  /// ConditionEntryから教師ラベルを計算（エントリの平均）
  static ({double performance, double stress, double mood})?
      extractLabels(DailyLog log) {
    if (log.conditionEntries.isEmpty) return null;
    final n = log.conditionEntries.length.toDouble();
    return (
      performance: log.conditionEntries
              .map((e) => e.performanceScore.toDouble())
              .reduce((a, b) => a + b) /
          n,
      stress: log.conditionEntries
              .map((e) => e.stressScore.toDouble())
              .reduce((a, b) => a + b) /
          n,
      mood: log.conditionEntries
              .map((e) => e.moodScore.toDouble())
              .reduce((a, b) => a + b) /
          n,
    );
  }

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  int _dayDiff(DateTime later, DateTime earlier) {
    final l = DateTime(later.year, later.month, later.day);
    final e = DateTime(earlier.year, earlier.month, earlier.day);
    return l.difference(e).inDays;
  }
}
