import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/task_model.dart';
import '../providers/task_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/premium_gate.dart';

class AnalysisScreen extends StatelessWidget {
  const AnalysisScreen({super.key, required this.onEditTask});

  final ValueChanged<TaskModel> onEditTask;

  @override
  Widget build(BuildContext context) {
    return Consumer<TaskProvider>(
      builder: (context, provider, _) {
        final urgentTasks = provider.activeTasks.toList()
          ..sort((a, b) {
            final priorityComparison = b.priorityScore.compareTo(
              a.priorityScore,
            );
            if (priorityComparison != 0) {
              return priorityComparison;
            }
            return a.deadline.compareTo(b.deadline);
          });

        final priorityCounts = _PriorityCounts.fromTasks(urgentTasks);
        final courseRows = _buildCourseRows(provider.tasks);
        final analysisContent = [
          const _AnalysisHero(),
          const SizedBox(height: 14),
          _PrioritySummaryCard(counts: priorityCounts),
          if (courseRows.isNotEmpty) ...[
            const SizedBox(height: 14),
            _CourseChartCard(rows: courseRows),
          ],
          const SizedBox(height: 18),
          _UrgencySection(
            tasks: urgentTasks,
            onToggleTask: provider.toggleTaskStatus,
            onEditTask: onEditTask,
            onDeleteTask: provider.deleteTask,
          ),
        ];

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 112),
          children: provider.isPremium
              ? analysisContent
              : [
                  PremiumUpgradeCard(
                    onOpenPremium: () => showPremiumPurchaseFlow(context),
                  ),
                  const SizedBox(height: 14),
                  PremiumPreview(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: analysisContent,
                    ),
                  ),
                ],
        );
      },
    );
  }
}

class _AnalysisHero extends StatelessWidget {
  const _AnalysisHero();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: AppTheme.primaryGradient,
        borderRadius: BorderRadius.circular(AppRadii.card),
        boxShadow: AppTheme.primaryShadow,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(AppRadii.control),
            ),
            child: const Icon(
              Icons.trending_up_rounded,
              color: Colors.white,
              size: 19,
            ),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'ANALISA DEADLINE',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.8,
                  ),
                ),
                SizedBox(height: 6),
                Text(
                  'Rekomendasi dihitung dari deadline, tingkat kesulitan, dan lama tugas menunggu.',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    height: 1.35,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PrioritySummaryCard extends StatelessWidget {
  const _PrioritySummaryCard({required this.counts});

  final _PriorityCounts counts;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: AppTheme.cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Ringkasan Prioritas', style: AppTheme.sectionTitleStyle),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _PriorityPill(
                  bucket: _PriorityBucket.high,
                  count: counts.high,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _PriorityPill(
                  bucket: _PriorityBucket.medium,
                  count: counts.medium,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _PriorityPill(
                  bucket: _PriorityBucket.low,
                  count: counts.low,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PriorityPill extends StatelessWidget {
  const _PriorityPill({required this.bucket, required this.count});

  final _PriorityBucket bucket;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bucket.softColor,
        borderRadius: BorderRadius.circular(AppRadii.control),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: bucket.color,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  bucket.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: bucket.color,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            count.toString(),
            style: TextStyle(
              color: bucket.color,
              fontSize: 20,
              fontWeight: FontWeight.w700,
              height: 1,
            ),
          ),
        ],
      ),
    );
  }
}

class _CourseChartCard extends StatelessWidget {
  const _CourseChartCard({required this.rows});

  final List<_CourseChartRow> rows;

  @override
  Widget build(BuildContext context) {
    final maxTotal = rows.fold<int>(
      1,
      (value, row) => row.total > value ? row.total : value,
    );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: AppTheme.cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Tugas per Mata Kuliah',
            style: AppTheme.sectionTitleStyle,
          ),
          const SizedBox(height: 14),
          ...rows
              .take(5)
              .map(
                (row) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _CourseBarRow(row: row, maxTotal: maxTotal),
                ),
              ),
          const SizedBox(height: 2),
          const Row(
            children: [
              _LegendDot(color: AppColors.primary, label: 'Aktif'),
              SizedBox(width: 16),
              _LegendDot(color: Color(0xFFC7D2FE), label: 'Selesai'),
            ],
          ),
        ],
      ),
    );
  }
}

class _CourseBarRow extends StatelessWidget {
  const _CourseBarRow({required this.row, required this.maxTotal});

  final _CourseChartRow row;
  final int maxTotal;

