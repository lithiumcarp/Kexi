import 'package:flutter/material.dart';

import 'local_storage.dart';
import 'p2_motion.dart';
import 'p2_store.dart';
import 'p2_visual.dart';
import 'p2_import_surface.dart';

class P2ImportHistoryPage extends StatefulWidget {
  const P2ImportHistoryPage({super.key, required this.store});
  final P2Store store;
  @override
  State<P2ImportHistoryPage> createState() => _HistoryState();
}

class _HistoryState extends State<P2ImportHistoryPage> {
  List<Map<String, Object?>> rows = [];
  String? error;
  bool busy = true;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final value = await widget.store.loadImportHistory(
        widget.store.activeTimetableId,
      );
      if (mounted) setState(() => rows = value);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> undo(String id) async {
    setState(() => busy = true);
    try {
      final preview = await widget.store.previewImportUndo(id);
      if (!mounted) return;
      if (preview['canUndo'] != true) {
        setState(() => error = (preview['conflicts'] as List).join('\n'));
        return;
      }
      final revision = widget.store.snapshot!.revision;
      final ok = await showP2Dialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('撤销这次导入？'),
          content: Text(preview['summary'] as String),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('确认撤销'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
      await widget.store.undoImport(id, expectedRevision: revision);
      widget.store.announceSaved(message: '已撤销导入');
      await load();
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => P2BrandedScaffold(
    title: '导入记录',
    onBack: () => Navigator.maybePop(context),
    body: ListView.builder(
      padding: const EdgeInsets.fromLTRB(18, p2BackToolbarExtent + 8, 18, 36),
      itemCount: rows.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              P2PageIntro(
                eyebrow: 'IMPORT · 记录',
                title: '每次导入都有迹可循',
                description:
                    '当前课表：${widget.store.activeTimetableName}。撤销前会比较后续修改。',
              ),
              if (busy) const LinearProgressIndicator(),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Text(
                    error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              if (!busy && rows.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 18),
                  child: Text('还没有导入记录'),
                ),
              const SizedBox(height: 18),
            ],
          );
        }
        final item = rows[index - 1];
        final undone = item['undone'] == 1;
        return Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: P2ImportSection(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  item['filename'] as String,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Text(
                  DateTime.fromMillisecondsSinceEpoch(item['created_ms'] as int)
                      .toLocal()
                      .toString()
                      .substring(0, 16),
                  style: const TextStyle(fontSize: 12),
                ),
                const SizedBox(height: 8),
                if (undone)
                  const Text('已撤销')
                else
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: busy ? null : () => undo(item['id'] as String),
                      child: const Text('核对并撤销'),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

class P2ImportSupportPage extends StatefulWidget {
  const P2ImportSupportPage({super.key, required this.store});
  final P2Store store;
  @override
  State<P2ImportSupportPage> createState() => _SupportState();
}

class _SupportState extends State<P2ImportSupportPage> {
  int? bytes;
  int drafts = 0;
  String? error;
  bool busy = false;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final size = await widget.store.importSupportBytes();
      final data = await widget.store.loadImportDrafts();
      if (mounted) {
        setState(() {
          bytes = size;
          drafts = data.length;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    }
  }

  Future<void> clear() async {
    final ok = await showP2Dialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('清理导入辅助数据？'),
        content: const Text('删除尚未保存的导入草稿和记住的格式、作息方案。正式课表和可撤销的导入历史保留。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('清理'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => busy = true);
    try {
      await widget.store.clearImportSupport();
      await load();
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => P2BrandedScaffold(
    title: '导入数据管理',
    onBack: () => Navigator.maybePop(context),
    body: P2PageList(
      padding: const EdgeInsets.fromLTRB(18, p2BackToolbarExtent + 8, 18, 36),
      children: [
        const P2PageIntro(
          eyebrow: 'IMPORT · 本机存储',
          title: '整理导入资料',
          description: '草稿、格式记忆、作息方案与导入记录保存在本机，属于课程数据库的一部分。',
        ),
        const SizedBox(height: 18),
        P2ImportSection(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                bytes == null ? '正在统计…' : storageSize(bytes!),
                style: const TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text('$drafts 份未完成草稿 · 数据净内容大小'),
              const SizedBox(height: 14),
              OutlinedButton(
                onPressed: busy ? null : clear,
                child: const Text('清理草稿与格式记忆'),
              ),
              TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => P2ImportHistoryPage(store: widget.store),
                  ),
                ),
                child: const Text('查看导入记录'),
              ),
            ],
          ),
        ),
        if (error != null) Text(error!),
      ],
    ),
  );
}
