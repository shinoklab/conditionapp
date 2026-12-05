// lib/services/health_service.dart
//
// HealthKitからHRV・睡眠・歩数・運動を読み込むサービス。

import 'package:health/health.dart';

class HealthResult {
  final double? sleepHours;
  final int? steps;
  final int? exerciseMinutes;
  final double? hrvMs; // HRV（SDNN, ミリ秒）

  HealthResult({
    this.sleepHours,
    this.steps,
    this.exerciseMinutes,
    this.hrvMs,
  });
}

class HealthService {
  final _health = Health();

  // 読み込む項目
  static const _types = [
    HealthDataType.SLEEP_ASLEEP,
    HealthDataType.STEPS,
    HealthDataType.EXERCISE_TIME,
    HealthDataType.HEART_RATE_VARIABILITY_SDNN,
  ];

  // 権限をリクエスト
  Future<bool> requestPermissions() async {
    final permissions = _types.map((_) => HealthDataAccess.READ).toList();
    return await _health.requestAuthorization(_types, permissions: permissions);
  }

  // 指定日のデータを読み込む
  Future<HealthResult> fetchForDate(DateTime date) async {
    // 対象日の0時〜翌0時
    final start = DateTime(date.year, date.month, date.day);
    final end = start.add(const Duration(days: 1));

    // 睡眠は前日22時〜当日12時で取る（夜をまたぐため）
    final sleepStart = start.subtract(const Duration(hours: 2));
    final sleepEnd = DateTime(date.year, date.month, date.day, 12);

    try {
      // 睡眠
      final sleepData = await _health.getHealthDataFromTypes(
        types: [HealthDataType.SLEEP_ASLEEP],
        startTime: sleepStart,
        endTime: sleepEnd,
      );
      final sleepMinutes = sleepData.fold<double>(0, (sum, e) {
        final val = (e.value as NumericHealthValue).numericValue.toDouble();
        return sum + val;
      });

      // 歩数（重複カウント防止: Apple Watchを優先、なければiPhoneのみ）
      final stepsData = await _health.getHealthDataFromTypes(
        types: [HealthDataType.STEPS],
        startTime: start,
        endTime: end,
      );

      // ソースごとに分けて、Apple Watch優先で合算
      // Apple Watchのソース名は "com.apple.health" ではなく Watch由来のものを優先
      final watchSteps = stepsData.where((e) =>
          e.sourceName.toLowerCase().contains('watch') ||
          e.sourceId.toLowerCase().contains('watch'));
      final phoneSteps = stepsData.where((e) =>
          !e.sourceName.toLowerCase().contains('watch') &&
          !e.sourceId.toLowerCase().contains('watch'));

      int steps;
      if (watchSteps.isNotEmpty) {
        // Apple Watchデータがあればそちらだけを使う
        steps = watchSteps.fold<int>(0, (sum, e) =>
            sum + (e.value as NumericHealthValue).numericValue.toInt());
      } else {
        // なければiPhone分のみ
        steps = phoneSteps.fold<int>(0, (sum, e) =>
            sum + (e.value as NumericHealthValue).numericValue.toInt());
      }

      // 運動時間
      final exerciseData = await _health.getHealthDataFromTypes(
        types: [HealthDataType.EXERCISE_TIME],
        startTime: start,
        endTime: end,
      );
      final exerciseMinutes = exerciseData.fold<int>(0, (sum, e) {
        final val = (e.value as NumericHealthValue).numericValue.toInt();
        return sum + val;
      });

      // HRV（最新の値を使う）
      final hrvData = await _health.getHealthDataFromTypes(
        types: [HealthDataType.HEART_RATE_VARIABILITY_SDNN],
        startTime: start,
        endTime: end,
      );
      double? hrv;
      if (hrvData.isNotEmpty) {
        // 当日の平均を使う
        final sum = hrvData.fold<double>(0, (s, e) =>
            s + (e.value as NumericHealthValue).numericValue.toDouble());
        hrv = sum / hrvData.length;
      }

      return HealthResult(
        sleepHours: sleepMinutes > 0 ? sleepMinutes / 60 : null,
        steps: steps > 0 ? steps : null,
        exerciseMinutes: exerciseMinutes > 0 ? exerciseMinutes : null,
        hrvMs: hrv,
      );
    } catch (e) {
      return HealthResult(); // エラー時は空を返す
    }
  }
}
