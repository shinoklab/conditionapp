// lib/services/model_service.dart
//
// ベイズ線形回帰モデル。
//
// [設計]
// 各ターゲット（パフォーマンス・ストレス・気分）ごとに独立した線形モデルを持つ。
// 重みの事前分布は文献ベース（例: HRVはストレスと強い負の相関）。
// データが増えるにつれて事後分布がデータに引き寄せられる（ベイズ更新）。
//
// 更新式（座標ごとの解析的ベイズ更新の近似）:
//   posterior_w = (λ₀ × prior_w + n × data_w) / (λ₀ + n)
//
// λ₀ = prior_strength: 事前分布の強さ（仮想的なデータ点数に相当）
// データが少ない時はprior_wが支配的、増えるとdata_wが支配的になる。

import 'dart:convert';
import 'dart:math';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/daily_log.dart';
import 'feature_service.dart';

// =============================================================================
// 文献ベースの事前分布
// 重みは「特徴量が1単位増えたときのスコア変化（0-100スケール）」
// =============================================================================
const _priorStrength = 10.0; // 10日分のデータに相当する事前確信度

// 特徴量の順: [bias, sleep0, sleep1, sleep2, sleepDebt, hrv, exercise, caffeine, alcohol, steps]
const _performancePrior = [
  50.0,  // バイアス（基準スコア）
  18.0,  // 睡眠今日: 強正（よく寝ると高パフォーマンス）
  10.0,  // 睡眠昨日: 中程度
  5.0,   // 睡眠一昨日: 弱め
  -12.0, // 睡眠負債: 負（借金が溜まると下がる）
  15.0,  // HRV: 正（自律神経が整っているほど高パフォーマンス）
  10.0,  // 運動: 正
  5.0,   // カフェイン: 弱正（短期的覚醒効果）
  -15.0, // アルコール: 負（翌日のパフォーマンス低下）
  5.0,   // 歩数: 弱正
];

const _stressPrior = [
  35.0,  // バイアス（基準ストレスレベル）
  -15.0, // 睡眠今日: 負（よく寝るとストレス低減）
  -8.0,  // 睡眠昨日
  -4.0,  // 睡眠一昨日
  12.0,  // 睡眠負債: 正（借金があるとストレス増）
  -22.0, // HRV: 強負（HRVはストレスの最良の客観指標）
  -10.0, // 運動: 負（運動はストレス低減）
  10.0,  // カフェイン: 正（過剰摂取でストレス増）
  8.0,   // アルコール: 正（翌日のストレス増加）
  -5.0,  // 歩数: 弱負
];

const _moodPrior = [
  55.0,  // バイアス
  14.0,  // 睡眠今日
  8.0,   // 睡眠昨日
  4.0,   // 睡眠一昨日
  -10.0, // 睡眠負債
  12.0,  // HRV
  18.0,  // 運動: 強正（運動は気分に最も効く）
  -2.0,  // カフェイン: ほぼ中立
  -12.0, // アルコール: 負
  8.0,   // 歩数: 正（アクティブだと気分が良い）
];

// =============================================================================
// モデル本体
// =============================================================================

class ConditionModel {
  // 事後平均（これが予測に使われる重み）
  List<double> performanceWeights;
  List<double> stressWeights;
  List<double> moodWeights;

  // 学習済みデータ数
  int dataCount;

  ConditionModel({
    List<double>? performanceWeights,
    List<double>? stressWeights,
    List<double>? moodWeights,
    this.dataCount = 0,
  })  : performanceWeights = performanceWeights ?? List.from(_performancePrior),
        stressWeights = stressWeights ?? List.from(_stressPrior),
        moodWeights = moodWeights ?? List.from(_moodPrior);

  // 予測
  double _predict(List<double> weights, List<double> features) {
    double sum = 0;
    for (int i = 0; i < weights.length; i++) {
      sum += weights[i] * features[i];
    }
    return sum.clamp(0, 100);
  }

  ({double performance, double stress, double mood}) predict(DayFeatures features) {
    final f = features.toVector();
    return (
      performance: _predict(performanceWeights, f),
      stress: _predict(stressWeights, f),
      mood: _predict(moodWeights, f),
    );
  }