  @override
  Widget build(BuildContext context) {
    final widthFactor = row.total / maxTotal;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                row.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.foreground,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              row.total.toString(),
              style: const TextStyle(
                color: AppColors.mutedForeground,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: Container(
            height: 10,
            color: AppColors.muted,
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: widthFactor,
              child: Row(
                children: [
                  if (row.active > 0)
                    Expanded(
                      flex: row.active,
                      child: Container(color: AppColors.primary),
                    ),
                  if (row.completed > 0)
                    Expanded(
                      flex: row.completed,
                      child: Container(color: const Color(0xFFC7D2FE)),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(
            color: AppColors.mutedForeground,
            fontSize: 12,
            fontWeight: FontWeight.w400,
          ),
        ),
      ],
    );
  }
}

class _UrgencySection extends StatelessWidget {
  const _UrgencySection({
    required this.tasks,
    required this.onToggleTask,
    required this.onEditTask,
    required this.onDeleteTask,
  });

  final List<TaskModel> tasks;
  final ValueChanged<TaskModel> onToggleTask;
  final ValueChanged<TaskModel> onEditTask;
  final ValueChanged<TaskModel> onDeleteTask;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          tasks.isEmpty ? 'Urgensi Tugas' : 'Urgensi Tugas (${tasks.length})',
          style: AppTheme.sectionTitleStyle,
        ),
        const SizedBox(height: 12),
        if (tasks.isEmpty)
          const _EmptyAnalysis()
        else
          ...tasks.map(
            (task) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _UrgencyTaskTile(
                task: task,
                onToggle: () => onToggleTask(task),
                onEdit: () => onEditTask(task),
                onDelete: () => onDeleteTask(task),
              ),
            ),
          ),
      ],
    );
  }
}

class _UrgencyTaskTile extends StatelessWidget {
  const _UrgencyTaskTile({
    required this.task,
    required this.onToggle,
    required this.onEdit,
    required this.onDelete,
  });

  final TaskModel task;
  final VoidCallback onToggle;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final bucket = _priorityBucket(task);
    final label = _urgencyLabel(task);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: AppTheme.cardDecoration(),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 12,
            height: 12,
            margin: const EdgeInsets.only(top: 4),
            decoration: BoxDecoration(
              color: bucket.color,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  task.judulTugas,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.foreground,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  task.mataKuliah,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.mutedForeground,
                    fontSize: 12,
                    fontWeight: FontWeight.w400,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _StatusPill(
                      label: label,
                      color: bucket.color,
                      backgroundColor: bucket.softColor,
                    ),
                    _DeadlineDistance(task: task),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            children: [
              _TileIconButton(
                tooltip: 'Tandai selesai',
                icon: Icons.check_rounded,
                color: AppColors.green,
                onPressed: onToggle,
              ),
              const SizedBox(height: 6),
              _TileIconButton(
                tooltip: 'Edit tugas',
                icon: Icons.edit_rounded,
                onPressed: onEdit,
              ),
              const SizedBox(height: 6),
              _TileIconButton(
                tooltip: 'Hapus tugas',
                icon: Icons.delete_outline_rounded,
                color: AppColors.red,
                onPressed: onDelete,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({
    required this.label,
    required this.color,
    required this.backgroundColor,
  });

  final String label;
  final Color color;
  final Color backgroundColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _DeadlineDistance extends StatelessWidget {
  const _DeadlineDistance({required this.task});

  final TaskModel task;

  @override
  Widget build(BuildContext context) {
    final isAlert = task.isOverdue || task.isDueToday;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          isAlert ? Icons.warning_amber_rounded : Icons.schedule_rounded,
          size: 13,
          color: isAlert ? AppColors.red : AppColors.mutedForeground,
        ),
        const SizedBox(width: 4),
        Text(
          _deadlineDistanceLabel(task),
          style: TextStyle(
            color: isAlert ? AppColors.red : AppColors.mutedForeground,
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

class _TileIconButton extends StatelessWidget {
  const _TileIconButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.color = AppColors.mutedForeground,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 32,
      height: 32,
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        padding: EdgeInsets.zero,
        style: IconButton.styleFrom(
          backgroundColor: AppColors.muted,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.control),
          ),
        ),
        icon: Icon(icon, size: 16, color: color),
      ),
    );
  }
}

class _EmptyAnalysis extends StatelessWidget {
  const _EmptyAnalysis();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(26),
      decoration: AppTheme.cardDecoration(),
      child: Column(
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: AppTheme.softIconDecoration(color: AppColors.greenSoft),
            child: const Icon(
              Icons.check_circle_outline_rounded,
              size: 24,
              color: AppColors.green,
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Semua tugas selesai!',
            style: TextStyle(
              color: AppColors.foreground,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Tidak ada tugas aktif untuk dianalisa.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.mutedForeground,
              fontSize: 13,
              fontWeight: FontWeight.w400,
            ),
          ),
        ],
      ),
    );
  }
}

