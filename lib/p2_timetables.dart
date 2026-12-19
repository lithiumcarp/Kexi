import 'package:flutter/material.dart';

import 'domain/timetable.dart';
import 'p2_motion.dart';
import 'p2_setup.dart' show showP2Error;
import 'p2_store.dart';
import 'p2_visual.dart';

class P2TimetablesPage extends StatefulWidget {
  const P2TimetablesPage({super.key, required this.store});
  final P2Store store;

  @override
  State<P2TimetablesPage> createState() => _P2TimetablesPageState();
}

class _P2TimetablesPageState extends State<P2TimetablesPage> {
  bool _busy = false;
  bool get _available => !_busy && !widget.store.saving;

  Future<void> _guarded(Future<void> Function() operation) async {
    if (!_available) return;
    setState(() => _busy = true);
    try {
      await operation();
    } catch (error) {
      if (mounted) showP2Error(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String? _validateName(String? value, {String? exceptId}) {
    final name = value?.trim() ?? '';
    if (name.isEmpty) return '请输入课表名称';
    if (name.runes.length > 24) return '课表名称最多 24 个字符';
    if (widget.store.timetables.any(
      (table) =>
          table.id != exceptId &&
          table.name.toLowerCase() == name.toLowerCase(),
    )) {
      return '已存在同名课表，请换一个名称';
    }
    return null;
  }

  String _suggestName(String base) {
    for (var number = 1; ; number++) {
      final suffix = number == 1 ? '' : ' $number';
      final prefix = String.fromCharCodes(base.runes.take(24 - suffix.length));
      final candidate = '$prefix$suffix';
      if (_validateName(candidate) == null) return candidate;
    }
  }

  Future<String?> _name({
    required String title,
    required String description,
    required String initial,
    required String action,
    String? exceptId,
  }) => showP2Dialog<String>(
    context: context,
    builder: (_) => _TimetableNameDialog(
      title: title,
      description: description,
      initial: initial,
      action: action,
      validate: (value) => _validateName(value, exceptId: exceptId),
    ),
  );

  void _finish(String message, {bool returnHome = false}) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final bottom = MediaQuery.paddingOf(context).bottom;
    if (returnHome) Navigator.of(context).popUntil((route) => route.isFirst);
    showP2SavedWithMessenger(messenger, message, bottom);
  }

  Future<void> _create({bool copyCurrent = false}) => _guarded(() async {
    final name = await _name(
      title: copyCurrent ? '复制当前课表' : '新建空白课表',
      description: copyCurrent
          ? '复制当前课表的学期、学校作息、课程及单次变动，之后可以独立编辑。'
          : '创建后配置这份课表的学期与学校作息，再添加课程。',
      initial: _suggestName(
        copyCurrent ? '${widget.store.activeTimetableName} 副本' : '新课表',
      ),
      action: copyCurrent ? '复制并使用' : '创建并使用',
    );
    if (name == null || !mounted) return;
    await widget.store.createTimetable(name, copyCurrent: copyCurrent);
    _finish(copyCurrent ? '已复制并使用新课表' : '已创建新课表', returnHome: true);
  });

  Future<void> _rename(TimetableInfo table) => _guarded(() async {
    final name = await _name(
      title: '重命名课表',
      description: '用学期或用途命名，方便区分不同课表。',
      initial: table.name,
      action: '保存名称',
      exceptId: table.id,
    );
    if (name == null || name == table.name || !mounted) return;
    await widget.store.renameTimetable(table.id, name);
    _finish('课表已重命名');
  });

  Future<void> _switch(TimetableInfo table) => _guarded(() async {
    if (table.id == widget.store.activeTimetableId) return;
    await widget.store.switchTimetable(table.id);
    _finish('已切换课表', returnHome: true);
  });

  Future<void> _delete(TimetableInfo table) => _guarded(() async {
    if (widget.store.timetables.length <= 1) return;
    final active = table.id == widget.store.activeTimetableId;
    final confirmed = await showP2Dialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: const Text('删除这份课表？'),
        content: Text(
          '“${table.name}”的学期、学校作息、课程及单次变动都会删除。'
          '${active ? '删除后将使用另一份课表。' : ''}\n\n此操作无法撤销。',
        ),
        actions: [
          TextButton(
            key: const Key('timetable-delete-cancel'),
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('保留课表'),
          ),
          FilledButton(
            key: const Key('timetable-delete-confirm'),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
              foregroundColor: Theme.of(dialogContext).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('删除课表'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await widget.store.deleteTimetable(table.id);
    _finish('课表已删除', returnHome: active);
  });

  Widget _table(TimetableInfo table) {
    final active = table.id == widget.store.activeTimetableId;
    final last = widget.store.timetables.length <= 1;
    final colors = Theme.of(context).colorScheme;
    return P2FormSection(
      key: Key('timetable-${table.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            table.name,
            key: Key('timetable-name-${table.id}'),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          if (active) ...[
            const SizedBox(height: 8),
            Semantics(
              selected: true,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: colors.primary.withValues(alpha: .085),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Text(
                  '当前使用',
                  style: TextStyle(fontSize: 12, color: colors.primary),
                ),
              ),
            ),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              if (!active)
                TextButton.icon(
                  key: Key('timetable-switch-${table.id}'),
                  onPressed: _available ? () => _switch(table) : null,
                  icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                  label: const Text('切换使用'),
                ),
              TextButton.icon(
                key: Key('timetable-rename-${table.id}'),
                onPressed: _available ? () => _rename(table) : null,
                icon: const Icon(Icons.edit_rounded, size: 18),
                label: const Text('重命名'),
              ),
              TextButton.icon(
                key: Key('timetable-delete-${table.id}'),
                onPressed: _available && !last ? () => _delete(table) : null,
                style: TextButton.styleFrom(foregroundColor: colors.error),
                icon: const Icon(Icons.delete_rounded, size: 18),
                label: const Text('删除'),
              ),
            ],
          ),
          if (last) ...[
            const SizedBox(height: 4),
            Text(
              '至少保留一份课表，当前无法删除。',
              style: TextStyle(
                fontSize: 12,
                height: 1.5,
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.store,
    builder: (context, _) => PopScope(
      canPop: _available,
      child: P2BrandedScaffold(
        title: '课表管理',
        onBack: () => Navigator.maybePop(context),
        body: P2PageList(
          padding: const EdgeInsets.fromLTRB(
            18,
            p2BackToolbarExtent + 8,
            18,
            36,
          ),
          children: [
            const P2PageIntro(
              eyebrow: 'MY SPACE',
              title: '课表管理',
              description: '',
            ),
            const SizedBox(height: 20),
            P2FormSection(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FilledButton.icon(
                    key: const Key('timetables-new'),
                    onPressed: _available ? () => _create() : null,
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('新建空白课表'),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    key: const Key('timetables-copy'),
                    onPressed: _available
                        ? () => _create(copyCurrent: true)
                        : null,
                    icon: const Icon(Icons.content_copy_rounded, size: 18),
                    label: const Text('复制当前课表'),
                  ),
                  if (_busy || widget.store.saving) ...[
                    const SizedBox(height: 10),
                    const Text('正在处理…', style: TextStyle(fontSize: 12)),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 18),
            Text(
              '已保存的课表 · ${widget.store.timetables.length} 份',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            for (final table in widget.store.timetables) ...[
              _table(table),
              const SizedBox(height: 12),
            ],
            const SizedBox(height: 6),
            const P2FormSection(
              child: Text(
                '每份课表独立保存学期、学校作息、课程和单次变动。'
                '\n昵称、头像、外观、触感与提醒偏好由所有课表共用；提醒会随当前课表重新安排。',
                style: TextStyle(fontSize: 13, height: 1.6),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _TimetableNameDialog extends StatefulWidget {
  const _TimetableNameDialog({
    required this.title,
    required this.description,
    required this.initial,
    required this.action,
    required this.validate,
  });
  final String title, description, initial, action;
  final FormFieldValidator<String> validate;

  @override
  State<_TimetableNameDialog> createState() => _TimetableNameDialogState();
}

class _TimetableNameDialogState extends State<_TimetableNameDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.initial);
  bool _submitted = false;

  void _submit() {
    if (_submitted || !_form.currentState!.validate()) return;
    _submitted = true;
    Navigator.pop(context, _name.text.trim());
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(widget.title),
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.description,
            style: const TextStyle(fontSize: 13, height: 1.6),
          ),
          const SizedBox(height: 16),
          TextFormField(
            key: const Key('timetable-name'),
            controller: _name,
            autofocus: true,
            textInputAction: TextInputAction.done,
            decoration: const InputDecoration(
              labelText: '课表名称',
              helperText: '1–24 个字符，名称不能重复',
              errorMaxLines: 3,
            ),
            validator: widget.validate,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            onFieldSubmitted: (_) => _submit(),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      FilledButton(
        key: const Key('timetable-name-submit'),
        onPressed: _submit,
        child: Text(widget.action),
      ),
    ],
  );
}