  // ベイズ更新（1データポイントを学習）
  void update(DayFeatures features, double targetPerformance,
      double targetStress, double targetMood) {
    final f = features.toVector();
    dataCount++;

    // 事後平均の解析的更新（座標ごとの近似）
    // 各重みを独立に更新（真のベイズ更新の近似だが実用上十分）
    final n = dataCount.toDouble();
    final lambda = _priorStrength;

    for (int i = 0; i < f.length; i++) {
      // データからの「この特徴量の寄与」を推定
      // 残差を特徴量で割った値をデータ由来の重み推定として使う
      final predP = _predict(performanceWeights, f);
      final predS = _predict(stressWeights, f);
      final predM = _predict(moodWeights, f);

      final featureScale = f[i].abs() > 0.01 ? f[i] : 0.01;

      final dataWP = performanceWeights[i] +
          (targetPerformance - predP) * f[i] / (f[i] * f[i] + 1e-6);
      final dataWS = stressWeights[i] +
          (targetStress - predS) * f[i] / (f[i] * f[i] + 1e-6);
      final dataWM = moodWeights[i] +
          (targetMood - predM) * f[i] / (f[i] * f[i] + 1e-6);

      // ベイズ更新: posterior = (λ×prior + n×data) / (λ+n)
      performanceWeights[i] =
          (lambda * _performancePrior[i] + n * dataWP) / (lambda + n);
      stressWeights[i] =
          (lambda * _stressPrior[i] + n * dataWS) / (lambda + n);
      moodWeights[i] =
          (lambda * _moodPrior[i] + n * dataWM) / (lambda + n);
    }
  }

  /// 各特徴量の重要度（絶対値、バイアス除く）
  List<({String name, double performance, double stress, double mood})>
      featureImportances() {
    final names = DayFeatures.featureNames.skip(1).toList(); // バイアス除く
    return List.generate(names.length, (i) {
      final j = i + 1; // バイアスをスキップ
      return (
        name: names[i],
        performance: performanceWeights[j],
        stress: stressWeights[j],
        mood: moodWeights[j],
      );
    });
  }

  // 事前分布からどれだけ個人化されたか（0=prior, 1=fully personalized）
  double get personalizationLevel =>
      (dataCount / (dataCount + _priorStrength)).clamp(0, 1);

  // JSON保存
  Map<String, dynamic> toJson() => {
        'performanceWeights': performanceWeights,
        'stressWeights': stressWeights,
        'moodWeights': moodWeights,
        'dataCount': dataCount,
      };

  factory ConditionModel.fromJson(Map<String, dynamic> json) => ConditionModel(
        performanceWeights: (json['performanceWeights'] as List).cast<double>(),
        stressWeights: (json['stressWeights'] as List).cast<double>(),
        moodWeights: (json['moodWeights'] as List).cast<double>(),
        dataCount: json['dataCount'],
      );
}

// =============================================================================
// モデルサービス（保存・学習・予測を統括）
// =============================================================================

class ModelService {
  static const _modelKey = 'condition_model';
  final _featureService = FeatureService();

  Future<ConditionModel> loadModel() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_modelKey);
    if (raw == null) return ConditionModel();
    try {
      return ConditionModel.fromJson(jsonDecode(raw));
    } catch (_) {
      return ConditionModel();
    }
  }

  Future<void> saveModel(ConditionModel model) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_modelKey, jsonEncode(model.toJson()));
  }

  // 全ログでモデルを再学習（ゼロから）
  Future<ConditionModel> retrain(List<DailyLog> logs) async {
    final model = ConditionModel(); // priorsから再スタート

    // 古い順に学習
    final sorted = [...logs]..sort((a, b) => a.date.compareTo(b.date));

    for (final log in sorted) {
      final features = _featureService.computeForDate(log.date, logs);
      final labels = FeatureService.extractLabels(log);
      if (features == null || labels == null) continue;

      model.update(
        features,
        labels.performance,
        labels.stress,
        labels.mood,
      );
    }

    await saveModel(model);
    return model;
  }

  // 今日の予測を返す（モデルをロードして予測するだけ）
  Future<({double performance, double stress, double mood})?> predictToday(
      List<DailyLog> logs) async {
    final model = await loadModel();
    final today = DateTime.now();
    final features = _featureService.computeForDate(today, logs);
    if (features == null) return null;
    return model.predict(features);
  }
}
