// lib/screens/insights_screen.dart
//
// インサイト画面：
// - 今日のコンディション予測
// - 個人モデルの学習進捗
// - 各変数の影響度（自分にとって何が一番重要か）

import 'package:flutter/material.dart';
import '../models/daily_log.dart';
import '../services/model_service.dart';
import '../services/feature_service.dart';

class InsightsScreen extends StatefulWidget {
  final List<DailyLog> logs;
  const InsightsScreen({super.key, required this.logs});

  @override
  State<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends State<InsightsScreen> {
  final _modelService = ModelService();

  bool _loading = true;
  bool _training = false;

  ConditionModel? _model;
  ({double performance, double stress, double mood})? _todayPrediction;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    _model = await _modelService.loadModel();

    // 今日の特徴量を計算して予測
    final features = FeatureService()
        .computeForDate(DateTime.now(), widget.logs);
    if (features != null && _model != null) {
      _todayPrediction = _model!.predict(features);
    }

    setState(() => _loading = false);
  }

  Future<void> _retrain() async {
    setState(() => _training = true);
    _model = await _modelService.retrain(widget.logs);

    final features = FeatureService()
        .computeForDate(DateTime.now(), widget.logs);
    if (features != null) {
      _todayPrediction = _model!.predict(features);
    }
    setState(() => _training = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('インサイト'),
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        actions: [
          IconButton(
            icon: _training
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.model_training),
            onPressed: _training ? null : _retrain,
            tooltip: 'モデルを再学習',
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _model == null
              ? const Center(child: Text('データがありません'))
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _PersonalizationBanner(model: _model!),
                      const SizedBox(height: 20),

                      if (_todayPrediction != null) ...[
                        _PredictionCard(prediction: _todayPrediction!),
                        const SizedBox(height: 20),
                      ],

                      _FeatureImportanceSection(model: _model!),

                      const SizedBox(height: 20),
                      _SleepDebtSection(logs: widget.logs),
                    ],
                  ),
                ),
    );
  }
}

// 個人化進捗バナー
class _PersonalizationBanner extends StatelessWidget {
  final ConditionModel model;
  const _PersonalizationBanner({required this.model});

  @override
  Widget build(BuildContext context) {
    final level = model.personalizationLevel;
    final dataCount = model.dataCount;

    String message;
    Color color;
    if (dataCount < 3) {
      message = '文献ベースの初期モデルです。記録を続けると個人化されます。';
      color = Colors.grey;
    } else if (dataCount < 10) {
      message = '個人化が始まっています。あと${10 - dataCount}日で精度が上がります。';
      color = Colors.orange;
    } else if (dataCount < 30) {
      message = '個人モデルが育っています！';
      color = Colors.lightGreen;
    } else {
      message = '個人モデルが十分に学習されています。';
      color = Colors.green;
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('個人化レベル',
                  style: TextStyle(
                      fontWeight: FontWeight.w600, color: color)),
              Text('$dataCount日分のデータ',
                  style: TextStyle(fontSize: 12, color: color)),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: level,
              backgroundColor: color.withOpacity(0.2),
              valueColor: AlwaysStoppedAnimation(color),
              minHeight: 8,
            ),
          ),
          const SizedBox(height: 8),
          Text(message, style: TextStyle(fontSize: 12, color: Colors.grey[700])),
        ],
      ),
    );
  }
}

// 今日の予測カード
class _PredictionCard extends StatelessWidget {
  final ({double performance, double stress, double mood}) prediction;
  const _PredictionCard({required this.prediction});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('今日の予測',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        const SizedBox(height: 12),
        Row(
          children: [
            _PredictionCircle(
              label: '⚡ P',
              value: prediction.performance,
              color: Colors.blue,
            ),
            const SizedBox(width: 12),
            _PredictionCircle(
              label: '🔥 S',
              value: prediction.stress,
              color: Colors.orange,
              invert: true,
            ),
            const SizedBox(width: 12),
            _PredictionCircle(
              label: '😊 M',
              value: prediction.mood,
              color: Colors.purple,
            ),
          ],
        ),
      ],
    );
  }
}

class _PredictionCircle extends StatelessWidget {
  final String label;
  final double value;
  final Color color;
  final bool invert;
  const _PredictionCircle(
      {required this.label,
      required this.value,
      required this.color,
      this.invert = false});

  Color get _displayColor {
    final t = invert ? value / 100 : (100 - value) / 100;
    return Color.lerp(color, Colors.red, t * 0.5)!;
  }

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: _displayColor.withOpacity(0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _displayColor.withOpacity(0.3)),
        ),
        child: Column(
          children: [
            Text(label,
                style: TextStyle(
                    fontSize: 12, color: _displayColor)),
            const SizedBox(height: 4),
            Text(value.toStringAsFixed(0),
                style: TextStyle(
                    fontSize: 36,
                    fontWeight: FontWeight.bold,
                    color: _displayColor)),
            Text('/ 100',
                style: TextStyle(fontSize: 11, color: Colors.grey[500])),
          ],
        ),
      ),
    );
  }
}

// 特徴量重要度セクション
class _FeatureImportanceSection extends StatelessWidget {
  final ConditionModel model;
  const _FeatureImportanceSection({required this.model});

