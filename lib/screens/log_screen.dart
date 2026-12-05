// lib/screens/log_screen.dart

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../models/daily_log.dart';
import '../services/storage_service.dart';
import '../services/health_service.dart';

class LogScreen extends StatefulWidget {
  final DailyLog log;
  const LogScreen({super.key, required this.log});

  @override
  State<LogScreen> createState() => _LogScreenState();
}

class _LogScreenState extends State<LogScreen> {
  final _storage = StorageService();
  final _health = HealthService();
  final _mealController = TextEditingController();

  late double _sleepHours;
  late int _exerciseMinutes;
  late int _steps;
  late double? _hrvMs;
  late int _caffeineMg;
  late double _alcoholDrinks;
  late List<ConditionEntry> _conditionEntries;

  bool _saving = false;
  bool _loadingHealth = false;

  @override
  void initState() {
    super.initState();
    _sleepHours = widget.log.sleepHours;
    _exerciseMinutes = widget.log.exerciseMinutes;
    _steps = widget.log.steps;
    _hrvMs = widget.log.hrvMs;
    _caffeineMg = widget.log.caffeineMg;
    _alcoholDrinks = widget.log.alcoholDrinks;
    _mealController.text = widget.log.mealNotes;
    _conditionEntries = List.from(widget.log.conditionEntries);
  }

  @override
  void dispose() {
    _mealController.dispose();
    super.dispose();
  }

