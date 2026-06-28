import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/course_model.dart';
import '../models/task_model.dart';
import '../theme/app_theme.dart';

class TaskFormSheet extends StatefulWidget {
  const TaskFormSheet({
    super.key,
    required this.courses,
    this.initialTask,
  });

  final List<CourseModel> courses;
  final TaskModel? initialTask;

  @override
  State<TaskFormSheet> createState() => _TaskFormSheetState();
}

class _TaskFormSheetState extends State<TaskFormSheet> {
  static const _taskTypes = [
    'Tugas Harian',
    'Praktikum',
    'Makalah',
    'Presentasi',
    'Quiz',
    'Proyek',
    'UTS/UAS',
  ];

  final _formKey = GlobalKey<FormState>();
  final _dateFormat = DateFormat('dd/MM/yyyy HH:mm');
  late final TextEditingController _titleController;
  late final TextEditingController _descriptionController;
  late String _course;
  late String _taskType;
  late DateTime _deadline;
  late double _difficulty;

  @override
  void initState() {
    super.initState();
    final task = widget.initialTask;
    _titleController = TextEditingController(text: task?.judulTugas ?? '');
    _descriptionController = TextEditingController(text: task?.deskripsi ?? '');
    _course = task?.mataKuliah ?? widget.courses.first.name;
    _taskType = task?.jenisTugas ?? _taskTypes.first;
    _deadline = task?.deadline ??
        DateTime.now().add(const Duration(days: 1, hours: 2));
    _difficulty = (task?.tingkatKesulitan ?? 3).toDouble();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _pickDeadline() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _deadline,
      firstDate: DateTime.now().subtract(const Duration(days: 3650)),
      lastDate: DateTime.now().add(const Duration(days: 730)),
    );
    if (!mounted || date == null) {
      return;
    }

    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_deadline),
    );
    if (!mounted || time == null) {
      return;
    }

    setState(() {
      _deadline = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      );
    });
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final initialTask = widget.initialTask;
    Navigator.of(context).pop(
      TaskModel(
        id: initialTask?.id,
        judulTugas: _titleController.text.trim(),
        deskripsi: _descriptionController.text.trim(),
        mataKuliah: _course,
        deadline: _deadline,
        statusSelesai: initialTask?.statusSelesai ?? false,
        jenisTugas: _taskType,
        tingkatKesulitan: _difficulty.round(),
        createdAt: initialTask?.createdAt ?? DateTime.now(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final viewInsets = MediaQuery.viewInsetsOf(context);
    final isEditing = widget.initialTask != null;
    final courseNames = widget.courses.map((course) => course.name).toList();
    if (!courseNames.contains(_course)) {
      courseNames.add(_course);
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 12, 20, viewInsets.bottom + 20),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFD0D5DD),
                    borderRadius: BorderRadius.circular(AppRadii.control),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                isEditing ? 'Edit tugas' : 'Tambah tugas',
                style: const TextStyle(
                  color: AppColors.foreground,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 18),
              TextFormField(
                controller: _titleController,
                decoration: const InputDecoration(
                  labelText: 'Judul tugas',
                  prefixIcon: Icon(Icons.assignment_outlined),
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Judul tugas wajib diisi';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _descriptionController,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'Deskripsi',
                  prefixIcon: Icon(Icons.notes_outlined),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: _course,
                decoration: const InputDecoration(
                  labelText: 'Mata kuliah',
                  prefixIcon: Icon(Icons.book_outlined),
                  border: OutlineInputBorder(),
                ),
                items: courseNames
                    .map(
                      (course) => DropdownMenuItem(
                        value: course,
                        child: Text(course),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) {
                    setState(() => _course = value);
                  }
                },
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: _taskType,
                decoration: const InputDecoration(
                  labelText: 'Jenis tugas',
                  prefixIcon: Icon(Icons.category_outlined),
                  border: OutlineInputBorder(),
                ),
                items: _taskTypes
                    .map(
                      (type) => DropdownMenuItem(value: type, child: Text(type)),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) {
                    setState(() => _taskType = value);
                  }
                },
              ),
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: _pickDeadline,
                icon: const Icon(Icons.schedule_rounded),
                label: Text(
                  'Deadline: ${_dateFormat.format(_deadline)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.left,
                ),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  alignment: Alignment.centerLeft,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadii.control),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'Tingkat kesulitan: ${_difficulty.round()}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              Slider(
                value: _difficulty,
                min: 1,
                max: 5,
                divisions: 4,
                label: _difficulty.round().toString(),
                onChanged: (value) => setState(() => _difficulty = value),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: _submit,
                icon: Icon(isEditing ? Icons.save_rounded : Icons.add_rounded),
                label: Text(isEditing ? 'Simpan tugas' : 'Tambah tugas'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadii.card),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
