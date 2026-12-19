import 'package:flutter/material.dart';

import 'domain/csv_backup.dart';
import 'domain/course_csv.dart';
import 'local_csv.dart';
import 'p2_csv_import.dart';
import 'p2_store.dart';
import 'p2_visual.dart';
import 'p2_import_surface.dart';

class P2BackupPage extends StatefulWidget {
  const P2BackupPage({
    super.key,
    required this.store,
    this.files = const LocalCsv(),
  });
  final P2Store store;
  final LocalCsv files;
  @override
  State<P2BackupPage> createState() => _BackupExportState();
}

class _BackupExportState extends State<P2BackupPage> {
  bool busy = false;
  String? notice;
  late final target = widget.store.activeTimetableId;
  Future<void> export({bool editable = false}) async {
    if (busy) return;
    setState(() {
      busy = true;
      notice = null;
    });
    try {
      if (widget.store.activeTimetableId != target) {
        throw StateError('课表已切换，请重新打开备份页面');
      }
      final csv = editable
          ? CourseCsv.encode(widget.store.snapshot!)
          : CsvBackup.encode(widget.store.snapshot!);
      final name = widget.store.activeTimetableName.replaceAll(
        RegExp(r'[\\/:*?"<>|]'),
        '_',
      );
      final day = DateTime.now().toIso8601String().substring(0, 10);
      final saved = await widget.files.saveBackup(
        csv,
        '课汐_${name}_${editable ? '课程表' : '课表备份'}_$day.csv',
      );
      if (saved && mounted) {
        setState(
          () => notice = editable
              ? '课程CSV已导出，可编辑后通过“导入课表”导回。'
              : '完整备份已导出，可通过“导入课表”识别并恢复。',
        );
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => notice = e.toString().replaceFirst(
            RegExp(r'^(FormatException|Bad state):\s*'),
            '',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.store.snapshot!;
    return P2BrandedScaffold(
      title: '课表备份',
      onBack: () => Navigator.maybePop(context),
      body: P2PageList(
        padding: const EdgeInsets.fromLTRB(18, p2BackToolbarExtent + 8, 18, 36),
        children: [
          P2PageIntro(
            eyebrow: 'BACKUP',
            title: '保存一份完整课表',
            description:
                '当前课表：${widget.store.activeTimetableName}。包含校历、作息、课程及单次变动，不含个人资料与应用设置。',
          ),
          const SizedBox(height: 18),
          P2ImportSection(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '${data.courses.length}门课程 · ${data.rules.length}条节次安排 · ${data.changes.length + data.additions.length}条单次变动',
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  key: const Key('backup-export'),
                  onPressed: busy || data.term == null ? null : () => export(),
                  icon: const Icon(Icons.download_rounded),
                  label: Text(busy ? '正在导出…' : '导出完整备份'),
                ),
                const SizedBox(height: 8),
                const Text(
                  '请将文件保存在应用之外，保持备份内容原样。',
                  style: TextStyle(fontSize: 12, height: 1.6),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          P2ImportSection(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('可编辑课程表', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                const Text(
                  '带上校历、作息与实际课程安排，适合用 Excel 修改或分享。停课已排除，调课与补课按实际日期导出。',
                ),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  key: const Key('course-csv-export'),
                  onPressed: busy || data.term == null
                      ? null
                      : () => export(editable: true),
                  icon: const Icon(Icons.table_view_rounded),
                  label: const Text('导出可编辑 CSV'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            key: const Key('backup-pick'),
            onPressed: busy
                ? null
                : () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => P2CsvImportPage(
                        store: widget.store,
                        files: widget.files,
                      ),
                    ),
                  ),
            icon: const Icon(Icons.upload_file_rounded),
            label: const Text('导入课表或恢复备份'),
          ),
          if (notice != null)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Text(notice!, style: const TextStyle(height: 1.6)),
            ),
        ],
      ),
    );
  }
}
