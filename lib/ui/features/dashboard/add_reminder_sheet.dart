import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_store.dart';
import '../../../core/core.dart';
import '../../core/ui_core.dart';

/// Modal sheet for creating a personal deadline reminder with optional local notification.
class AddReminderSheet extends StatefulWidget {
  const AddReminderSheet({
    super.key,
    required this.store,
  });

  final AppStore store;

  @override
  State<AddReminderSheet> createState() => _AddReminderSheetState();
}

class _AddReminderSheetState extends State<AddReminderSheet> {
  final _titleController = TextEditingController();
  final _subjectController = TextEditingController();

  late DateTime _dueDate;
  bool _notify = true;
  bool _didSave = false;

  @override
  void initState() {
    super.initState();
    _dueDate = DateTime.now().add(const Duration(hours: 24));
  }

  @override
  void dispose() {
    _titleController.dispose();
    _subjectController.dispose();
    super.dispose();
  }

  L10n get _l10n => L10n(widget.store.preferences.language);

  String get _cleanTitle => _titleController.text.trim();

  Future<void> _pickDate() async {
    final initial = DateTime(_dueDate.year, _dueDate.month, _dueDate.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _dueDate = DateTime(
        picked.year,
        picked.month,
        picked.day,
        _dueDate.hour,
        _dueDate.minute,
      );
    });
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: _dueDate.hour, minute: _dueDate.minute),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _dueDate = DateTime(
        _dueDate.year,
        _dueDate.month,
        _dueDate.day,
        picked.hour,
        picked.minute,
      );
    });
  }

  void _save() {
    if (_didSave || _cleanTitle.isEmpty) return;
    _didSave = true;
    final cleanSubject = _subjectController.text.trim();
    widget.store.addReminder(
      title: _cleanTitle,
      notes: null,
      dueDate: _dueDate,
      subject: cleanSubject.isEmpty ? null : cleanSubject,
      notify: _notify,
    );
    Navigator.of(context).pop();
  }

  String _formatDate(DateTime date) {
    try {
      return DateFormat('EEE, d. MMM yyyy', widget.store.preferences.language.localeTag)
          .format(date);
    } catch (_) {
      return DateFormat('EEE, d. MMM yyyy').format(date);
    }
  }

  String _formatTime(DateTime date) => DateFormat('HH:mm').format(date);

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;
    final l10n = _l10n;
    final canSave = _cleanTitle.isNotEmpty && !_didSave;

    return Scaffold(
      backgroundColor: c.canvas,
      appBar: AppBar(
        centerTitle: true,
        leadingWidth: 100,
        leading: TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        title: Text(l10n.addReminderSheetTitle),
        actions: [
          TextButton(
            onPressed: canSave ? _save : null,
            child: Text(l10n.saveWeight),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(BbcSpacing.md),
        children: [
          BbcCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _titleController,
                  onChanged: (_) => setState(() {}),
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: l10n.reminderTitlePlaceholder,
                  ),
                ),
                const SizedBox(height: BbcSpacing.sm),
                TextField(
                  controller: _subjectController,
                  textInputAction: TextInputAction.done,
                  decoration: InputDecoration(
                    labelText: l10n.reminderSubjectPlaceholder,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: BbcSpacing.md),
          BbcCard(
            padding: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    BbcSpacing.md,
                    BbcSpacing.sm,
                    BbcSpacing.md,
                    BbcSpacing.xxs,
                  ),
                  child: Text(
                    l10n.reminderDueDateLabel.toUpperCase(),
                    style: BbcTypography.micro.copyWith(color: c.inkTertiary),
                  ),
                ),
                ListTile(
                  leading: Icon(Icons.calendar_today_outlined, color: c.brandPrimary),
                  title: Text(
                    _formatDate(_dueDate),
                    style: BbcTypography.bodyMedium.copyWith(color: c.inkPrimary),
                  ),
                  trailing: Icon(Icons.chevron_right_rounded, color: c.inkTertiary),
                  onTap: _pickDate,
                ),
                const HairlineDivider(),
                ListTile(
                  leading: Icon(Icons.access_time_outlined, color: c.brandPrimary),
                  title: Text(
                    _formatTime(_dueDate),
                    style: BbcTypography.tabular(
                      BbcTypography.bodyMedium.copyWith(color: c.inkPrimary),
                    ),
                  ),
                  trailing: Icon(Icons.chevron_right_rounded, color: c.inkTertiary),
                  onTap: _pickTime,
                ),
                const HairlineDivider(),
                SwitchListTile(
                  title: Text(
                    l10n.notifyDeadlineToggle,
                    style: BbcTypography.bodyMedium.copyWith(color: c.inkPrimary),
                  ),
                  value: _notify,
                  onChanged: (val) => setState(() => _notify = val),
                ),
              ],
            ),
          ),
          const SizedBox(height: BbcSpacing.lg),
          BbcGradientButton(
            label: l10n.saveWeight,
            onPressed: canSave ? _save : null,
          ),
        ],
      ),
    );
  }
}
