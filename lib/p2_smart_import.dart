import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'domain/calendar.dart';
import 'domain/csv_backup.dart';
import 'domain/csv_import.dart';
import 'domain/models.dart';
import 'domain/occurrence_resolver.dart';
import 'importing/import_document.dart';
import 'importing/import_plan.dart';
import 'importing/import_review_data.dart';
import 'importing/school_time_presets.dart';
import 'local_csv.dart';
import 'local_preferences.dart';
import 'p2_import_editors.dart';
import 'p2_import_history.dart';
import 'p2_import_surface.dart';
import 'p2_import_preview.dart';
import 'p2_palette.dart';
import 'p2_inputs.dart';
import 'p2_motion.dart';
import 'p2_popup.dart' show P2DropdownField;
import 'p2_setup.dart' show P2SlotEditor;
import 'p2_store.dart';
import 'p2_visual.dart';

part 'p2_import_review.dart';
part 'p2_import_grouped_review.dart';
part 'p2_import_review_forms.dart';

class P2CsvImportPage extends StatefulWidget {
  const P2CsvImportPage({
    super.key,
    required this.store,
    this.files = const LocalCsv(),
    this.onboarding = false,
    this.pickOnOpen = false,
    this.decoder,
  });
  final P2Store store;
  final LocalCsv files;
  final bool onboarding, pickOnOpen;
  final Future<SmartImportDocument> Function(SmartImportRequest)? decoder;
  @override
  State<P2CsvImportPage> createState() => _SmartImportState();
}

