// lib/models/daily_log.dart

class ConditionEntry {
  final String id;
  final DateTime timestamp;
  final int performanceScore;
  final int stressScore;
  final int moodScore;

  ConditionEntry({
    required this.id,
    required this.timestamp,
    required this.performanceScore,
    required this.stressScore,
    required this.moodScore,
  });

  factory ConditionEntry.fromJson(Map<String, dynamic> json) => ConditionEntry(
        id: json['id'],
        timestamp: DateTime.parse(json['timestamp']),
        performanceScore: json['performanceScore'] ?? 70,
        stressScore: json['stressScore'] ?? 30,
        moodScore: json['moodScore'] ?? 70,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'timestamp': timestamp.toIso8601String(),
        'performanceScore': performanceScore,
        'stressScore': stressScore,
        'moodScore': moodScore,
      };
}

class DailyLog {
  final String id;
  final DateTime date;
  final double sleepHours;
  final int exerciseMinutes;
  final int steps;           // 歩数（HealthKitから）
  final double? hrvMs;       // HRV・SDNN（HealthKitから、nullあり）
  final String mealNotes;
  final int caffeineMg;
  final double alcoholDrinks;
  final List<ConditionEntry> conditionEntries;

  DailyLog({
    required this.id,
    required this.date,
    required this.sleepHours,
    required this.exerciseMinutes,
    required this.steps,
    this.hrvMs,
    required this.mealNotes,
    required this.caffeineMg,
    required this.alcoholDrinks,
    required this.conditionEntries,
  });

  String get dateKey =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  factory DailyLog.fromJson(Map<String, dynamic> json) => DailyLog(
        id: json['id'],
        date: DateTime.parse(json['date']),
        sleepHours: (json['sleepHours'] as num).toDouble(),
        exerciseMinutes: json['exerciseMinutes'] ?? 0,
        steps: json['steps'] ?? 0,
        hrvMs: (json['hrvMs'] as num?)?.toDouble(),
        mealNotes: json['mealNotes'] ?? '',
        caffeineMg: json['caffeineMg'] ?? 0,
        alcoholDrinks: (json['alcoholDrinks'] as num?)?.toDouble() ?? 0.0,
        conditionEntries: (json['conditionEntries'] as List<dynamic>? ?? [])
            .map((e) => ConditionEntry.fromJson(e as Map<String, dynamic>))
            .toList(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'date': date.toIso8601String(),
        'sleepHours': sleepHours,
        'exerciseMinutes': exerciseMinutes,
        'steps': steps,
        'hrvMs': hrvMs,
        'mealNotes': mealNotes,
        'caffeineMg': caffeineMg,
        'alcoholDrinks': alcoholDrinks,
        'conditionEntries': conditionEntries.map((e) => e.toJson()).toList(),
      };

  DailyLog copyWith({
    double? sleepHours,
    int? exerciseMinutes,
    int? steps,
    double? hrvMs,
    String? mealNotes,
    int? caffeineMg,
    double? alcoholDrinks,
    List<ConditionEntry>? conditionEntries,
  }) =>
      DailyLog(
        id: id,
        date: date,
        sleepHours: sleepHours ?? this.sleepHours,
        exerciseMinutes: exerciseMinutes ?? this.exerciseMinutes,
        steps: steps ?? this.steps,
        hrvMs: hrvMs ?? this.hrvMs,
        mealNotes: mealNotes ?? this.mealNotes,
        caffeineMg: caffeineMg ?? this.caffeineMg,
        alcoholDrinks: alcoholDrinks ?? this.alcoholDrinks,
        conditionEntries: conditionEntries ?? this.conditionEntries,
      );
}
