import 'package:flutter/material.dart';

import '../models/task_model.dart';
import '../theme/app_theme.dart';

class TaskCard extends StatelessWidget {
  const TaskCard({
    super.key,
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
    final isDone = task.statusSelesai;
    final priorityChip = _PriorityChipData.fromDeadline(task.deadline);

    return AnimatedOpacity(
      duration: const Duration(milliseconds: 180),
      opacity: isDone ? 0.68 : 1,
      child: Container(
        padding: const EdgeInsets.fromLTRB(18, 18, 16, 18),
        decoration: AppTheme.cardDecoration(),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _TaskCheckButton(
              isDone: isDone,
              onTap: onToggle,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    task.judulTugas,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: isDone
                          ? AppColors.mutedForeground
                          : AppColors.foreground,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      height: 1.25,
                      decoration: isDone ? TextDecoration.lineThrough : null,
                      decorationColor: AppColors.mutedForeground,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _Pill(
                        text: task.mataKuliah,
                        foregroundColor: AppColors.primary,
                        backgroundColor: AppColors.primarySoft,
                      ),
                      _Pill(
                        text: priorityChip.label,
                        foregroundColor: priorityChip.foregroundColor,
                        backgroundColor: priorityChip.backgroundColor,
                        borderColor: priorityChip.borderColor,
                      ),
                    ],
                  ),
                  const SizedBox(height: 9),
                  Text(
                    'Deadline: ${_formatDeadlineDate(task.deadline)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.mutedForeground,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            _ActionIcon(
              tooltip: 'Edit tugas',
              icon: Icons.edit_rounded,
              onPressed: onEdit,
            ),
            const SizedBox(width: 8),
            _ActionIcon(
              tooltip: 'Hapus tugas',
              icon: Icons.delete_outline_rounded,
              iconColor: AppColors.red,
              onPressed: onDelete,
            ),
          ],
        ),
      ),
    );
  }
}

class _TaskCheckButton extends StatelessWidget {
  const _TaskCheckButton({
    required this.isDone,
    required this.onTap,
  });

  final bool isDone;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      checked: isDone,
      label: isDone ? 'Tandai belum selesai' : 'Tandai selesai',
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          width: 28,
          height: 28,
          margin: const EdgeInsets.only(top: 2),
          decoration: BoxDecoration(
            color: isDone ? AppColors.primary : Colors.white,
            shape: BoxShape.circle,
            border: Border.all(
              color: isDone ? AppColors.primary : AppColors.border,
              width: 1.5,
            ),
          ),
          child: isDone
              ? const Icon(
                  Icons.check_rounded,
                  size: 18,
                  color: Colors.white,
                )
              : null,
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.text,
    required this.foregroundColor,
    required this.backgroundColor,
    this.borderColor,
  });

  final String text;
  final Color foregroundColor;
  final Color backgroundColor;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(AppRadii.chip),
        border: borderColor == null ? null : Border.all(color: borderColor!),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 190),
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: foregroundColor,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _ActionIcon extends StatelessWidget {
  const _ActionIcon({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.iconColor = AppColors.mutedForeground,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 36,
      height: 36,
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        padding: EdgeInsets.zero,
        style: IconButton.styleFrom(
          backgroundColor: AppColors.muted,
          shape: const CircleBorder(),
        ),
        icon: Icon(icon, size: 18, color: iconColor),
      ),
    );
  }
}

class _PriorityChipData {
  const _PriorityChipData({
    required this.label,
    required this.foregroundColor,
    required this.backgroundColor,
    required this.borderColor,
  });

  final String label;
  final Color foregroundColor;
  final Color backgroundColor;
  final Color borderColor;

  factory _PriorityChipData.fromDeadline(DateTime deadline) {
    final timeUntilDeadline = deadline.difference(DateTime.now());

    if (timeUntilDeadline <= const Duration(days: 3)) {
      return _PriorityChipData(
        label: 'Tinggi',
        foregroundColor: AppColors.red,
        backgroundColor: AppColors.redSoft,
        borderColor: AppColors.red.withValues(alpha: 0.18),
      );
    }

    if (timeUntilDeadline > const Duration(days: 7)) {
      return _PriorityChipData(
        label: 'Rendah',
        foregroundColor: AppColors.green,
        backgroundColor: AppColors.greenSoft,
        borderColor: AppColors.green.withValues(alpha: 0.18),
      );
    }

    return _PriorityChipData(
      label: 'Sedang',
      foregroundColor: AppColors.amber,
      backgroundColor: AppColors.amberSoft,
      borderColor: AppColors.amber.withValues(alpha: 0.2),
    );
  }
}

String _formatDeadlineDate(DateTime date) {
  const dayNames = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];
  const monthNames = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Ags',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];

  final localDate = date.toLocal();
  final dayName = dayNames[localDate.weekday - 1];
  final monthName = monthNames[localDate.month - 1];
  return '$dayName, ${localDate.day} $monthName ${localDate.year}';
}