class _SmartImportState extends State<P2CsvImportPage> {
  late String targetId;
  late int revision;
  late ScheduleSnapshot base;
  SmartImportRequest? request;
  SmartImportDocument? document;
  SmartImportPlan? plan;
  List<SmartImportRow> rows = [];
  List<PeriodSlot> periods = [];
  CalendarDate? monday;
  final weeks = TextEditingController(), name = TextEditingController();
  final weeksFocus = FocusNode();
  String calendarSource = '待补充', timesSource = '待补充';
  String? message, error, committedId, draftId;
  bool busy = false,
      newTable = false,
      reuseAcknowledged = false,
      committing = false;
  int operation = 0;
  Timer? draftTimer;
  bool allowPop = false;
  bool leaving = false;
  bool draftDirty = false;
  int draftGeneration = 0;
  List<Map<String, dynamic>> drafts = [], previous = [];
  Map<String, Map<String, dynamic>> recipes = {};
  final Set<int> updates = {};
  final calendarKey = GlobalKey(), timesKey = GlobalKey();
  final scroll = ScrollController();
  List<ImportCourseGroup> reviewGroups = [];
  List<List<String>> reviewIssues = [];
  ImportPreviewData reviewPreview = ImportPreviewData.fromRows(const []);
  final Map<String, bool> expandedGroups = {};
  final Map<String, int> groupPages = {};
  final Map<String, GlobalKey> groupKeys = {};
  final Map<int, GlobalKey> rowKeys = {};
  final targetKey = GlobalKey(), consentKey = GlobalKey();
  @override
  void initState() {
    super.initState();
    adoptTarget();
    unawaited(loadSupport());
    if (widget.pickOnOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && ModalRoute.isCurrentOf(context) == true) {
          unawaited(pick());
        }
      });
    }
  }

  void adoptTarget() {
    targetId = widget.store.activeTimetableId;
    base = widget.store.snapshot!;
    revision = base.revision;
    newTable = base.term != null;
    monday = base.term?.firstMonday;
    weeks.text = base.term?.totalWeeks.toString() ?? '';
    periods = List.of(base.periods);
    calendarSource = monday == null ? '待补充' : '沿用当前课表';
    timesSource = periods.isEmpty ? '待补充' : '沿用当前课表';
    name.text = uniqueName('导入课表');
  }

  String uniqueName(String value) {
    final clean = value.replaceAll(RegExp(r'[\\/:*?"<>|]'), ' ').trim();
    final seed = (clean.isEmpty ? '导入课表' : clean).characters
        .take(18)
        .toString();
    final used = widget.store.timetables
        .map((t) => t.name.toLowerCase())
        .toSet();
    if (!used.contains(seed.toLowerCase())) return seed;
    var n = 2;
    while (used.contains('$seed $n'.toLowerCase())) {
      n++;
    }
    return '$seed $n';
  }

  String explain(Object e) => e is PlatformException
      ? e.message ?? '无法读取文件'
      : e.toString().replaceFirst(
          RegExp(r'^(FormatException|Bad state|Invalid argument):\s*'),
          '',
        );
  String get formatKey => document == null
      ? ''
      : '${document!.format}:${document!.headers.map((s) => s.toLowerCase().replaceAll(RegExp(r'\s'), '')).join('|')}';
  Future<SmartImportDocument> decode(SmartImportRequest input) =>
      widget.decoder?.call(input) ?? compute(parseSmartImport, input);

  void cancelRecognition() {
    operation++;
    draftTimer?.cancel();
    setState(() {
      busy = false;
      request = null;
      document = null;
      rows = [];
      plan = null;
      draftId = null;
      draftDirty = false;
    });
    unawaited(loadSupport());
  }

  Future<void> returnedFromHistory() async {
    if (widget.store.activeTimetableId != targetId) {
      setState(() => error = '当前课表已切换，请刷新并重新核对后继续。');
      return;
    }
    final changedRevision = widget.store.snapshot!.revision != revision;
    if (changedRevision) {
      base = widget.store.snapshot!;
      revision = base.revision;
    }
    await loadSupport();
    await readPrevious();
    if (mounted) {
      setState(() {
        if (changedRevision) message = '课表已变化，已刷新比较结果，请重新核对。';
        rebuild();
      });
    }
  }

  Future<void> loadSupport() async {
    try {
      final d = await widget.store.loadImportDrafts();
      final r = await widget.store.loadImportRecipes();
      if (mounted) {
        setState(() {
          drafts = d;
          recipes = r;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = '导入草稿暂时无法读取，原有课表保持不变。');
    }
  }

  Future<void> readPrevious() async {
    final token = operation;
    final key = formatKey;
    final history = await widget.store.loadImportHistory(targetId);
    if (!mounted || token != operation || key != formatKey) return;
    final result = <Map<String, dynamic>>[];
    final seen = <String>{};
    for (final record in history) {
      if (record['undone'] == 1) continue;
      try {
        final p = jsonDecode(record['provenance'] as String) as Map;
        if (p['formatKey'] != formatKey) continue;
        for (final item in p['rows'] as List? ?? []) {
          final row = Map<String, dynamic>.from(item as Map);
          final ids = [
            ...List<String>.from(row['ruleIds'] as List? ?? []),
            ...List<String>.from(row['additionIds'] as List? ?? []),
          ]..sort();
          final identity = ids.isEmpty
              ? '${row['identity']}|${row['sourceKey']}'
              : jsonEncode(ids);
          if (seen.add(identity)) {
            result.add(row);
          }
        }
      } catch (_) {}
    }
    previous = result;
  }

  Future<void> pick({bool times = false}) async {
    if (busy) return;
    final op = ++operation;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      draftTimer?.cancel();
      await saveDraft();
      final file = await widget.files.pick();
      if (!mounted || op != operation || file == null) return;
      if (widget.store.activeTimetableId != targetId ||
          widget.store.snapshot!.revision != revision) {
        throw StateError('当前课表已变化，请刷新并重新核对后再选择文件。');
      }
      final input = SmartImportRequest(name: file.name, text: file.text);
      if (!times) {
        setState(() {
          adoptTarget();
          request = input;
          document = null;
          rows = [];
          plan = null;
          draftId = null;
          committedId = null;
        });
      }
      final doc = await decode(input);
      if (!mounted || op != operation) return;
      if (times) {
        if (doc.periods.isEmpty) {
          throw const FormatException('没有识别出作息，请选择包含节次、开始时间、结束时间的作息表。');
        }
        changed(() {
          periods = doc.periods;
          timesSource = '来自 ${file.name}';
        });
      } else {
        await acceptDocument(input, doc, token: op);
      }
      if (op == operation) saveSoon();
    } catch (e) {
      if (mounted && op == operation) setState(() => error = explain(e));
    } finally {
      if (mounted && op == operation) setState(() => busy = false);
    }
  }

  Future<void> acceptDocument(
    SmartImportRequest input,
    SmartImportDocument doc, {
    bool remembered = true,
    int? token,
  }) async {
    if (!mounted || token != null && token != operation) return;
    if (doc.backup == null && doc.rows.isEmpty && doc.sheetNames.length < 2) {
      throw FormatException(
        doc.periods.isNotEmpty
            ? '这是作息表，请先选择课程文件，再通过“导入配套作息表”补充时间。'
            : '文件中没有课程安排，请检查是否只有表头。',
      );
    }
    final key =
        '${doc.format}:${doc.headers.map((s) => s.toLowerCase().replaceAll(RegExp(r'\s'), '')).join('|')}';
    final recipe = recipes[key];
    if (remembered &&
        recipe?['mapping'] is Map &&
        input.mapping.isEmpty &&
        doc.backup == null &&
        doc.headers.isNotEmpty) {
      final m = (recipe!['mapping'] as Map).map(
        (k, v) => MapEntry(k.toString(), (v as num).toInt()),
      );
      if (m.values.every((v) => v < doc.headers.length)) {
        final next = SmartImportRequest(
          name: input.name,
          text: input.text,
          mapping: m,
          sheetIndex: input.sheetIndex,
        );
        final parsed = await decode(next);
        if (mounted && (token == null || token == operation)) {
          await acceptDocument(next, parsed, remembered: false, token: token);
        }
        return;
      }
    }
    request = input;
    document = doc;
    rows = List.of(doc.rows);
    expandedGroups.clear();
    groupPages.clear();
    groupKeys.clear();
    rowKeys.clear();
    updates.clear();
    reuseAcknowledged = false;
    committedId = null;
    draftId = widget.store.newId('import-draft');
    if (doc.firstMonday != null) {
      monday = doc.firstMonday;
      calendarSource = '来自文件';
    }
    if (doc.totalWeeks != null) {
      weeks.text = doc.totalWeeks.toString();
      calendarSource = '来自文件';
    }
    if (doc.firstMonday == null && doc.totalWeeks != null) {
      calendarSource = '周数来自文件 · 首周请核对';
    }
    if (doc.firstMonday != null && doc.totalWeeks == null) {
      calendarSource = '首周来自文件 · 周数请核对';
    }
    if (doc.periods.isNotEmpty) {
      periods = doc.periods;
      timesSource = '来自文件';
    }
    name.text = uniqueName(input.name.replaceFirst(RegExp(r'\.[^.]+$'), ''));
    // Support reads can yield to a rebuild; publish aligned presentation data
    // before the first await, never a new document with the old row cache.
    plan = null;
    refreshReview();
    await readPrevious();
    if (mounted && (token == null || token == operation)) {
      setState(() {
        message = null;
        rebuild();
      });
    }
  }

  bool get needsTimes => rows.any(
    (r) => r.included && (r.startMinute == null || r.endMinute == null),
  );
  TeachingTerm? get term {
    final total = int.tryParse(weeks.text.trim());
    if (monday == null ||
        monday!.weekday != 1 ||
        total == null ||
        total < 1 ||
        total > 60) {
      return null;
    }
    return TeachingTerm(
      id: base.term?.id ?? 'import-term',
      firstMonday: monday!,
      totalWeeks: total,
    );
  }

  void rebuild() {
    plan = null;
    if (document?.backup != null ||
        term == null ||
        (needsTimes && periods.isEmpty)) {
      refreshReview();
      return;
    }
    try {
      plan = SmartImportPlanner.plan(
        current: newTable ? ScheduleSnapshot(revision: revision) : base,
        rows: rows,
        term: term!,
        periods: periods,
        newId: widget.store.newId,
        previous: newTable ? const [] : previous,
        updateRows: updates,
      );
    } catch (e) {
      error = explain(e);
    }
    refreshReview();
  }

  void changed(VoidCallback action) {
    setState(() {
      reuseAcknowledged = false;
      error = null;
      action();
      rebuild();
    });
    saveSoon();
  }

  void updateView(VoidCallback action) {
    if (mounted) setState(action);
  }

  void saveSoon() {
    draftTimer?.cancel();
    if (request == null || committedId != null) return;
    draftDirty = true;
    allowPop = false;
    draftGeneration++;
    draftTimer = Timer(
      const Duration(milliseconds: 500),
      () => unawaited(saveDraft()),
    );
  }

  Future<void> saveDraft() async {
    final input = request, id = draftId;
    if (input == null || id == null) return;
    final generation = draftGeneration;
    final value = <String, dynamic>{
      'version': 1,
      'targetId': targetId,
      'request': input.toJson(),
      'rows': rows.map((r) => r.toJson()).toList(),
      'monday': monday?.iso,
      'weeks': weeks.text,
      'newTable': newTable,
      'name': name.text,
      'calendarSource': calendarSource,
      'timesSource': timesSource,
      'updates': updates.toList(),
      'periods': periods
          .map(
            (p) => {
              'id': p.id,
              'label': p.label,
              'start': p.startMinute,
              'end': p.endMinute,
              'order': p.order,
              'session': p.session?.name,
            },
          )
          .toList(),
    };
    try {
      await widget.store.saveImportDraft(id, value);
      if (generation == draftGeneration) draftDirty = false;
    } catch (e) {
      if (mounted) setState(() => error = '草稿暂时无法保存：${explain(e)}');
    }
  }

  Future<void> leave() async {
    if (busy || leaving) return;
    leaving = true;
    draftTimer?.cancel();
    if (committedId == null && draftDirty) {
      await saveDraft();
      if (!mounted) return;
      if (draftDirty && await confirm('草稿尚未保存', '是否放弃本次未保存的修改并退出？') != true) {
        leaving = false;
        return;
      }
    }
    if (!mounted) return;
    setState(() => allowPop = true);
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    await Navigator.maybePop(context, committedId != null);
    leaving = false;
  }

  Future<void> resume(Map<String, dynamic> draft) async {
    if (busy) return;
    final op = ++operation;
    setState(() => busy = true);
    try {
      if (draft['version'] != 1) {
        throw const FormatException('草稿版本暂不支持，原草稿已保留。');
      }
      if (draft['targetId'] != widget.store.activeTimetableId) {
        await widget.store.switchTimetable(draft['targetId'] as String);
        if (!mounted || op != operation) return;
        adoptTarget();
      }
      final input = SmartImportRequest.fromJson(
        Map<String, dynamic>.from(draft['request'] as Map),
      );
      final doc = await decode(input);
      if (!mounted || op != operation) return;
      request = input;
      document = doc;
      draftId = draft['id'] as String;
      rows = (draft['rows'] as List)
          .map(
            (v) => SmartImportRow.fromJson(Map<String, dynamic>.from(v as Map)),
          )
          .toList();
      monday = draft['monday'] == null
          ? null
          : CalendarDate.parse(draft['monday'] as String);
      weeks.text = draft['weeks'] as String;
      name.text = draft['name'] as String;
      newTable = draft['newTable'] as bool;
      calendarSource = draft['calendarSource'] as String? ?? '草稿';
      timesSource = draft['timesSource'] as String? ?? '草稿';
      periods = (draft['periods'] as List).map((v) {
        final p = Map<String, dynamic>.from(v as Map);
        return PeriodSlot(
          id: p['id'] as String,
          label: p['label'] as String,
          startMinute: p['start'] as int,
          endMinute: p['end'] as int,
          order: p['order'] as int,
          session: p['session'] == null
              ? null
              : SchoolSession.values.byName(p['session'] as String),
        );
      }).toList();
      updates
        ..clear()
        ..addAll(List<int>.from(draft['updates'] as List? ?? []));
      plan = null;
      expandedGroups.clear();
      groupPages.clear();
      refreshReview();
      await readPrevious();
      if (mounted && op == operation) {
        setState(() {
          message = '已恢复导入草稿，请核对后保存';
          error = null;
          rebuild();
        });
      }
    } catch (e) {
      if (mounted && op == operation) setState(() => error = explain(e));
    } finally {
      if (mounted && op == operation) setState(() => busy = false);
    }
  }

  Future<bool?> confirm(String title, String text) => showP2Dialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(text),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('确认'),
        ),
      ],
    ),
  );
  Future<void> mapping() async {
    if (document == null || request == null) return;
    final m = await Navigator.push<Map<String, int>>(
      context,
      MaterialPageRoute(
        builder: (_) => P2ImportMappingPage(document: document!),
      ),
    );
    if (!mounted || m == null) return;
    if (rows.asMap().entries.any(
      (e) =>
          e.key < document!.rows.length &&
          jsonEncode(e.value.toJson()) !=
              jsonEncode(document!.rows[e.key].toJson()),
    )) {
      if (await confirm('重新识别全部课程？', '手动修正的内容将按新的列对应重新读取，原文件保持不变。') != true ||
          !mounted) {
        return;
      }
    }
    await reparse(
      SmartImportRequest(
        name: request!.name,
        text: request!.text,
        mapping: m,
        sheetIndex: request!.sheetIndex,
      ),
    );
  }

  Future<void> reparse(SmartImportRequest input) async {
    if (busy) return;
    final op = ++operation;
    setState(() => busy = true);
    try {
      await saveDraft();
      final doc = await decode(input);
      if (mounted && op == operation) {
        await acceptDocument(input, doc, remembered: false, token: op);
        if (op == operation) saveSoon();
      }
    } catch (e) {
      if (mounted && op == operation) setState(() => error = explain(e));
    } finally {
      if (mounted && op == operation) setState(() => busy = false);
    }
  }

  Future<void> edit(int i) async {
    final next = await Navigator.push<SmartImportRow>(
      context,
      MaterialPageRoute(
        builder: (_) => P2ImportRowEditor(row: rows[i], schedule: base),
      ),
    );
    if (mounted && next != null) {
      changed(() => rows[i] = next);
      await focusRow(i);
    }
  }

  Future<void> editTimes() async {
    final result = await Navigator.push<List<PeriodSlot>>(
      context,
      MaterialPageRoute(
        builder: (ctx) => P2BrandedScaffold(
          title: '学校作息',
          onBack: () => Navigator.maybePop(ctx),
          body: P2SlotEditor(
            initial: periods,
            confirmLabel: '应用到导入预览',
            onConfirm: (value) async {
              Navigator.pop(ctx, value);
            },
          ),
        ),
      ),
    );
    if (mounted && result != null) {
      changed(() {
        periods = result;
        timesSource = '用户确认';
      });
    }
  }

  Future<void> reuseTimes(String id) async {
    try {
      final p = recipes[id]!;
      final result = (p['periods'] as List).map((v) {
        final s = Map<String, dynamic>.from(v as Map);
        return PeriodSlot(
          id: widget.store.newId('slot'),
          label: s['label'] as String,
          startMinute: s['start'] as int,
          endMinute: s['end'] as int,
          order: s['order'] as int,
          session: s['session'] == null
              ? null
              : SchoolSession.values.byName(s['session'] as String),
        );
      }).toList();
      changed(() {
        periods = result;
        timesSource = '沿用「${p['name']}」作息';
      });
    } catch (e) {
      if (mounted) setState(() => error = explain(e));
    }
  }

  Future<void> chooseSchoolPreset(SchoolTimePreset preset) async {
    final accepted = await showP2Dialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${preset.school} · 作息参考'),
        scrollable: true,
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(preset.scope),
            const SizedBox(height: 12),
            for (var i = 0; i < preset.times.length; i++)
              Text('第${i + 1}节  ${preset.times[i].$1}–${preset.times[i].$2}'),
            const SizedBox(height: 12),
            const Text('资料来源', style: TextStyle(fontWeight: FontWeight.w600)),
            SelectableText(
              preset.source,
              style: const TextStyle(fontSize: 11, height: 1.5),
            ),
            const SizedBox(height: 8),
            const Text('请对照本校当前作息；应用后仍可修改。'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('核对后使用'),
          ),
        ],
      ),
    );
    if (accepted == true && mounted) {
      changed(() {
        periods = preset.periods;
        timesSource = '${preset.school} · 2024–2025公开参考（已确认）';
      });
    }
  }

  Future<void> reuseFromTimetable(String id) async {
    try {
      final source = await widget.store.readTimetable(id);
      if (!mounted) return;
      if (source.periods.isEmpty) throw StateError('这份课表尚未建立学校作息');
      changed(() {
        periods = source.periods;
        timesSource =
            '沿用「${widget.store.timetables.firstWhere((t) => t.id == id).name}」作息';
      });
    } catch (e) {
      if (mounted) setState(() => error = explain(e));
    }
  }

  Future<void> commit() async {
    if (busy || document == null) return;
    if (widget.store.activeTimetableId != targetId ||
        widget.store.snapshot!.revision != revision) {
      setState(() => error = '课表已变化，请刷新并重新核对后再保存。');
      return;
    }
    final archive = document!.backup;
    if (archive == null && !(plan?.canCommit ?? false)) return;
    if (archive == null &&
        plan!.reusedCourses.isNotEmpty &&
        !reuseAcknowledged) {
      return;
    }
    final affectsExisting =
        !newTable &&
        base.courses.isNotEmpty &&
        (archive != null ||
            term?.firstMonday != base.term?.firstMonday ||
            term?.totalWeeks != base.term?.totalWeeks ||
            periods.any(
              (p) => base.periods.any(
                (old) =>
                    old.id == p.id &&
                    (p.startMinute != old.startMinute ||
                        p.endMinute != old.endMinute),
              ),
            ));
    if (affectsExisting) {
      if (await confirm(
                '确认影响当前课表？',
                archive != null
                    ? '完整备份将替换这份课表的校历、作息、课程和单次变动。其他课表保持。'
                    : '校历或作息变化会影响已有课程和提醒。请核对预览，也可选择新建课表。',
              ) !=
              true ||
          !mounted) {
        return;
      }
    }
    final draft = archive == null
        ? plan!.draft
        : CsvBackup.forRestore(
            archive,
            newTable ? ScheduleSnapshot(revision: revision) : base,
          );
    final batch = widget.store.newId('import');
    setState(() {
      busy = true;
      committing = true;
      error = null;
    });
    try {
      if (widget.onboarding) {
        await widget.store.savePreferences(
          widget.store.preferences.copyWith(
            optionalSetupStage: OptionalSetupStage.appearance,
            setupCsvPending: false,
          ),
        );
      }
      await widget.store.commitImport(
        id: batch,
        targetId: targetId,
        expectedRevision: revision,
        draft: draft,
        filename: request!.name,
        newTimetableName: newTable ? name.text.trim() : null,
        provenance: {
          'formatKey': formatKey,
          'rows': plan?.provenance ?? [],
          'backup': archive != null,
        },
      );
      draftTimer?.cancel();
      final oldDraft = draftId;
      draftId = null;
      String? warning;
      try {
        if (oldDraft != null) await widget.store.deleteImportDraft(oldDraft);
        if (document!.headers.isNotEmpty) {
          await widget.store.saveImportRecipe(formatKey, {
            'mapping': document!.mapping,
          });
        }
        if (periods.isNotEmpty) {
          await widget.store.saveImportRecipe(
            'times:${widget.store.activeTimetableId}',
            {
              'name': widget.store.activeTimetableName,
              'periods': periods
                  .map(
                    (p) => {
                      'label': p.label,
                      'start': p.startMinute,
                      'end': p.endMinute,
                      'order': p.order,
                      'session': p.session?.name,
                    },
                  )
                  .toList(),
            },
          );
        }
      } catch (_) {
        warning = '课表已保存，格式记忆或草稿清理暂未完成。';
      }
      widget.store.announceSaved(
        message: archive == null ? '课表已导入' : '课表备份已恢复',
      );
      if (mounted) {
        setState(() {
          committedId = batch;
          targetId = widget.store.activeTimetableId;
          revision = widget.store.snapshot!.revision;
          message = warning ?? '已保存到「${widget.store.activeTimetableName}」';
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = explain(e));
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          committing = false;
        });
      }
    }
  }

  Future<void> undo() async {
    final batch = committedId;
    if (batch == null || busy) return;
    try {
      final check = await widget.store.previewImportUndo(batch);
      if (!mounted) return;
      if (check['canUndo'] != true) {
        setState(() => error = (check['conflicts'] as List).join('\n'));
        return;
      }
      final expected = widget.store.snapshot!.revision;
      if (await confirm('撤销本次导入？', check['summary'] as String) != true ||
          !mounted) {
        return;
      }
      setState(() => busy = true);
      await widget.store.undoImport(batch, expectedRevision: expected);
      if (mounted) {
        setState(() {
          committedId = null;
          message = '本次导入已撤销';
          adoptTarget();
          rebuild();
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = explain(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> preview() async {
    final data = document?.backup ?? plan?.draft;
    if (data?.term == null) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => _ImportWeekPreview(snapshot: data!)),
    );
  }

  void jump(GlobalKey key) {
    unawaited(focusReviewKey(key));
  }

  @override
  void dispose() {
    operation++;
    draftTimer?.cancel();
    weeks.dispose();
    weeksFocus.dispose();
    name.dispose();
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => review(context);
}
