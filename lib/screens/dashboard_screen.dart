import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/task_model.dart';
import '../providers/task_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/dashboard_stat_card.dart';
import '../widgets/task_card.dart';

const _allCourseFilterValue = '__all_courses__';
const _allMonthFilterValue = '__all_months__';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    required this.onAddTask,
    required this.onEditTask,
  });

  final VoidCallback onAddTask;
  final ValueChanged<TaskModel> onEditTask;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  bool _voiceChecked = false;
  bool _showAdvancedFilters = false;
  _TaskFilter _filter = _TaskFilter.all;
  String _courseFilter = _allCourseFilterValue;
  String _monthFilter = _allMonthFilterValue;

  void _queueVoiceReminderCheck(TaskProvider provider) {
    if (_voiceChecked) {
      return;
    }

    _voiceChecked = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        provider.runVoiceReminderCheck();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<TaskProvider>(
      builder: (context, provider, _) {
        if (provider.isLoading) {
          return const Center(child: CircularProgressIndicator());
        }

        _queueVoiceReminderCheck(provider);
        final nearest = provider.nearestDeadline;
        final displayedTasks = _filteredTasks(provider.sortedTasks);

        return RefreshIndicator(
          onRefresh: provider.loadData,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(12, 20, 12, 112),
            children: [
              GridView.count(
                crossAxisCount: 2,
                mainAxisSpacing: 14,
                crossAxisSpacing: 14,
                childAspectRatio: 1.32,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  DashboardStatCard(
                    icon: Icons.assignment_outlined,
                    label: 'Tugas aktif',
                    value: provider.activeTasks.length.toString(),
                    accentColor: AppColors.primary,
                  ),
                  DashboardStatCard(
                    icon: Icons.check_circle_outline_rounded,
                    label: 'Selesai',
                    value: provider.completedTasks.length.toString(),
                    accentColor: AppColors.green,
                  ),
                  DashboardStatCard(
                    icon: Icons.calendar_today_rounded,
                    label: 'Hari ini',
                    value: provider.todayTasks.length.toString(),
                    isAlert: provider.todayTasks.isNotEmpty,
                    accentColor: provider.todayTasks.isNotEmpty
                        ? AppColors.red
                        : AppColors.violet,
                  ),
                  DashboardStatCard(
                    icon: Icons.calendar_month_rounded,
                    label: 'Minggu ini',
                    value: provider.weekTasks.length.toString(),
                    accentColor: AppColors.sky,
                  ),
                ],
              ),
              const SizedBox(height: 18),
              _NearestDeadlineCard(nearest: nearest),
              const SizedBox(height: 18),
              _TaskFilterTabs(
                selected: _filter,
                onChanged: (filter) => setState(() => _filter = filter),
              ),
              const SizedBox(height: 12),
              _FilterToggle(
                isOpen: _showAdvancedFilters,
                hasActiveFilter: _hasAdvancedFilter,
                onTap: () {
                  setState(() {
                    _showAdvancedFilters = !_showAdvancedFilters;
                  });
                },
              ),
              if (_showAdvancedFilters) ...[
                const SizedBox(height: 12),
                _TaskAdvancedFilters(
                  courses: provider.courses
                      .map((course) => course.name)
                      .toList(),
                  tasks: provider.tasks,
                  selectedCourse: _courseFilter,
                  selectedMonth: _monthFilter,
                  onCourseChanged: (course) {
                    setState(() => _courseFilter = course);
                  },
                  onMonthChanged: (month) {
                    setState(() => _monthFilter = month);
                  },
                  onClear: _hasAdvancedFilter
                      ? () {
                          setState(() {
                            _courseFilter = _allCourseFilterValue;
                            _monthFilter = _allMonthFilterValue;
                          });
                        }
                      : null,
                ),
              ],
              const SizedBox(height: 18),
              _TaskListHeader(
                count: displayedTasks.length,
                date: displayedTasks.isEmpty
                    ? null
                    : displayedTasks.first.deadline,
              ),
              const SizedBox(height: 12),
              if (displayedTasks.isEmpty)
                _EmptyTaskState(onAddTask: widget.onAddTask)
              else
                ...displayedTasks.map(
                  (task) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: TaskCard(
                      task: task,
                      onToggle: () => provider.toggleTaskStatus(task),
                      onEdit: () => widget.onEditTask(task),
                      onDelete: () => provider.deleteTask(task),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  List<TaskModel> _filteredTasks(List<TaskModel> tasks) {
    Iterable<TaskModel> filteredTasks = tasks;

    filteredTasks = switch (_filter) {
      _TaskFilter.all => filteredTasks,
      _TaskFilter.active => filteredTasks.where((task) => !task.statusSelesai),
      _TaskFilter.completed =>
        filteredTasks.where((task) => task.statusSelesai),
    };

    if (_courseFilter != _allCourseFilterValue) {
      filteredTasks = filteredTasks.where(
        (task) => task.mataKuliah == _courseFilter,
      );
    }

    if (_monthFilter != _allMonthFilterValue) {
      filteredTasks = filteredTasks.where(
        (task) => _taskMonthKey(task.deadline) == _monthFilter,
      );
    }

    return filteredTasks.toList();
  }

  bool get _hasAdvancedFilter =>
      _courseFilter != _allCourseFilterValue ||
      _monthFilter != _allMonthFilterValue;
}

enum _TaskFilter {
  all('Semua'),
  active('Belum selesai'),
  completed('Selesai');

  const _TaskFilter(this.label);

  final String label;
}

class _NearestDeadlineCard extends StatelessWidget {
  const _NearestDeadlineCard({required this.nearest});

  final TaskModel? nearest;

  @override
  Widget build(BuildContext context) {
    final task = nearest;
    final title = task == null
        ? 'Belum ada deadline aktif'
        : '${task.judulTugas} - ${_formatShortDate(task.deadline)}';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: AppTheme.primaryGradient,
        borderRadius: BorderRadius.circular(AppRadii.card),
        boxShadow: AppTheme.primaryShadow,
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(AppRadii.control),
            ),
            child: const Icon(
              Icons.bolt_rounded,
              color: Colors.white,
              size: 23,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'DEADLINE TERDEKAT',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    height: 1.3,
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

class _TaskFilterTabs extends StatelessWidget {
  const _TaskFilterTabs({
    required this.selected,
    required this.onChanged,
  });

  final _TaskFilter selected;
  final ValueChanged<_TaskFilter> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: AppTheme.cardDecoration(withShadow: false),
      child: Row(
        children: _TaskFilter.values.map((filter) {
          final isSelected = filter == selected;
          return Expanded(
            child: InkWell(
              onTap: () => onChanged(filter),
              borderRadius: BorderRadius.circular(AppRadii.control),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  color: isSelected ? AppColors.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(AppRadii.control),
                ),
                child: Text(
                  filter.label,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color:
                        isSelected ? Colors.white : AppColors.mutedForeground,
                    fontSize: 14,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _FilterToggle extends StatelessWidget {
  const _FilterToggle({
    required this.isOpen,
    required this.hasActiveFilter,
    required this.onTap,
  });

  final bool isOpen;
  final bool hasActiveFilter;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadii.card),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
        decoration: AppTheme.cardDecoration(),
        child: Row(
          children: [
            const Icon(
              Icons.filter_alt_outlined,
              size: 20,
              color: AppColors.primary,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                hasActiveFilter ? 'Filter tugas aktif' : 'Filter tugas',
                style: const TextStyle(
                  color: AppColors.foreground,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            AnimatedRotation(
              turns: isOpen ? 0.5 : 0,
              duration: const Duration(milliseconds: 180),
              child: const Icon(
                Icons.keyboard_arrow_down_rounded,
                color: AppColors.mutedForeground,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TaskAdvancedFilters extends StatelessWidget {
  const _TaskAdvancedFilters({
    required this.courses,
    required this.tasks,
    required this.selectedCourse,
    required this.selectedMonth,
    required this.onCourseChanged,
    required this.onMonthChanged,
    required this.onClear,
  });

  final List<String> courses;
  final List<TaskModel> tasks;
  final String selectedCourse;
  final String selectedMonth;
  final ValueChanged<String> onCourseChanged;
  final ValueChanged<String> onMonthChanged;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final courseOptions = _courseOptions();
    final monthOptions = _monthOptions();

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: AppTheme.cardDecoration(),
      child: Column(
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Filter tugas',
                  style: TextStyle(
                    color: AppColors.foreground,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (onClear != null)
                TextButton.icon(
                  onPressed: onClear,
                  icon: const Icon(Icons.restart_alt_rounded),
                  label: const Text('Reset'),
                ),
            ],
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: selectedCourse,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Mata kuliah',
              prefixIcon: Icon(Icons.book_outlined),
            ),
            items: [
              const DropdownMenuItem(
                value: _allCourseFilterValue,
                child: Text('Semua mata kuliah'),
              ),
              ...courseOptions.map(
                (course) => DropdownMenuItem(
                  value: course,
                  child: Text(course, overflow: TextOverflow.ellipsis),
                ),
              ),
            ],
            onChanged: (value) {
              if (value != null) {
                onCourseChanged(value);
              }
            },
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: selectedMonth,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Bulan',
              prefixIcon: Icon(Icons.calendar_month_outlined),
            ),
            items: [
              const DropdownMenuItem(
                value: _allMonthFilterValue,
                child: Text('Semua bulan'),
              ),
              ...monthOptions.map(
                (key) => DropdownMenuItem(
                  value: key,
                  child: Text(_taskMonthLabel(key)),
                ),
              ),
            ],
            onChanged: (value) {
              if (value != null) {
                onMonthChanged(value);
              }
            },
          ),
        ],
      ),
    );
  }

  List<String> _courseOptions() {
    final options = <String>{
      ...courses.map((course) => course.trim()),
      ...tasks.map((task) => task.mataKuliah.trim()),
    }..removeWhere((course) => course.isEmpty);

    if (selectedCourse != _allCourseFilterValue) {
      options.add(selectedCourse);
    }

    return options.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  }

  List<String> _monthOptions() {
    final options = tasks.map((task) => _taskMonthKey(task.deadline)).toSet();
    if (selectedMonth != _allMonthFilterValue) {
      options.add(selectedMonth);
    }

    return options.toList()..sort((a, b) => b.compareTo(a));
  }
}

class _TaskListHeader extends StatelessWidget {
  const _TaskListHeader({
    required this.count,
    required this.date,
  });

  final int count;
  final DateTime? date;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            'Daftar tugas ($count)',
            style: const TextStyle(
              color: AppColors.foreground,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        if (date != null)
          Text(
            _formatHeaderDate(date!),
            style: const TextStyle(
              color: AppColors.mutedForeground,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
      ],
    );
  }
}

class _EmptyTaskState extends StatelessWidget {
  const _EmptyTaskState({required this.onAddTask});

  final VoidCallback onAddTask;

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
            decoration: AppTheme.softIconDecoration(color: AppColors.muted),
            child: const Icon(
              Icons.assignment_outlined,
              size: 24,
              color: AppColors.mutedForeground,
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            'Belum ada tugas',
            style: TextStyle(
              color: AppColors.foreground,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: onAddTask,
            icon: const Icon(Icons.add_rounded),
            label: const Text('Tambah tugas'),
          ),
        ],
      ),
    );
  }
}

String _taskMonthKey(DateTime date) {
  final paddedMonth = date.month.toString().padLeft(2, '0');
  return '${date.year}-$paddedMonth';
}

String _taskMonthLabel(String key) {
  const monthNames = [
    'Januari',
    'Februari',
    'Maret',
    'April',
    'Mei',
    'Juni',
    'Juli',
    'Agustus',
    'September',
    'Oktober',
    'November',
    'Desember',
  ];

  final parts = key.split('-');
  if (parts.length != 2) {
    return key;
  }

  final year = int.tryParse(parts.first);
  final month = int.tryParse(parts.last);
  if (year == null || month == null || month < 1 || month > 12) {
    return key;
  }

  return '${monthNames[month - 1]} $year';
}

String _formatHeaderDate(DateTime date) {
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
  return '${localDate.day} ${monthNames[localDate.month - 1]}';
}

String _formatShortDate(DateTime date) {
  const dayNames = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];
  final localDate = date.toLocal();
  return '${dayNames[localDate.weekday - 1]}, ${_formatHeaderDate(localDate)} '
      '${localDate.year}';
}
