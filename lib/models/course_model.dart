class CourseModel {
  CourseModel({
    this.id,
    required this.name,
    this.lecturer = '',
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  final int? id;
  final String name;
  final String lecturer;
  final DateTime createdAt;

  CourseModel copyWith({
    int? id,
    String? name,
    String? lecturer,
    DateTime? createdAt,
  }) {
    return CourseModel(
      id: id ?? this.id,
      name: name ?? this.name,
      lecturer: lecturer ?? this.lecturer,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'name': name,
      'lecturer': lecturer,
      'created_at': createdAt.millisecondsSinceEpoch,
    };
  }

  factory CourseModel.fromMap(Map<String, Object?> map) {
    return CourseModel(
      id: _intValue(map['id']),
      name: (map['name'] as String?) ?? 'Mata Kuliah',
      lecturer: (map['lecturer'] as String?) ?? '',
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        _intValue(map['created_at']) ?? DateTime.now().millisecondsSinceEpoch,
      ),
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
}
