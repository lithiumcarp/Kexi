import '../p2_motion.dart';

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../p2_palette.dart';
import '../p2_liquid_glass.dart';
import '../p2_top_blur.dart';
import '../p2_visual.dart';
import 'ai_client.dart';
import 'ai_context.dart';
import 'ai_controller.dart';
import 'ai_connection.dart';
import 'ai_settings_page.dart';
import 'ai_chat_text.dart';
import 'ai_ui_protocol.dart';
import 'ai_controls.dart';
import 'ai_model_manager.dart';
export 'ai_settings_page.dart';
import 'ai_quota_panel.dart';
import 'ai_advanced_settings.dart';
import 'ai_activity_indicator.dart';
import 'ai_ui_selector.dart';
import 'ai_action_card.dart';
import 'ai_suggestions.dart';
import 'ai_time.dart';

String aiMoney(int nanos) => '\$${(nanos / 1000000000).toStringAsFixed(5)}';

class AiPage extends StatefulWidget {
  const AiPage({
    super.key,
    required this.ai,
    required this.contextProvider,
    this.onCourse,
    this.initialPrompt,
    this.initialDraft,
    this.focusInput = false,
  });
  final AiController ai;
  final String? initialPrompt;
  final String? initialDraft;
  final bool focusInput;
  final AiScheduleContext Function() contextProvider;
  final ValueChanged<Map<String, dynamic>>? onCourse;
  @override
  State<AiPage> createState() => _AiPageState();
}