  Future<void> _saveDailyData() async {
    setState(() => _saving = true);
    await _storage.saveLog(widget.log.copyWith(
      sleepHours: _sleepHours,
      exerciseMinutes: _exerciseMinutes,
      steps: _steps,
      hrvMs: _hrvMs,
      caffeineMg: _caffeineMg,
      alcoholDrinks: _alcoholDrinks,
      mealNotes: _mealController.text.trim(),
      conditionEntries: _conditionEntries,
    ));
    if (mounted) {
      setState(() => _saving = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('保存しました')));
    }
  }

  // HealthKitからデータを読み込む
  Future<void> _loadFromHealth() async {
    setState(() => _loadingHealth = true);

    final granted = await _health.requestPermissions();
    if (!granted) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('ヘルスケアの権限が許可されていません')),
        );
      }
      setState(() => _loadingHealth = false);
      return;
    }

    final result = await _health.fetchForDate(widget.log.date);

    setState(() {
      if (result.sleepHours != null) _sleepHours = result.sleepHours!;
      if (result.exerciseMinutes != null) _exerciseMinutes = result.exerciseMinutes!;
      if (result.steps != null) _steps = result.steps!;
      if (result.hrvMs != null) _hrvMs = result.hrvMs;
      _loadingHealth = false;
    });

    if (mounted) {
      final loaded = <String>[];
      if (result.sleepHours != null) loaded.add('睡眠');
      if (result.exerciseMinutes != null) loaded.add('運動');
      if (result.steps != null) loaded.add('歩数');
      if (result.hrvMs != null) loaded.add('HRV');

      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(loaded.isEmpty
            ? 'ヘルスケアにデータがありませんでした'
            : '${loaded.join('・')}を読み込みました'),
      ));
    }
  }

  void _showAddConditionSheet() {
    int performance = 70;
    int stress = 30;
    int mood = 70;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.only(
            left: 24, right: 24, top: 24,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 32,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(child: Column(children: [
                const Text('コンディションを記録',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 2),
                Text(DateFormat('HH:mm').format(DateTime.now()),
                    style: TextStyle(color: Colors.grey[600])),
              ])),
              const SizedBox(height: 24),
              _SheetSlider(
                label: '⚡ パフォーマンス',
                value: performance,
                color: Colors.blue,
                onChanged: (v) => setSheet(() => performance = v),
              ),
              const SizedBox(height: 16),
              _SheetSlider(
                label: '🔥 ストレス',
                value: stress,
                color: Colors.orange,
                onChanged: (v) => setSheet(() => stress = v),
                invertColor: true,
              ),
              const SizedBox(height: 16),
              _SheetSlider(
                label: '😊 気分',
                value: mood,
                color: Colors.purple,
                onChanged: (v) => setSheet(() => mood = v),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton(
                  onPressed: () async {
                    final entry = ConditionEntry(
                      id: const Uuid().v4(),
                      timestamp: DateTime.now(),
                      performanceScore: performance,
                      stressScore: stress,
                      moodScore: mood,
                    );
                    setState(() => _conditionEntries.add(entry));
                    await _storage.saveLog(widget.log.copyWith(
                      sleepHours: _sleepHours,
                      exerciseMinutes: _exerciseMinutes,
                      steps: _steps,
                      hrvMs: _hrvMs,
                      caffeineMg: _caffeineMg,
                      alcoholDrinks: _alcoholDrinks,
                      mealNotes: _mealController.text.trim(),
                      conditionEntries: _conditionEntries,
                    ));
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  child: const Text('記録する', style: TextStyle(fontSize: 16)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _deleteEntry(String id) async {
    setState(() => _conditionEntries.removeWhere((e) => e.id == id));
    await _storage.saveLog(widget.log.copyWith(conditionEntries: _conditionEntries));
  }

  Color _scoreColor(int score) {
    if (score >= 80) return Colors.green;
    if (score >= 60) return Colors.lightGreen;
    if (score >= 40) return Colors.amber;
    if (score >= 20) return Colors.orange;
    return Colors.red;
  }

  String _scoreLabel(int score) {
    if (score >= 80) return '絶好調 💪';
    if (score >= 60) return '良好 😊';
    if (score >= 40) return '普通 😐';
    if (score >= 20) return '不調 😕';
    return 'かなり不調 😞';
  }

  @override
  Widget build(BuildContext context) {
    final dateStr = DateFormat('M月d日 (E)', 'ja').format(widget.log.date);
    return Scaffold(
      appBar: AppBar(
        title: Text(dateStr),
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [

            // ===== コンディションタイムライン =====
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _SectionTitle(icon: Icons.monitor_heart, label: 'コンディション'),
                FilledButton.tonalIcon(
                  onPressed: _showAddConditionSheet,
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('追加'),
                  style: FilledButton.styleFrom(visualDensity: VisualDensity.compact),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (_conditionEntries.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text('まだ記録がありません',
                    style: TextStyle(color: Colors.grey[500])),
              )
            else
              ..._conditionEntries.reversed.map((entry) =>
                  _ConditionEntryCard(
                    entry: entry,
                    onDelete: () => _deleteEntry(entry.id),
                  )),

            const Divider(height: 32),

            // ===== HealthKit読み込み =====
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('1日の記録',
                    style: TextStyle(fontSize: 14, color: Colors.grey,
                        fontWeight: FontWeight.w600)),
                FilledButton.tonalIcon(
                  onPressed: _loadingHealth ? null : _loadFromHealth,
                  icon: _loadingHealth
                      ? const SizedBox(width: 14, height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.favorite, size: 16, color: Colors.red),
                  label: Text(_loadingHealth ? '読込中...' : 'ヘルスケアから読込'),
                  style: FilledButton.styleFrom(visualDensity: VisualDensity.compact),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // ===== HealthKitデータ表示（HRV・歩数） =====
            Row(
              children: [
                // HRV
                Expanded(
                  child: _HealthCard(
                    icon: Icons.favorite_border,
                    label: 'HRV',
                    value: _hrvMs != null
                        ? '${_hrvMs!.toStringAsFixed(1)} ms'
                        : '---',
                    color: Colors.red,
                  ),
                ),
                const SizedBox(width: 12),
                // 歩数
                Expanded(
                  child: _HealthCard(
                    icon: Icons.directions_walk,
                    label: '歩数',
                    value: _steps > 0
                        ? '${NumberFormat('#,###').format(_steps)} 歩'
                        : '---',
                    color: Colors.teal,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // ===== 手動入力項目 =====
            _SectionTitle(icon: Icons.bedtime, label: '睡眠時間'),
            const SizedBox(height: 4),
            Text('${_sleepHours.toStringAsFixed(1)} 時間',
                style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
            Slider(
              value: _sleepHours, min: 0, max: 12, divisions: 24,
              label: '${_sleepHours.toStringAsFixed(1)}h',
              onChanged: (v) => setState(() => _sleepHours = v),
            ),

            const SizedBox(height: 16),
            _SectionTitle(icon: Icons.directions_run, label: '運動時間'),
            const SizedBox(height: 4),
            Text('$_exerciseMinutes 分',
                style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
            Slider(
              value: _exerciseMinutes.toDouble(), min: 0, max: 180, divisions: 36,
              label: '$_exerciseMinutes分',
              onChanged: (v) => setState(() => _exerciseMinutes = v.round()),
            ),

            const SizedBox(height: 16),
            _SectionTitle(icon: Icons.coffee, label: 'カフェイン'),
            const SizedBox(height: 4),
            Text('$_caffeineMg mg',
                style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
            Slider(
              value: _caffeineMg.toDouble(), min: 0, max: 600, divisions: 24,
              label: '$_caffeineMg mg',
              onChanged: (v) => setState(() => _caffeineMg = (v / 25).round() * 25),
            ),
            Text('コーヒー1杯≈80mg　エナドリ1缶≈150mg',
                style: TextStyle(fontSize: 12, color: Colors.grey[600])),

            const SizedBox(height: 16),
            _SectionTitle(icon: Icons.local_bar, label: 'アルコール'),
            const SizedBox(height: 4),
            Text('${_alcoholDrinks.toStringAsFixed(1)} ドリンク',
                style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
            Slider(
              value: _alcoholDrinks, min: 0, max: 10, divisions: 20,
              label: '${_alcoholDrinks.toStringAsFixed(1)}',
              onChanged: (v) => setState(() => _alcoholDrinks = v),
            ),
            Text('ビール350ml≈1　ワイン1杯≈1.5',
                style: TextStyle(fontSize: 12, color: Colors.grey[600])),

            const SizedBox(height: 16),
            _SectionTitle(icon: Icons.restaurant, label: '食事メモ'),
            const SizedBox(height: 8),
            TextField(
              controller: _mealController,
              maxLines: 3,
              decoration: InputDecoration(
                hintText: '例：朝 - おにぎり・味噌汁、昼 - サラダチキン定食...',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                filled: true,
              ),
            ),

            const SizedBox(height: 32),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton.icon(
                onPressed: _saving ? null : _saveDailyData,
                icon: _saving
                    ? const SizedBox(width: 18, height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.save),
                label: Text(_saving ? '保存中...' : '1日の記録を保存',
                    style: const TextStyle(fontSize: 16)),
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

// HealthKitデータ表示カード
class _HealthCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;

  const _HealthCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 4),
            Text(label, style: TextStyle(fontSize: 12, color: color)),
          ]),
          const SizedBox(height: 4),
          Text(value,
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold,
                  color: color)),
        ],
      ),
    );
  }
}

class _ConditionEntryCard extends StatelessWidget {
  final ConditionEntry entry;
  final VoidCallback onDelete;
  const _ConditionEntryCard({required this.entry, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.4),
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
        child: Row(
          children: [
            Text(DateFormat('HH:mm').format(entry.timestamp),
                style: TextStyle(fontSize: 13, color: Colors.grey[600],
                    fontWeight: FontWeight.w600)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(children: [
                _ScoreRow(label: '⚡ P', value: entry.performanceScore, color: Colors.blue),
                const SizedBox(height: 4),
                _ScoreRow(label: '🔥 S', value: entry.stressScore, color: Colors.orange, invert: true),
                const SizedBox(height: 4),
                _ScoreRow(label: '😊 M', value: entry.moodScore, color: Colors.purple),
              ]),
            ),
            IconButton(
              icon: const Icon(Icons.close, size: 16),
              color: Colors.grey,
              onPressed: onDelete,
            ),
          ],
        ),
      ),
    );
  }
}

class _ScoreRow extends StatelessWidget {
  final String label;
  final int value;
  final Color color;
  final bool invert;
  const _ScoreRow({required this.label, required this.value, required this.color, this.invert = false});

  @override
  Widget build(BuildContext context) {
    final displayColor = invert
        ? Color.lerp(Colors.green, Colors.red, value / 100)!
        : Color.lerp(Colors.red, color, value / 100)!;
    return Row(children: [
      SizedBox(width: 36, child: Text(label, style: const TextStyle(fontSize: 11))),
      Expanded(child: Stack(children: [
        Container(height: 16, decoration: BoxDecoration(
            color: displayColor.withOpacity(0.15),
            borderRadius: BorderRadius.circular(4))),
        FractionallySizedBox(widthFactor: value / 100,
            child: Container(height: 16, decoration: BoxDecoration(
                color: displayColor.withOpacity(0.6),
                borderRadius: BorderRadius.circular(4)))),
      ])),
      const SizedBox(width: 6),
      SizedBox(width: 28, child: Text('$value',
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: displayColor))),
    ]);
  }
}

class _SheetSlider extends StatelessWidget {
  final String label;
  final int value;
  final Color color;
  final ValueChanged<int> onChanged;
  final bool invertColor;
  const _SheetSlider({required this.label, required this.value, required this.color,
      required this.onChanged, this.invertColor = false});

  @override
  Widget build(BuildContext context) {
    final displayColor = invertColor
        ? Color.lerp(Colors.green, Colors.red, value / 100)!
        : Color.lerp(Colors.red, color, value / 100)!;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Text(label, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
        Text('$value点', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: displayColor)),
      ]),
      Slider(
        value: value.toDouble(), min: 0, max: 100, divisions: 100,
        activeColor: displayColor,
        label: '$value',
        onChanged: (v) => onChanged(v.round()),
      ),
    ]);
  }
}

class _SectionTitle extends StatelessWidget {
  final IconData icon;
  final String label;
  const _SectionTitle({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      Icon(icon, color: Theme.of(context).colorScheme.primary, size: 20),
      const SizedBox(width: 6),
      Text(label, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
    ]);
  }
}