class _PriorityCounts {
  const _PriorityCounts({
    required this.high,
    required this.medium,
    required this.low,
  });

  factory _PriorityCounts.fromTasks(List<TaskModel> tasks) {
    var high = 0;
    var medium = 0;
    var low = 0;

    for (final task in tasks) {
      switch (_priorityBucket(task)) {
        case _PriorityBucket.high:
          high++;
        case _PriorityBucket.medium:
          medium++;
        case _PriorityBucket.low:
          low++;
      }
    }

    return _PriorityCounts(high: high, medium: medium, low: low);
  }

  final int high;
  final int medium;
  final int low;
}

class _CourseChartRow {
  const _CourseChartRow({
    required this.name,
    required this.active,
    required this.completed,
  });

  final String name;
  final int active;
  final int completed;

  int get total => active + completed;
}

class _CourseAccumulator {
  int active = 0;
  int completed = 0;
}

enum _PriorityBucket { high, medium, low }

extension _PriorityBucketUi on _PriorityBucket {
  String get label {
    return switch (this) {
      _PriorityBucket.high => 'Tinggi',
      _PriorityBucket.medium => 'Sedang',
      _PriorityBucket.low => 'Rendah',
    };
  }

  Color get color {
    return switch (this) {
      _PriorityBucket.high => AppColors.red,
      _PriorityBucket.medium => AppColors.amber,
      _PriorityBucket.low => AppColors.green,
    };
  }

  Color get softColor {
    return switch (this) {
      _PriorityBucket.high => AppColors.redSoft,
      _PriorityBucket.medium => AppColors.amberSoft,
      _PriorityBucket.low => AppColors.greenSoft,
    };
  }
}

_PriorityBucket _priorityBucket(TaskModel task) {
  final minutesUntilDeadline = task.timeUntilDeadline.inMinutes;
  if (task.isOverdue ||
      minutesUntilDeadline <= 24 * 60 ||
      task.priorityScore >= 75) {
    return _PriorityBucket.high;
  }
  if (minutesUntilDeadline <= 3 * 24 * 60 || task.priorityScore >= 55) {
    return _PriorityBucket.medium;
  }
  return _PriorityBucket.low;
}

String _urgencyLabel(TaskModel task) {
  if (task.isOverdue || task.isDueToday || task.priorityScore >= 90) {
    return 'Kritis';
  }
  if (task.priorityScore >= 75) {
    return 'Mendesak';
  }
  if (task.priorityScore >= 55) {
    return 'Perlu diperhatikan';
  }
  return 'Aman';
}

String _deadlineDistanceLabel(TaskModel task) {
  final difference = task.deadline.difference(DateTime.now());
  if (difference.isNegative) {
    var days = (difference.abs().inHours / 24).ceil();
    if (days < 1) {
      days = 1;
    }
    return '$days hari lewat';
  }
  if (task.isDueToday) {
    return 'Hari ini';
  }
  if (task.isDueTomorrow) {
    return 'Besok';
  }

  var days = (difference.inHours / 24).ceil();
  if (days < 1) {
    days = 1;
  }
  return '$days hari lagi';
}

List<_CourseChartRow> _buildCourseRows(List<TaskModel> tasks) {
  final totals = <String, _CourseAccumulator>{};

  for (final task in tasks) {
    final name = task.mataKuliah.trim().isEmpty
        ? 'Tanpa mata kuliah'
        : task.mataKuliah.trim();
    final accumulator = totals.putIfAbsent(name, _CourseAccumulator.new);
    if (task.statusSelesai) {
      accumulator.completed++;
    } else {
      accumulator.active++;
    }
  }

  final rows = totals.entries
      .map(
        (entry) => _CourseChartRow(
          name: entry.key,
          active: entry.value.active,
          completed: entry.value.completed,
        ),
      )
      .toList();

  rows.sort((a, b) {
    final totalComparison = b.total.compareTo(a.total);
    if (totalComparison != 0) {
      return totalComparison;
    }
    return a.name.toLowerCase().compareTo(b.name.toLowerCase());
  });

  return rows;
}