class _AiPageState extends State<AiPage> with WidgetsBindingObserver {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _composerKey = GlobalKey();
  final _effortKey = GlobalKey();
  final _quotaKey = GlobalKey();
  List<(IconData, String)> _suggestions = aiPickWelcomePrompts();
  double _composerHeight = 180;
  bool _measureQueued = false;
  int _lastLength = 0;
  bool _scrollQueued = false;
  bool _following = true, _draggingList = false;
  bool _initialPending = false;
  bool _wasBusy = false, _hadDraft = false;
  AiMessage? _arrivingReply;
  AiController get ai => widget.ai;
  void _measureComposer() {
    if (_measureQueued) return;
    _measureQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measureQueued = false;
      if (!mounted) return;
      final box = _composerKey.currentContext?.findRenderObject();
      if (box is RenderBox &&
          box.hasSize &&
          (box.size.height - _composerHeight).abs() > .5) {
        final follow = _following && !_draggingList && _scroll.hasClients;
        setState(() => _composerHeight = box.size.height);
        if (follow) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _following && !_draggingList && _scroll.hasClients) {
              _scroll.jumpTo(_scroll.position.maxScrollExtent);
            }
          });
        }
      }
    });
  }

  Rect _anchor(GlobalKey key) {
    final box = key.currentContext!.findRenderObject()! as RenderBox;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  /// Anchored panels capture the anchor once. Opening one while the keyboard
  /// is up left it floating where the button *was* after the keyboard closed
  /// (R11 device report). Close the keyboard first and wait until the inset
  /// settles, then measure the anchor.
  Future<bool> _settleKeyboard() async {
    if (MediaQuery.viewInsetsOf(context).bottom <= 0) return true;
    FocusManager.instance.primaryFocus?.unfocus();
    for (var i = 0; i < 40; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 16));
      if (!mounted) return false;
      if (View.of(context).viewInsets.bottom <= 0) break;
    }
    await WidgetsBinding.instance.endOfFrame;
    return mounted;
  }

  Future<void> _chooseEffort() async {
    if (ai.busy) return;
    if (!await _settleKeyboard() || !mounted) return;
    await showAiEffortPicker(
      context: context,
      anchor: _anchor(_effortKey),
      selected: ai.effort,
      connection: ai.connection,
      onPresetChanged: ai.selectPreset,
      onEffortChanged: (value) => ai.configure(effort: value),
      onReasoningChanged: ai.setReasoning,
    );
  }

  Future<void> _quota() async {
    if (!await _settleKeyboard() || !mounted) return;
    await showAiControlPanel<void>(
      context: context,
      anchor: _anchor(_quotaKey),
      title: ai.usePersonal ? '个人 API 用量' : '今日额度',
      builder: (_) => AiQuotaPanel(ai: ai),
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ai.attachView();
    ai.addListener(_changed);
    final initial = widget.initialPrompt;
    if (widget.initialDraft != null) _input.text = widget.initialDraft!;
    if (initial != null && initial.trim().isNotEmpty) {
      _initialPending = true;
      _input.text = initial;
      WidgetsBinding.instance.addPostFrameCallback((_) => _sendInitial());
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _measureComposer();
  }

  void _sendInitial() {
    if (mounted && _initialPending && ai.ready && ai.consent && !ai.busy) {
      _send();
    }
  }

  void _changed() {
    if (ai.busy && ai.draft.isNotEmpty) _hadDraft = true;
    if (_wasBusy && !ai.busy) {
      final last = ai.messages.lastOrNull;
      _arrivingReply = !_hadDraft && last?.role == 'assistant' ? last : null;
      _hadDraft = false;
    }
    _wasBusy = ai.busy;
    final len = ai.messages.length * 100000 + ai.draft.length;
    if (len != _lastLength && !_scrollQueued && _following && !_draggingList) {
      _scrollQueued = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _scrollQueued = false;
        if (mounted && _following && !_draggingList && _scroll.hasClients) {
          _scroll.jumpTo(_scroll.position.maxScrollExtent);
        }
      });
    }
    _lastLength = len;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // App-owned request continues. TickerMode pauses presentation in background.
  }

  @override
  void dispose() {
    ai.detachView();
    ai.removeListener(_changed);
    WidgetsBinding.instance.removeObserver(this);
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _configure({
    bool? consent,
    bool? readSchedule,
    AiEffort? effort,
  }) async {
    try {
      await ai.configure(
        consent: consent,
        readSchedule: readSchedule,
        effort: effort,
      );
      if (consent == true) _sendInitial();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('设置未保存，请稍后重试。')));
      }
    }
  }

  Future<void> _send([String? quick]) async {
    final text = quick ?? _input.text;
    if (text.trim().isEmpty || ai.busy || !ai.consent) return;
    _initialPending = false;
    final count = ai.messages.length;
    final timetable = ai.timetableId;
    _input.clear();
    _following = true;
    FocusManager.instance.primaryFocus?.unfocus();
    await ai.send(text, widget.contextProvider);
    if (mounted &&
        ai.error != null &&
        ai.messages.length == count &&
        ai.timetableId == timetable &&
        _input.text.isEmpty) {
      _input.text = text; // Preflight failure: preserve an unsent question.
    }
  }

  void _cancelInitial() {
    if (_initialPending) {
      _initialPending = false;
      _input.clear();
    }
  }

  void _newChat() {
    _cancelInitial();
    ai.newChat();
    setState(() => _suggestions = aiPickWelcomePrompts(previous: _suggestions));
  }

  Future<void> _history() async {
    _cancelInitial();
    final items = await ai.history();
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => P2BrandedScaffold(
          title: '聊天记录',
          onBack: () => Navigator.pop(context),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(18, 90, 18, 24),
            children: [
              const P2PageIntro(
                eyebrow: '课汐助手',
                title: '聊天记录',
                description: '仅显示当前课表的对话。删除记录不会重置今日额度。',
              ),
              const SizedBox(height: 18),
              if (items.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('还没有对话记录。'),
                ),
              for (final item in items)
                ListTile(
                  title: Text(item['title'] as String),
                  subtitle: Text(
                    aiDateTime(
                      DateTime.fromMillisecondsSinceEpoch(
                        item['created'] as int,
                      ),
                    ),
                  ),
                  leading: const Icon(Icons.chat_bubble_outline_rounded),
                  trailing: IconButton(
                    tooltip: '删除对话',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () async {
                      final confirm = await showP2Dialog<bool>(
                        context: context,
                        builder: (c) => AlertDialog(
                          title: const Text('删除这段对话？'),
                          content: const Text('课程和今日用量会保留。'),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(c, false),
                              child: const Text('取消'),
                            ),
                            TextButton(
                              onPressed: () => Navigator.pop(c, true),
                              child: const Text('删除'),
                            ),
                          ],
                        ),
                      );
                      if (confirm == true) {
                        await ai.deleteChat(item['id'] as int);
                        if (context.mounted) Navigator.pop(context);
                      }
                    },
                  ),
                  onTap: () async {
                    await ai.selectChat(item['id'] as int);
                    if (context.mounted) Navigator.pop(context);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AiUiSelector(
    source: ai,
    select: () => (
      ai.chatId,
      ai.messages.length,
      ai.messages.firstOrNull,
      ai.messages.lastOrNull,
      ai.consent,
      ai.busy,
      ai.timetableId,
      ai.timetableName,
      ai.effort,
      ai.builtInModel,
      ai.usePersonal,
      ai.readSchedule,
      ai.personalConnection,
      ai.ready,
      ai.credentialError,
      ai.remaining,
    ),
    builder: (context, _) {
      final palette = P2Palette.of(context);
      final top = MediaQuery.paddingOf(context).top;
      return Scaffold(
        resizeToAvoidBottomInset: true,
        backgroundColor: palette.background,
        body: SafeArea(
          top: false,
          bottom: true,
          child: LayoutBuilder(
            builder: (context, constraints) => Stack(
              fit: StackFit.expand,
              children: [
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [palette.background, palette.backgroundEnd],
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: NotificationListener<ScrollNotification>(
                    onNotification: (n) {
                      if (n.depth != 0) return false;
                      if (n is ScrollStartNotification &&
                          n.dragDetails != null) {
                        _draggingList = true;
                        _following = false;
                      } else if (n is ScrollEndNotification) {
                        _draggingList = false;
                        _following = n.metrics.extentAfter < 24;
                      }
                      return false;
                    },
                    child: ListView.builder(
                      controller: _scroll,
                      key: const Key('ai-chat-scroll'),
                      padding: EdgeInsets.fromLTRB(
                        18,
                        top + 96,
                        18,
                        _composerHeight + 24,
                      ),
                      itemCount: ai.messages.length + 2,
                      itemBuilder: (context, index) {
                        if (index == 0) {
                          if (!ai.consent) return _consent(context);
                          if (ai.messages.isEmpty && !ai.busy) {
                            return _welcome(context);
                          }
                          return const SizedBox.shrink();
                        }
                        if (index <= ai.messages.length) {
                          return _message(context, ai.messages[index - 1]);
                        }
                        return AiUiSelector(
                          source: ai,
                          select: () => (
                            ai.busy,
                            ai.draft,
                            ai.phase,
                            ai.waitElapsed,
                            ai.error,
                            ai.retryExhausted,
                            ai.publicSummary,
                            ai.backgroundIssue,
                          ),
                          builder: (context, _) => Column(
                            children: [
                              if (ai.busy) ...[
                                // R12: one quiet line — shimmering Thinking
                                // and a timer — then the streamed reply.
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    4,
                                    10,
                                    4,
                                    10,
                                  ),
                                  child: AiActivityIndicator(
                                    phase: ai.phase,
                                    elapsed: ai.waitElapsed,
                                    thinking: ai.draft.isEmpty,
                                  ),
                                ),
                                if (ai.draft.isNotEmpty)
                                  TweenAnimationBuilder<double>(
                                    tween: Tween(begin: 0, end: 1),
                                    duration: const Duration(milliseconds: 320),
                                    curve: Curves.easeOutCubic,
                                    builder: (context, v, child) => Opacity(
                                      opacity: v,
                                      child: Transform.translate(
                                        offset: Offset(0, 6 * (1 - v)),
                                        child: child,
                                      ),
                                    ),
                                    child: AnimatedSize(
                                      // Growing draft must not slice the
                                      // newest line at a hard bottom edge.
                                      clipBehavior: Clip.none,
                                      duration: const Duration(
                                        milliseconds: 180,
                                      ),
                                      curve: Curves.easeOutCubic,
                                      alignment: Alignment.topCenter,
                                      child: _message(
                                        context,
                                        AiMessage(
                                          'assistant',
                                          ai.draft,
                                          effort: ai.effort.name,
                                        ),
                                        streaming: true,
                                      ),
                                    ),
                                  ),
                              ],
                              if (ai.error != null)
                                Container(
                                  margin: const EdgeInsets.only(top: 16),
                                  padding: const EdgeInsets.all(16),
                                  decoration: BoxDecoration(
                                    color: palette.surface,
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Text(
                                    ai.retryExhausted
                                        ? '模型繁忙或暂时无响应\n${ai.error!}'
                                        : ai.error!,
                                    style: TextStyle(
                                      color: palette.muted,
                                      height: 1.6,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ),
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: SizedBox(
                    height: top + 90,
                    child: Stack(
                      children: [
                        const Positioned.fill(
                          child: IgnorePointer(
                            child: P2ProgressiveTopBackdrop(fullBlurEnd: 48),
                          ),
                        ),
                        Positioned(
                          top: top + 3,
                          left: 12,
                          right: 12,
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  IconButton(
                                    tooltip: '关闭助手',
                                    onPressed: () =>
                                        Navigator.maybePop(context),
                                    icon: const Icon(
                                      Icons.keyboard_arrow_down_rounded,
                                    ),
                                  ),
                                  const Expanded(
                                    child: Text(
                                      '课汐助手',
                                      style: TextStyle(
                                        fontSize: 20,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: '新对话',
                                    onPressed: ai.busy ? null : _newChat,
                                    icon: const Icon(
                                      Icons.add_comment_outlined,
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: '聊天记录',
                                    onPressed: ai.busy ? null : _history,
                                    icon: const Icon(Icons.history_rounded),
                                  ),
                                ],
                              ),
                              Padding(
                                padding: const EdgeInsets.only(left: 48),
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    ai.timetableName,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: palette.muted,
                                      fontSize: 11,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: NotificationListener<SizeChangedLayoutNotification>(
                    onNotification: (_) {
                      _measureComposer();
                      return false;
                    },
                    child: SizeChangedLayoutNotifier(
                      child: ConstrainedBox(
                        key: _composerKey,
                        constraints: BoxConstraints(
                          maxHeight: math.max(
                            96.0,
                            math.min(
                              constraints.maxHeight / 3,
                              constraints.maxHeight - top - 112,
                            ),
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                          child: _composer(context),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
  Widget _consent(BuildContext context) => Container(
    padding: const EdgeInsets.all(22),
    decoration: BoxDecoration(
      color: P2Palette.of(context).surface,
      borderRadius: BorderRadius.circular(26),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          Icons.auto_awesome_outlined,
          size: 28,
          color: P2Palette.of(context).primary,
        ),
        const SizedBox(height: 18),
        const Text(
          '让安排，更有条理',
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 14),
        Text.rich(
          TextSpan(
            children: [
              const TextSpan(
                text: '发送给模型  ',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              TextSpan(
                text:
                    '你发送的问题、必要的聊天上下文，以及你授权查询的课程信息，会发送至${ai.usePersonal ? '你配置的个人 API' : '模型服务'}。使用语音快捷输入时，录音会发送至语音识别服务，转成文字后交给当前模型；单次最多30秒。',
              ),
            ],
          ),
          style: const TextStyle(height: 1.6, fontSize: 14),
        ),
        const SizedBox(height: 10),
        const Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: '保存在本机  ',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              TextSpan(text: '聊天与修改记录保存在本机。'),
            ],
          ),
          style: TextStyle(height: 1.6, fontSize: 14),
        ),
        const SizedBox(height: 18),
        if (ai.credentialError) ...[
          const Text('个人连接暂时无法读取。请先重试或恢复连接，再确认使用。'),
          TextButton.icon(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => AiSettingsPage(ai: ai)),
            ),
            icon: const Icon(Icons.settings_backup_restore_rounded),
            label: const Text('恢复连接设置'),
          ),
        ],
        FilledButton(
          onPressed: ai.credentialError
              ? null
              : () => _configure(consent: true),
          child: const Text('同意并开始使用'),
        ),
        TextButton(
          onPressed: () => Navigator.maybePop(context),
          child: const Text('暂时不用'),
        ),
      ],
    ),
  );
  Widget _welcome(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const SizedBox(height: 22),
      _identity(context),
      const SizedBox(height: 18),
      const Text(
        '今天，想了解什么？',
        style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 24),
      if (ai.needsProvider) ...[
        _connectCard(context),
        const SizedBox(height: 14),
      ],
      for (final (icon, q) in _suggestions)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: OutlinedButton(
            key: ValueKey('ai-suggestion-$q'),
            onPressed: () => _send(q),
            style: OutlinedButton.styleFrom(
              alignment: Alignment.centerLeft,
              backgroundColor: P2Palette.of(context).surface
                  .withValues(alpha: .55),
              side: BorderSide(
                color: P2Palette.of(context).primary.withValues(alpha: .12),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
            ),
            child: Row(
              children: [
                Icon(icon, size: 19),
                const SizedBox(width: 12),
                Expanded(child: Text(q)),
                const Icon(Icons.north_east_rounded, size: 16),
              ],
            ),
          ),
        ),
    ],
  );
  void _openProvider() => Navigator.push(
    context,
    MaterialPageRoute<void>(builder: (_) => AiAdvancedSettingsPage(ai: ai)),
  );

  Widget _connectCard(BuildContext context) {
    final p = P2Palette.of(context);
    return Container(
      key: const Key('ai-connect-card'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: p.surface.withValues(alpha: .7),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: p.primary.withValues(alpha: .12)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.key_rounded, size: 18, color: p.primary),
              const SizedBox(width: 8),
              const Text(
                '先连接你的模型服务',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '课汐不内置模型。填入 DeepSeek、百炼、Kimi 等任一家的密钥，就能问课表、排课。',
            style: TextStyle(color: p.muted, fontSize: 13, height: 1.5),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const Key('ai-connect-provider'),
            onPressed: _openProvider,
            icon: const Icon(Icons.add_link_rounded, size: 18),
            label: const Text('连接我的模型服务'),
          ),
        ],
      ),
    );
  }

  Widget _identity(BuildContext context) {
    final p = P2Palette.of(context);
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [p.selected, p.surface],
        ),
        border: Border.all(color: p.primary.withValues(alpha: .14)),
      ),
      child: Center(
        child: Icon(Icons.auto_awesome_rounded, size: 30, color: p.primary),
      ),
    );
  }

  Widget _message(
    BuildContext context,
    AiMessage message, {
    bool streaming = false,
  }) {
    final user = message.role == 'user';
    final p = P2Palette.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Align(
        alignment: user ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          padding: user
              ? const EdgeInsets.symmetric(horizontal: 18, vertical: 14)
              : const EdgeInsets.symmetric(vertical: 8),
          decoration: user
              ? BoxDecoration(
                  color: p.selected,
                  borderRadius: BorderRadius.circular(22),
                )
              : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!user)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    children: [
                      Icon(
                        Icons.auto_awesome_rounded,
                        size: 14,
                        color: p.primary,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          '课汐助手 · ${AiEffort.values.where((e) => e.name == message.effort).firstOrNull?.label ?? '思考'}',
                          style: TextStyle(color: p.muted, fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),
              if (message.sentAt != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    aiDateTime(message.sentAt!),
                    key: const Key('ai-message-sent-time'),
                    style: TextStyle(fontSize: 11, color: p.muted),
                  ),
                ),
              if (!user && message.waitTime != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Tooltip(
                    message: '从请求发起到开始输出，包含网络等待和多轮模型响应；不是服务端内部计算时长。',
                    child: Text(
                      '${message.thinkingObserved || message.effort == 'medium' || message.effort == 'high' ? '思考与响应耗时' : '响应等待耗时'} · ${(message.waitTime!.inMilliseconds / 1000).toStringAsFixed(1)} 秒',
                      key: const Key('ai-reply-time'),
                      style: TextStyle(fontSize: 11, color: p.muted),
                    ),
                  ),
                ),
              GestureDetector(
                onLongPressStart: (d) => showAiControlPanel<void>(
                  context: context,
                  anchor: Rect.fromLTWH(
                    d.globalPosition.dx - 12,
                    d.globalPosition.dy,
                    24,
                    24,
                  ),
                  title: '消息操作',
                  builder: (c) => ListTile(
                    leading: const Icon(Icons.copy_outlined),
                    title: const Text('复制全文'),
                    onTap: () async {
                      Navigator.pop(c);
                      await Clipboard.setData(
                        ClipboardData(text: aiUiPlainText(message.text)),
                      );
                      if (context.mounted) {
                        ScaffoldMessenger.of(context)
                            .showSnackBar(const SnackBar(content: Text('已复制')));
                      }
                    },
                  ),
                ),
                child: AiChatText(
                  key: streaming
                      ? const Key('ai-stream-text')
                      : ObjectKey(message),
                  text: message.text,
                  user: user,
                  streaming: streaming,
                  animateArrival: identical(message, _arrivingReply),
                  onFollowUp: ai.busy ? null : (prompt) => _send(prompt),
                  style: TextStyle(fontSize: 15, height: 1.75, color: p.ink),
                ),
              ),
              if (!user && message.text.endsWith('〔回答达到单次长度上限，可继续回答〕'))
                TextButton(
                  onPressed: ai.busy
                      ? null
                      : () => _send('请继续上一条回答，不重复已经回答的内容。'),
                  child: const Text('继续回答'),
                ),
              if (message.proposal != null)
                AiActionCard(ai: ai, proposal: message.proposal!),
              if (message.refs.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text('查询到的课程', style: TextStyle(color: p.muted, fontSize: 11)),
                for (final ref in message.refs.take(6))
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Material(
                      color: p.surface,
                      borderRadius: BorderRadius.circular(18),
                      child: ListTile(
                        dense: true,
                        title: Text(ref['name'] as String),
                        subtitle: Text(
                          '${ref['date']} · ${ref['room'] ?? '地点未填写'}',
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: widget.onCourse == null
                            ? null
                            : () => widget.onCourse!(ref),
                      ),
                    ),
                  ),
                if (message.refs.length > 6)
                  TextButton(
                    onPressed: () => showP2Dialog<void>(
                      context: context,
                      builder: (c) => AlertDialog(
                        title: const Text('查询到的课程'),
                        content: SizedBox(
                          width: double.maxFinite,
                          child: ListView(
                            shrinkWrap: true,
                            children: [
                              for (final ref in message.refs)
                                ListTile(
                                  title: Text(ref['name'] as String),
                                  subtitle: Text(ref['date'] as String),
                                  onTap: () {
                                    Navigator.pop(c);
                                    widget.onCourse?.call(ref);
                                  },
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    child: Text('查看 ${message.refs.length} 个课程结果'),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _composer(BuildContext context) {
    final p = P2Palette.of(context);
    return P2LiquidGlass(
      key: const Key('ai-composer-glass'),
      radius: 28,
      sigma: 16,
      liquidBlurSigma: 12,
      interactive: false,
      refractionScale: 1.15,
      child: SingleChildScrollView(
        primary: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                key: const Key('ai-input'),
                controller: _input,
                autofocus: widget.focusInput,
                enabled: ai.consent,
                minLines: 1,
                maxLines: 4,
                maxLength: 4000,
                textInputAction: TextInputAction.newline,
                decoration: const InputDecoration(
                  hintText: '问问课表，或聊聊你的问题…',
                  counterText: '',
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 12,
                  ),
                ),
              ),
              Row(
                children: [
                  IconButton(
                    key: _effortKey,
                    tooltip: '模型选择器：${ai.selectionLabel}',
                    onPressed: ai.busy ? null : _chooseEffort,
                    icon: AiEffortGlyph(
                      effort: ai.effort,
                      preset: ai.usePersonal ? null : ai.preset,
                    ),
                    style: IconButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                  ),
                  Expanded(
                    child: Tooltip(
                      message: ai.readSchedule
                          ? '允许只读查询当前课表'
                          : '仅停止新的查询，历史仍会发送；可新建独立聊天',
                      child: InkWell(
                        borderRadius: BorderRadius.circular(18),
                        onTap: ai.busy
                            ? null
                            : () => _configure(readSchedule: !ai.readSchedule),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 48),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: Row(
                              children: [
                                Icon(
                                  ai.readSchedule
                                      ? Icons.calendar_month_outlined
                                      : Icons.chat_bubble_outline,
                                  size: 16,
                                  color: p.primary,
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    ai.readSchedule ? '当前课表' : '不查询课表',
                                    style: TextStyle(
                                      color: p.muted,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (ai.byoOnly)
                    _ModelBadge(
                      label: ai.needsProvider
                          ? '未连接'
                          : ai.connection.displayName,
                      multiple: (ai.personalConnection?.models.length ?? 0) > 1,
                      onPressed: ai.busy || ai.configuring
                          ? null
                          : (rect) => ai.needsProvider
                                ? _openProvider()
                                : showAiModelSwitcher(
                                    context: context,
                                    anchor: rect,
                                    ai: ai,
                                    onOpenService: _openProvider,
                                  ),
                    )
                  else
                    AiQuotaButton(
                      key: _quotaKey,
                      remaining: ai.remaining,
                      personal: ai.usePersonal,
                      onPressed: _quota,
                    ),
                  const SizedBox(width: 4),
                  IconButton.filled(
                    tooltip: ai.busy ? '停止生成' : '发送',
                    onPressed: ai.busy
                        ? ai.stop
                        : ai.needsProvider
                        ? _openProvider
                        : ai.consent
                        ? () => _send()
                        : null,
                    style: IconButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    icon: Icon(
                      ai.busy ? Icons.stop_rounded : Icons.arrow_upward_rounded,
                    ),
                  ),
                ],
              ),
              if (!ai.readSchedule)
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 4, 8, 2),
                  child: Text(
                    '已有聊天历史仍会发送，可新建独立对话。',
                    style: TextStyle(color: p.muted, fontSize: 11, height: 1.4),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Current model, in place of the hosted quota button (R12 BYO).
class _ModelBadge extends StatelessWidget {
  const _ModelBadge({
    required this.label,
    required this.onPressed,
    this.multiple = false,
  });
  final String label;
  final bool multiple;

  /// Receives the chip's global rect to anchor the switcher.
  final ValueChanged<Rect>? onPressed;
  @override
  Widget build(BuildContext context) {
    final p = P2Palette.of(context);
    return Tooltip(
      message: '切换模型',
      child: InkWell(
        key: const Key('ai-model-badge'),
        borderRadius: BorderRadius.circular(14),
        onTap: onPressed == null
            ? null
            : () {
                final box = context.findRenderObject()! as RenderBox;
                onPressed!(box.localToGlobal(Offset.zero) & box.size);
              },
        child: Container(
          constraints: const BoxConstraints(minHeight: 36, maxWidth: 132),
          padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
          decoration: BoxDecoration(
            color: p.inset,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.memory_rounded, size: 14, color: p.muted),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, color: p.ink),
                ),
              ),
              Icon(
                multiple
                    ? Icons.unfold_more_rounded
                    : Icons.expand_more_rounded,
                size: 15,
                color: p.muted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
