import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/layout/responsive.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/security/access_policy.dart';
import '../../../core/utils/uuid.dart';
import '../data/projects_repository.dart';
import 'projects_providers.dart';

class ProjectFormPage extends ConsumerStatefulWidget {
  const ProjectFormPage({super.key});

  @override
  ConsumerState<ProjectFormPage> createState() => _ProjectFormPageState();
}

class _ProjectFormPageState extends ConsumerState<ProjectFormPage> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _descriptionController = TextEditingController();
  CodexProjectStatus _status = CodexProjectStatus.planned;
  CodexProjectPriority _priority = CodexProjectPriority.medium;
  DateTime? _startDate;
  DateTime? _dueDate;
  bool _saving = false;

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _pickDate({required bool start}) async {
    final now = DateTime.now();
    final current = start ? _startDate : _dueDate;
    final selected = await showDatePicker(
      context: context,
      initialDate: current ?? now,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 10),
    );
    if (selected == null || !mounted) return;
    setState(() {
      if (start) {
        _startDate = selected;
        if (_dueDate != null && _dueDate!.isBefore(selected)) _dueDate = null;
      } else {
        _dueDate = selected;
      }
    });
  }

  Future<void> _save() async {
    final policy = await ref.read(accessPolicyProvider.future);
    if (!policy.allows(CodexPermission.manageProjects)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('ليس لديك صلاحية إنشاء المشاريع.')),
        );
      }
      return;
    }
    if (!_formKey.currentState!.validate()) return;

    setState(() => _saving = true);
    try {
      await ref.read(projectsActionsProvider).createProject(
            id: generateUuidV4(),
            name: _nameController.text,
            description: _descriptionController.text,
            status: _status,
            priority: _priority,
            startDate: _startDate,
            dueDate: _dueDate,
          );
      ref.invalidate(projectsProvider);
      if (mounted) context.pop();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر إنشاء المشروع: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _dateLabel(DateTime? value) => value == null
      ? 'غير محدد'
      : '${value.day}/${value.month}/${value.year}';

  @override
  Widget build(BuildContext context) {
    final canManage = ref.watch(accessPolicyProvider).valueOrNull
            ?.allows(CodexPermission.manageProjects) ==
        true;
    if (!canManage) {
      return const Scaffold(
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text('ليس لديك صلاحية إنشاء المشاريع.'),
          ),
        ),
      );
    }

    return Directionality(
      textDirection: Directionality.of(context),
      child: Scaffold(
        appBar: AppBar(title: const Text('إنشاء مشروع')),
        body: ResponsiveContent(
          maxWidth: 760,
          child: Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                TextFormField(
                  controller: _nameController,
                  maxLength: 120,
                  decoration: const InputDecoration(labelText: 'اسم المشروع *'),
                  validator: (value) => value == null || value.trim().length < 2
                      ? 'اكتب اسمًا واضحًا للمشروع'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _descriptionController,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'وصف المشروع',
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<CodexProjectStatus>(
                  value: _status,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'حالة المشروع'),
                  items: [
                    for (final status in CodexProjectStatus.values)
                      DropdownMenuItem(value: status, child: Text(status.label)),
                  ],
                  onChanged: _saving
                      ? null
                      : (value) {
                          if (value != null) setState(() => _status = value);
                        },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<CodexProjectPriority>(
                  value: _priority,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'الأولوية'),
                  items: [
                    for (final priority in CodexProjectPriority.values)
                      DropdownMenuItem(value: priority, child: Text(priority.label)),
                  ],
                  onChanged: _saving
                      ? null
                      : (value) {
                          if (value != null) setState(() => _priority = value);
                        },
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: _saving ? null : () => _pickDate(start: true),
                  icon: const Icon(Icons.calendar_today_outlined),
                  label: Text('تاريخ البداية: ${_dateLabel(_startDate)}'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _saving ? null : () => _pickDate(start: false),
                  icon: const Icon(Icons.event_outlined),
                  label: Text('موعد التسليم: ${_dateLabel(_dueDate)}'),
                ),
                if (_startDate != null && _dueDate != null && _dueDate!.isBefore(_startDate!))
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text('موعد التسليم يجب ألا يسبق تاريخ البداية.'),
                  ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.save_outlined),
                  label: Text(_saving ? 'جارٍ الحفظ...' : 'حفظ المشروع'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
