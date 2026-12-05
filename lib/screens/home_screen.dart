// lib/screens/home_screen.dart

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../models/daily_log.dart';
import '../services/storage_service.dart';
import '../services/model_service.dart';
import 'log_screen.dart';
import 'insights_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _storage = StorageService();
  final _modelService = ModelService();
  List<DailyLog> _logs = [];
  bool _loading = true;
  int _tabIndex = 0;

  @override
  void initState() {
    super.initState();
    _loadLogs();
  }

  Future<void> _loadLogs() async {
    setState(() => _loading = true);
    final logs = await _storage.loadLogs();
    setState(() {
      _logs = logs;
      _loading = false;
    });
    // ログ読み込み後にモデルを再学習
    if (logs.isNotEmpty) _modelService.retrain(logs);
  }

  Future<void> _openToday() async {
    await _openDate(DateTime.now());
  }

  Future<void> _openDate(DateTime date) async {
    final logs = await _storage.loadLogs();
    DailyLog? existing;
    try {
      existing = logs.firstWhere((l) =>
          l.date.year == date.year &&
          l.date.month == date.month &&
          l.date.day == date.day);
    } catch (_) {}

    existing ??= DailyLog(
      id: const Uuid().v4(),
      date: date,
      sleepHours: 7.0,
      exerciseMinutes: 0,
      steps: 0,
      mealNotes: '',
      caffeineMg: 0,
      alcoholDrinks: 0,
      conditionEntries: [],
    );
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => LogScreen(log: existing!)),
    );
    _loadLogs();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now().subtract(const Duration(days: 1)),
      firstDate: DateTime.now().subtract(const Duration(days: 90)),
      lastDate: DateTime.now(),
      helpText: '記録する日を選んでください',
    );
    if (picked == null) return;
    await _openDate(picked);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('コンディション記録'),
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadLogs),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _tabIndex == 0
              ? _LogListView(
                  logs: _logs,
                  onOpenToday: _openToday,
                  onTapLog: (log) async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => LogScreen(log: log)),
                    );
                    _loadLogs();
                  },
                  onDeleteLog: (log) async {
                    await _storage.deleteLog(log.dateKey);
                    _loadLogs();
                  },
                )
              : InsightsScreen(logs: _logs),
      floatingActionButton: _tabIndex == 0
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 過去の日付を選んで記録
                FloatingActionButton(
                  heroTag: 'pickDate',
                  onPressed: _pickDate,
                  mini: true,
                  tooltip: '過去の日を記録',
                  child: const Icon(Icons.calendar_month),
                ),
                const SizedBox(height: 12),
                // 今日を記録
                FloatingActionButton.extended(
                  heroTag: 'today',
                  onPressed: _openToday,
                  icon: const Icon(Icons.today),
                  label: const Text('今日を記録'),
                ),
              ],
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (i) => setState(() => _tabIndex = i),
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.list_alt), label: '記録'),
          NavigationDestination(
              icon: Icon(Icons.insights), label: 'インサイト'),
        ],
      ),
    );
  }
}

// ログ一覧View
class _LogListView extends StatelessWidget {
  final List<DailyLog> logs;
  final VoidCallback onOpenToday;
  final void Function(DailyLog) onTapLog;
  final void Function(DailyLog) onDeleteLog;

  const _LogListView({
    required this.logs,
    required this.onOpenToday,
    required this.onTapLog,
    required this.onDeleteLog,
  });

  @override
  Widget build(BuildContext context) {
    if (logs.isEmpty) return _EmptyState();
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: logs.length,
      itemBuilder: (context, index) {
        final log = logs[index];
        return _DayCard(
          log: log,
          onTap: () => onTapLog(log),
          onDelete: () => onDeleteLog(log),
        );
      },
    );
  }
}

class _DayCard extends StatelessWidget {
  final DailyLog log;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  const _DayCard({required this.log, required this.onTap, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final dateStr = DateFormat('M月d日 (E)', 'ja').format(log.date);
    final entries = log.conditionEntries;

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(dateStr,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.primary,
                          fontWeight: FontWeight.w600,
                          fontSize: 15)),
                  IconButton(
                    icon: const Icon(Icons.delete_outline, size: 20),
                    color: Colors.grey,
                    onPressed: () => showDialog(
                      context: context,
                      builder: (_) => AlertDialog(
                        title: const Text('削除しますか？'),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(context),
                              child: const Text('キャンセル')),
                          FilledButton(
                              onPressed: () {
                                Navigator.pop(context);
                                onDelete();
                              },
                              child: const Text('削除')),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              if (entries.isEmpty)
                Text('コンディション未記録',
                    style: TextStyle(color: Colors.grey[400], fontSize: 13))
              else
                ...entries.reversed.map((e) => Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 44,
                            child: Text(
                              DateFormat('HH:mm').format(e.timestamp),
                              style: TextStyle(
                                  fontSize: 12, color: Colors.grey[600]),
                            ),
                          ),
                          const SizedBox(width: 8),
                          _ScoreBadge(label: '⚡', value: e.performanceScore, color: Colors.blue),
                          const SizedBox(width: 4),
                          _ScoreBadge(label: '🔥', value: e.stressScore, color: Colors.orange, invert: true),
                          const SizedBox(width: 4),
                          _ScoreBadge(label: '😊', value: e.moodScore, color: Colors.purple),
                        ],
                      ),
                    )),
              const SizedBox(height: 8),
              Row(
                children: [
                  _Mini(icon: Icons.bedtime, value: '${log.sleepHours.toStringAsFixed(1)}h'),
                  _Mini(icon: Icons.directions_run, value: '${log.exerciseMinutes}分'),
                  _Mini(icon: Icons.coffee, value: '${log.caffeineMg}mg'),
                  _Mini(icon: Icons.local_bar, value: '${log.alcoholDrinks.toStringAsFixed(1)}杯'),
                ],
              ),
              if (log.hrvMs != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(
                    children: [
                      const Icon(Icons.favorite_border, size: 13, color: Colors.red),
                      const SizedBox(width: 4),
                      Text('HRV ${log.hrvMs!.toStringAsFixed(1)}ms',
                          style: const TextStyle(fontSize: 12, color: Colors.red)),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ScoreBadge extends StatelessWidget {
  final String label;
  final int value;
  final Color color;
  final bool invert;
  const _ScoreBadge({required this.label, required this.value, required this.color, this.invert = false});

  @override
  Widget build(BuildContext context) {
    final displayColor = invert
        ? Color.lerp(Colors.green, Colors.red, value / 100)!
        : Color.lerp(Colors.red, color, value / 100)!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: displayColor.withOpacity(0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: displayColor.withOpacity(0.3)),
      ),
      child: Text('$label $value',
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: displayColor)),
    );
  }
}

class _Mini extends StatelessWidget {
  final IconData icon;
  final String value;
  const _Mini({required this.icon, required this.value});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Row(children: [
        Icon(icon, size: 13, color: Colors.grey),
        const SizedBox(width: 2),
        Text(value, style: const TextStyle(fontSize: 12, color: Colors.grey)),
      ]),
    );
  }
}

class _EmptyState extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Text('📋', style: TextStyle(fontSize: 64)),
          const SizedBox(height: 16),
          const Text('まだ記録がありません',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text('「今日を記録」から始めましょう',
              style: TextStyle(fontSize: 14, color: Colors.grey[600])),
        ],
      ),
    );
  }
}
