import 'package:flutter/material.dart';

import 'domain/schedule_editing.dart';
import 'domain/calendar.dart';
import 'p2_inputs.dart';
import 'p2_motion.dart';
import 'p2_setup.dart' show p2ErrorMessage;
import 'p2_store.dart';
import 'p2_visual.dart';

class P2TermWeeksPage extends StatefulWidget {
  const P2TermWeeksPage({super.key, required this.store});
  final P2Store store;
  @override
  State<P2TermWeeksPage> createState() => _TermWeeksState();
}

class _TermWeeksState extends State<P2TermWeeksPage> {
  late CalendarDate _monday = widget.store.snapshot!.term!.firstMonday;
  late final _weeks = TextEditingController(
    text: '${widget.store.snapshot!.term!.totalWeeks}',
  );
  final _form = GlobalKey<FormState>();
  bool _saving = false;
  String? _saveError;

  void _clearError() {
    if (_saveError != null) setState(() => _saveError = null);
  }

  @override
  void dispose() {
    _weeks.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _saving = true;
      _saveError = null;
    });
    try {
      final total = int.parse(_weeks.text.trim());
      final before = widget.store.snapshot!;
      final revision = before.revision;
      // Validate all affected dates before asking the user to commit.
      ScheduleEditing.updateCalendar(
        before,
        firstMonday: _monday,
        totalWeeks: total,
      );
      if (_monday != before.term!.firstMonday) {
        final confirmed = await showP2Dialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('确认调整校历？'),
            content: Text(
              '第一教学周周一：${before.term!.firstMonday.iso} → ${_monday.iso}\n总教学周数：${before.term!.totalWeeks} → $total\n\n课程仍按原来的教学周数安排，实际日期将重新计算。停课、调课和补课的指定日期保留。',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('继续检查'),
              ),
              FilledButton(
                key: const Key('calendar-change-confirm'),
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('确认修改'),
              ),
            ],
          ),
        );
        if (!mounted || confirmed != true) return;
      }
      await widget.store.apply((current) {
        if (current.revision != revision) throw StateError('课表已变化，请重新打开校历设置');
        return ScheduleEditing.updateCalendar(
          current,
          firstMonday: _monday,
          totalWeeks: total,
        );
      });
      widget.store.announceSaved(message: '已保存校历设置');
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        final current = widget.store.snapshot!;
        final weeks = int.tryParse(_weeks.text.trim()) ?? 0;
        final affected = current.rules
            .where((r) => r.weeks.endWeek > weeks)
            .map((r) => r.courseId)
            .toSet();
        final names = current.courses
            .where((c) => affected.contains(c.id))
            .map((c) => c.fullName)
            .toList();
        setState(
          () => _saveError =
              '${p2ErrorMessage(error)}${names.isEmpty ? '' : '\n受影响课程：${names.take(5).join('、')}${names.length > 5 ? '，另有${names.length - 5}门' : ''}。'}',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => P2BrandedScaffold(
    title: '校历时间设置',
    onBack: () => Navigator.maybePop(context),
    body: P2PageList(
      padding: const EdgeInsets.fromLTRB(18, p2BackToolbarExtent + 8, 18, 36),
      children: [
        const P2PageIntro(
          eyebrow: 'CALENDAR',
          title: '校历时间设置',
          description: '按学校校历调整第一教学周的周一和总教学周数。',
        ),
        const SizedBox(height: 20),
        P2FormSection(
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                IgnorePointer(
                  ignoring: _saving,
                  child: P2DateField(
                    key: const Key('term-first-monday'),
                    label: '第一教学周的周一',
                    value: _monday,
                    onlyMondays: true,
                    onChanged: (value) => setState(() {
                      _monday = value;
                      _saveError = null;
                    }),
                  ),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  key: const Key('term-total-weeks'),
                  controller: _weeks,
                  enabled: !_saving,
                  keyboardType: TextInputType.number,
                  onChanged: (_) => _clearError(),
                  decoration: const InputDecoration(
                    labelText: '总教学周数',
                    helperText: '1–60 周',
                  ),
                  validator: (text) {
                    final n = int.tryParse((text ?? '').trim());
                    return n == null || n < 1 || n > 60 ? '请填写 1–60 的整数' : null;
                  },
                ),
                const SizedBox(height: 12),
                const Text(
                  '修改周数不会自动扩展已有课程的有效教学周。缩短学期前，请先调整超出新范围的课程安排。',
                  style: TextStyle(fontSize: 12, height: 1.7),
                ),
                if (_saveError != null) ...[
                  const SizedBox(height: 12),
                  Semantics(
                    key: const Key('calendar-save-error'),
                    liveRegion: true,
                    child: Text(
                      _saveError!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                        fontSize: 13,
                        height: 1.6,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        FilledButton(
          key: const Key('term-weeks-save'),
          onPressed: _saving ? null : _save,
          child: Text(_saving ? '保存中…' : '保存校历设置'),
        ),
      ],
    ),
  );
}
