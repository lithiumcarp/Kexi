import '../p2_live_bottom_sheet.dart';
import 'package:flutter/material.dart';

import '../r12/ink.dart';

import '../p2_haptics.dart';

import '../domain/models.dart';
import '../domain/schedule_editing.dart';
import '../p2_palette.dart';
import '../p2_setup.dart' show showP2Error;
import '../p2_store.dart';
import '../p2_visual.dart';
import 'r11_tokens.dart';
import 'r11_widgets.dart';

/// R10 subject palette (semantic subject colours, independent of UI colours).
const r11SubjectColors = <int>[
  0xFF6275AF, // math indigo
  0xFF4D8AAB, // english lake
  0xFF8C74AE, // physics violet
  0xFF5E7D8F, // programming blue-grey
  0xFFB08B56, // design soft gold
  0xFFA67E6A, // history ochre
  0xFF748C70, // sports sage
  0xFFAD6F7E, // rose
  0xFF7F8A99, // slate
];

/// 科目库: course identity is the ID; name, colour, icon and defaults are
/// editable and saved through the same repository transaction as all edits.
class R11SubjectsPage extends StatelessWidget {
  const R11SubjectsPage({super.key, required this.store});
  final P2Store store;

  Future<void> _edit(BuildContext context, Course? course) async {
    final result = await showP2LiveBottomSheet<Course>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _SubjectSheet(store: store, course: course),
    );
    if (result == null || !context.mounted) return;
    try {
      await store.apply(
        (current) => course == null
            ? ScheduleEditing.applyEditorDraft(
                current,
                courses: [...current.courses, result],
                rules: current.rules,
              )
            : ScheduleEditing.updateCourse(current, result),
      );
      store.announceSaved(message: '已保存科目', courseId: result.id);
    } catch (error) {
      if (context.mounted) showP2Error(context, error);
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: store,
    builder: (context, _) {
      final schedule = store.snapshot!;
      final palette = P2Palette.of(context);
      return P2BrandedScaffold(
        title: '科目库',
        onBack: () => Navigator.maybePop(context),
        body: P2PageList(
          padding: EdgeInsets.fromLTRB(
            R11Tokens.horizontal(context),
            p2BackToolbarExtent + 8,
            R11Tokens.horizontal(context),
            40,
          ),
          children: [
            const P2PageIntro(eyebrow: 'SUBJECTS', title: '科目库'),
            R11SectionTitle('本课表 · ${schedule.courses.length} 门科目'),
            if (schedule.courses.isEmpty)
              const R11Group(
                children: [
                  R11Row(
                    icon: Icons.category_outlined,
                    title: '还没有科目',
                    subtitle: '新建科目后，可在排课编辑中直接放进时间轴',
                  ),
                ],
              )
            else
              R11Group(
                children: [
                  for (final course in schedule.courses)
                    R11Row(
                      key: Key('subject-${course.id}'),
                      icon: R11SubjectIcons.of(course.iconKey, course.fullName),
                      iconColor: Color(course.colorValue ?? 0xFF6275AF),
                      title: course.fullName,
                      subtitle: [
                        course.teacher,
                        course.room,
                        '${schedule.rules.where((r) => r.courseId == course.id).length} 个时段',
                      ].whereType<String>().where((s) => s.isNotEmpty).join(' · '),
                      onTap: store.saving ? null : () => _edit(context, course),
                    ),
                ],
              ),
            const SizedBox(height: 16),
            R11Pill(
              key: const Key('subject-new'),
              label: '新建自定义科目',
              icon: Icons.add_rounded,
              onPressed: store.saving ? null : () => _edit(context, null),
            ),
            const SizedBox(height: 12),
            Text(
              '图标与颜色属于科目资料，改一次，所有这门课的时间段都会跟着变。',
              style: TextStyle(
                fontSize: 12.5,
                height: 1.6,
                color: palette.muted,
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _SubjectSheet extends StatefulWidget {
  const _SubjectSheet({required this.store, this.course});
  final P2Store store;
  final Course? course;
  @override
  State<_SubjectSheet> createState() => _SubjectSheetState();
}

class _SubjectSheetState extends State<_SubjectSheet> {
  late final _name = TextEditingController(text: widget.course?.fullName);
  late final _short = TextEditingController(text: widget.course?.shortName);
  late final _teacher = TextEditingController(text: widget.course?.teacher);
  late final _room = TextEditingController(text: widget.course?.room);
  // Imported courses can carry a colour without its alpha byte, which drew
  // the icon library almost invisible (device report). Force opaque.
  late int _color =
      (widget.course?.colorValue ?? r11SubjectColors.first) | 0xFF000000;
  late String? _icon = widget.course?.iconKey;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _short, _teacher, _room]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _opt(TextEditingController c) =>
      c.text.trim().isEmpty ? null : c.text.trim();

  void _submit() {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = '请填写科目名称');
      return;
    }
    Navigator.pop(
      context,
      Course(
        id: widget.course?.id ?? widget.store.newId('course'),
        fullName: _name.text.trim(),
        shortName: _opt(_short),
        teacher: _opt(_teacher),
        room: _opt(_room),
        colorValue: _color,
        iconKey: _icon,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = P2Palette.of(context);
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.course == null ? '新建科目' : '编辑科目',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 14),
            TextField(
              key: const Key('subject-name'),
              controller: _name,
              decoration: InputDecoration(
                labelText: '科目名称',
                errorText: _error,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _short,
              decoration: const InputDecoration(
                labelText: '简称（周课表格子里显示）',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _teacher,
                    decoration: const InputDecoration(
                      labelText: '默认教师',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _room,
                    decoration: const InputDecoration(
                      labelText: '默认教室',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Text('颜色', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final c in r11SubjectColors)
                  Semantics(
                    button: true,
                    selected: _color == c,
                    label: '科目颜色',
                    child: InkResponse(
                      onTap: () {
                        P2HapticScope.selection(context);
                        setState(() => _color = c);
                      },
                      radius: 26,
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: Color(c),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _color == c
                                ? palette.ink
                                : Colors.transparent,
                            width: 2.4,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            // R12d: grouped library (84 glyphs, one Material Rounded family)
            // with an 自动 choice that follows the name as you type.
            Row(
              children: [
                const Text(
                  '图标库',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const Spacer(),
                ValueListenableBuilder(
                  valueListenable: _name,
                  builder: (context, v, _) => Text(
                    _icon == null
                        ? '自动 · ${R11SubjectIcons.labelOf(R11SubjectIcons.guess(v.text))}'
                        : R11SubjectIcons.labelOf(_icon),
                    style: TextStyle(fontSize: 12.5, color: palette.muted),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ValueListenableBuilder(
              valueListenable: _name,
              builder: (context, v, _) => _IconTile(
                key: const Key('subject-icon-auto'),
                icon: R11SubjectIcons.of(null, v.text),
                label: '自动',
                selected: _icon == null,
                color: _color,
                onTap: () => setState(() => _icon = null),
              ),
            ),
            for (final (group, keys) in R11SubjectIcons.groups) ...[
              Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 6),
                child: Text(
                  group,
                  style: TextStyle(
                    fontSize: 12,
                    color: palette.muted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final key in keys)
                    _IconTile(
                      key: Key('subject-icon-$key'),
                      icon: R11SubjectIcons.entries[key]!.$1,
                      label: R11SubjectIcons.entries[key]!.$2,
                      selected: _icon == key,
                      color: _color,
                      onTap: () => setState(() => _icon = key),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 20),
            R11Pill(
              key: const Key('subject-save'),
              label: '保存科目',
              primary: true,
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }
}

class _IconTile extends StatelessWidget {
  const _IconTile({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.color,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final bool selected;
  final int color;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final palette = P2Palette.of(context);
    final ink = r12Ink(Color(color), palette.surface);
    final reduced = MediaQuery.disableAnimationsOf(context);
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            P2HapticScope.selection(context);
            onTap();
          },
          child: AnimatedContainer(
            duration: reduced
                ? Duration.zero
                : const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: selected ? ink.withValues(alpha: .14) : palette.inset,
              borderRadius: BorderRadius.circular(selected ? 16 : 12),
              border: Border.all(
                color: selected ? ink : palette.line,
                width: selected ? 1.6 : 1,
              ),
            ),
            child: AnimatedScale(
              scale: selected ? 1.1 : 1,
              duration: reduced
                  ? Duration.zero
                  : const Duration(milliseconds: 260),
              curve: Curves.easeOutBack,
              child: Icon(
                icon,
                size: 22,
                color: selected ? ink : palette.ink.withValues(alpha: .78),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