  @override
  Widget build(BuildContext context) {
    final importances = model.featureImportances();

    // パフォーマンスへの影響が大きい順にソート
    final sorted = [...importances]
      ..sort((a, b) => b.performance.abs().compareTo(a.performance.abs()));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('あなたのコンディションに影響する要因',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        Text(
          '文献ベースの初期値から個人データで補正されています',
          style: TextStyle(fontSize: 12, color: Colors.grey[600]),
        ),
        const SizedBox(height: 12),

        // ヘッダー
        Row(
          children: [
            const SizedBox(width: 90),
            _HeaderChip('⚡P', Colors.blue),
            const SizedBox(width: 4),
            _HeaderChip('🔥S', Colors.orange),
            const SizedBox(width: 4),
            _HeaderChip('😊M', Colors.purple),
          ],
        ),
        const SizedBox(height: 8),

        ...sorted.map((imp) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _ImportanceRow(importance: imp),
            )),
      ],
    );
  }
}

class _HeaderChip extends StatelessWidget {
  final String label;
  final Color color;
  const _HeaderChip(this.label, this.color);

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Center(
        child: Text(label,
            style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: color)),
      ),
    );
  }
}

class _ImportanceRow extends StatelessWidget {
  final ({String name, double performance, double stress, double mood}) importance;
  const _ImportanceRow({required this.importance});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 90,
          child: Text(
            importance.name,
            style: const TextStyle(fontSize: 12),
            maxLines: 2,
          ),
        ),
        _ImpBar(value: importance.performance, color: Colors.blue),
        const SizedBox(width: 4),
        _ImpBar(value: importance.stress, color: Colors.orange),
        const SizedBox(width: 4),
        _ImpBar(value: importance.mood, color: Colors.purple),
      ],
    );
  }
}

class _ImpBar extends StatelessWidget {
  final double value;
  final Color color;
  const _ImpBar({required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    final isPositive = value >= 0;
    final magnitude = (value.abs() / 25).clamp(0.0, 1.0);

    return Expanded(
      child: Container(
        height: 28,
        decoration: BoxDecoration(
          color: Colors.grey.withOpacity(0.1),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            // バー
            Align(
              alignment: isPositive ? Alignment.centerLeft : Alignment.centerRight,
              child: FractionallySizedBox(
                widthFactor: magnitude,
                child: Container(
                  decoration: BoxDecoration(
                    color: isPositive
                        ? color.withOpacity(0.5)
                        : Colors.red.withOpacity(0.4),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
            ),
            // 数値
            Text(
              '${value >= 0 ? '+' : ''}${value.toStringAsFixed(1)}',
              style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: isPositive ? color : Colors.red),
            ),
          ],
        ),
      ),
    );
  }
}

// 睡眠負債セクション
class _SleepDebtSection extends StatelessWidget {
  final List<DailyLog> logs;
  const _SleepDebtSection({required this.logs});

  @override
  Widget build(BuildContext context) {
    // 過去7日の睡眠負債を計算
    final now = DateTime.now();
    final past7 = logs.where((l) {
      final diff = now.difference(l.date).inDays;
      return diff >= 0 && diff < 7;
    }).toList()
      ..sort((a, b) => a.date.compareTo(b.date));

    if (past7.isEmpty) return const SizedBox.shrink();

    final debt = past7.fold<double>(
        0, (sum, l) => sum + (8.0 - l.sleepHours).clamp(0, 4));

    Color debtColor;
    String debtLabel;
    if (debt < 2) {
      debtColor = Colors.green;
      debtLabel = '良好';
    } else if (debt < 5) {
      debtColor = Colors.amber;
      debtLabel = '注意';
    } else {
      debtColor = Colors.red;
      debtLabel = '要回復';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('睡眠負債（過去7日）',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: debtColor.withOpacity(0.1),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: debtColor.withOpacity(0.3)),
          ),
          child: Row(
            children: [
              Text(
                '${debt.toStringAsFixed(1)}h',
                style: TextStyle(
                    fontSize: 40,
                    fontWeight: FontWeight.bold,
                    color: debtColor),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(debtLabel,
                        style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: debtColor,
                            fontSize: 16)),
                    Text(
                      '8時間/日を基準にした不足時間の合計。\n解消には週末の+1〜2時間が効果的。',
                      style: TextStyle(
                          fontSize: 11, color: Colors.grey[600]),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 12),

        // 直近7日の睡眠バー
        ...past7.reversed.map((log) {
          final hours = log.sleepHours;
          final isDeficit = hours < 8;
          return Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              children: [
                SizedBox(
                  width: 50,
                  child: Text(
                    '${log.date.month}/${log.date.day}',
                    style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                  ),
                ),
                Expanded(
                  child: Stack(
                    children: [
                      Container(
                        height: 22,
                        decoration: BoxDecoration(
                          color: Colors.grey.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      FractionallySizedBox(
                        widthFactor: (hours / 12).clamp(0, 1),
                        child: Container(
                          height: 22,
                          decoration: BoxDecoration(
                            color: isDeficit
                                ? Colors.orange.withOpacity(0.6)
                                : Colors.green.withOpacity(0.6),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 36,
                  child: Text(
                    '${hours.toStringAsFixed(1)}h',
                    style: TextStyle(
                        fontSize: 11,
                        color: isDeficit ? Colors.orange : Colors.green,
                        fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }
}
