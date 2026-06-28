enum TaskSortOption {
  deadlineNearest('Deadline terdekat'),
  deadlineFarthest('Deadline terjauh'),
  course('Mata kuliah'),
  status('Status');

  const TaskSortOption(this.label);

  final String label;
}

class TaskModel {
  const TaskModel({
    this.id,
    required this.judulTugas,
    required this.deskripsi,
    required this.mataKuliah,
    required this.deadline,
    required this.statusSelesai,
    this.jenisTugas = 'Tugas',
    this.tingkatKesulitan = 3,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? deadline;

  final int? id;
  final String judulTugas;
  final String deskripsi;
  final String mataKuliah;
  final DateTime deadline;
  final bool statusSelesai;
  final String jenisTugas;
  final int tingkatKesulitan;
  final DateTime createdAt;

  bool get isActive => !statusSelesai;

  int get hoursUntilDeadline => deadline.difference(DateTime.now()).inHours;

  Duration get timeUntilDeadline => deadline.difference(DateTime.now());

  bool get isOverdue => isActive && deadline.isBefore(DateTime.now());

  bool get isDueToday {
    final now = DateTime.now();
    return deadline.year == now.year &&
        deadline.month == now.month &&
        deadline.day == now.day;
  }

  bool get isDueTomorrow {
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    return deadline.year == tomorrow.year &&
        deadline.month == tomorrow.month &&
        deadline.day == tomorrow.day;
  }

  bool get isDueThisWeek {
    final now = DateTime.now();
    final end = now.add(const Duration(days: 7));
    return deadline.isAfter(now) && deadline.isBefore(end);
  }

  String get badgeLabel {
    if (isOverdue) {
      return 'Terlambat';
    }
    if (isDueToday) {
      return 'Hari Ini';
    }
    if (isDueTomorrow) {
      return 'Besok';
    }
    if (isDueThisWeek) {
      return 'Minggu Ini';
    }
    return 'Aman';
  }

  String get difficultyLabel {
    return switch (tingkatKesulitan) {
      <= 1 => 'Sangat mudah',
      2 => 'Mudah',
      3 => 'Sedang',
      4 => 'Sulit',
      _ => 'Sangat sulit',
    };
  }

  double get priorityScore {
    if (statusSelesai) {
      return 0;
    }

    final urgencyScore = switch (hoursUntilDeadline) {
      < 0 => 95.0,
      <= 1 => 92.0,
      <= 3 => 84.0,
      <= 24 => 72.0,
      <= 72 => 55.0,
      <= 168 => 38.0,
      _ => 18.0,
    };
    final difficultyScore = tingkatKesulitan.clamp(1, 5) * 7.5;
    final waitingScore = DateTime.now()
        .difference(createdAt)
        .inDays
        .clamp(0, 10)
        .toDouble();

    return (urgencyScore + difficultyScore + waitingScore)
        .clamp(0, 100)
        .toDouble();
  }

  String get priorityLabel {
    final score = priorityScore;
    if (statusSelesai) {
      return 'Selesai';
    }
    if (score >= 90) {
      return 'Kerjakan sekarang';
    }
    if (score >= 75) {
      return 'Prioritas tinggi';
    }
    if (score >= 55) {
      return 'Jadwalkan hari ini';
    }
    return 'Prioritas normal';
  }

  TaskModel copyWith({
    int? id,
    String? judulTugas,
    String? deskripsi,
    String? mataKuliah,
    DateTime? deadline,
    bool? statusSelesai,
    String? jenisTugas,
    int? tingkatKesulitan,
    DateTime? createdAt,
  }) {
    return TaskModel(
      id: id ?? this.id,
      judulTugas: judulTugas ?? this.judulTugas,
      deskripsi: deskripsi ?? this.deskripsi,
      mataKuliah: mataKuliah ?? this.mataKuliah,
      deadline: deadline ?? this.deadline,
      statusSelesai: statusSelesai ?? this.statusSelesai,
      jenisTugas: jenisTugas ?? this.jenisTugas,
      tingkatKesulitan: tingkatKesulitan ?? this.tingkatKesulitan,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'title': judulTugas,
      'course': mataKuliah,
      'task_type': jenisTugas,
      'deadline': deadline.millisecondsSinceEpoch,
      'difficulty': tingkatKesulitan,
      'created_at': createdAt.millisecondsSinceEpoch,
      'notes': deskripsi,
      'is_completed': statusSelesai ? 1 : 0,
    };
  }

  factory TaskModel.fromMap(Map<String, Object?> map) {
    final deadlineMilliseconds =
        _intValue(map['deadline']) ?? DateTime.now().millisecondsSinceEpoch;
    final createdAtMilliseconds =
        _intValue(map['created_at']) ?? deadlineMilliseconds;

    return TaskModel(
      id: _intValue(map['id']),
      judulTugas: (map['title'] as String?) ??
          (map['judul_tugas'] as String?) ??
          'Tugas',
      deskripsi:
          (map['notes'] as String?) ?? (map['deskripsi'] as String?) ?? '',
      mataKuliah: (map['course'] as String?) ??
          (map['mata_kuliah'] as String?) ??
          'Mata Kuliah',
      jenisTugas: (map['task_type'] as String?) ?? 'Tugas',
      deadline: DateTime.fromMillisecondsSinceEpoch(deadlineMilliseconds),
      tingkatKesulitan: _intValue(map['difficulty']) ?? 3,
      createdAt: DateTime.fromMillisecondsSinceEpoch(createdAtMilliseconds),
      statusSelesai:
          _boolValue(map['is_completed']) ??
          _boolValue(map['status_selesai']) ??
          false,
    );
  }

  static int? _intValue(Object? value) {
    if (value is int) {
      return value;
    }
    if (value is num) {
      return value.toInt();
    }
    if (value is String) {
      return int.tryParse(value);
    }
    return null;
  }

  static bool? _boolValue(Object? value) {
    if (value is bool) {
      return value;
    }
    if (value is int) {
      return value == 1;
    }
    if (value is num) {
      return value.toInt() == 1;
    }
    if (value is String) {
      final normalized = value.trim().toLowerCase();
      if (normalized == 'true' || normalized == '1') {
        return true;
      }
      if (normalized == 'false' || normalized == '0') {
        return false;
      }
    }
    return null;
  }
}
