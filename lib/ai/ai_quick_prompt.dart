import 'package:flutter/material.dart';

import '../p2_popup.dart';
import '../p2_palette.dart';
import 'ai_controller.dart';
import 'ai_controls.dart';
import 'ai_quota_panel.dart';

class AiQuickRequest {
  const AiQuickRequest(this.text, {required this.send});
  final String text;
  final bool send;
}

Future<AiQuickRequest?> showAiQuickPrompt({
  required BuildContext context,
  required AiController ai,
  required String timetable,
}) {
  final view = MediaQuery.of(context);
  return showP2AnchoredPopup<AiQuickRequest>(
    context: context,
    anchor: Rect.fromLTWH(
      view.size.width / 2,
      view.size.height - view.padding.bottom - 8,
      0,
      0,
    ),
    label: '快速提问',
    width: 520,
    maxHeight: 510,
    preferAbove: true,
    surfaceKey: const Key('ai-quick-surface'),
    builder: (_) => AiQuickPrompt(ai: ai, timetable: timetable),
  );
}

/// It collects input only. The normal assistant owns consent, requests and data.
class AiQuickPrompt extends StatefulWidget {
  const AiQuickPrompt({super.key, required this.ai, required this.timetable});
  final AiController ai;
  final String timetable;
  @override
  State<AiQuickPrompt> createState() => _QuickPromptState();
}

class _QuickPromptState extends State<AiQuickPrompt> {
  final _input = TextEditingController();
  final _focus = FocusNode();
  final _effortKey = GlobalKey(), _quotaKey = GlobalKey();
  bool _finishing = false;
  @override
  void dispose() {
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _finish(bool send) {
    if (_finishing || send && _input.text.trim().isEmpty) return;
    _finishing = true;
    _focus.unfocus();
    Navigator.pop(context, AiQuickRequest(_input.text, send: send));
  }

  Rect _anchor(GlobalKey key) {
    final box = key.currentContext!.findRenderObject()! as RenderBox;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  Future<void> _effort() async {
    _focus.unfocus();
    await showAiEffortPicker(
      context: context,
      anchor: _anchor(_effortKey),
      selected: widget.ai.effort,
      connection: widget.ai.connection,
      onPresetChanged: widget.ai.selectPreset,
      onEffortChanged: (v) => widget.ai.configure(effort: v),
      onReasoningChanged: widget.ai.setReasoning,
    );
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.ai,
    builder: (context, _) {
      final ai = widget.ai, p = P2Palette.of(context);
      return SingleChildScrollView(
        primary: false,
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.auto_awesome_rounded, size: 23, color: p.primary),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    '问问课汐',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                  ),
                ),
                IconButton(
                  key: const Key('ai-quick-expand'),
                  tooltip: '展开完整助手',
                  onPressed: () => _finish(false),
                  icon: const Icon(Icons.open_in_full_rounded),
                ),
                IconButton(
                  tooltip: '关闭快速提问',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            Text(
              widget.timetable,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: p.muted),
            ),
            const SizedBox(height: 14),
            if (ai.readSchedule)
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final prompt in ['下一节在哪里上课？', '今天还有哪些安排？'])
                    ActionChip(
                      label: Text(prompt),
                      onPressed: () {
                        _input.text = prompt;
                        _input.selection = TextSelection.collapsed(
                          offset: prompt.length,
                        );
                        _focus.requestFocus();
                      },
                    ),
                ],
              ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('ai-quick-input'),
              controller: _input,
              focusNode: _focus,
              autofocus: true,
              minLines: 1,
              maxLines: 3,
              maxLength: 4000,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => _finish(true),
              decoration: InputDecoration(
                hintText: '问问课表，或聊聊你的问题…',
                counterText: '',
                filled: true,
                fillColor: p.inset.withValues(alpha: .6),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(18),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                IconButton(
                  key: _effortKey,
                  tooltip: '模型选择器：${ai.selectionLabel}',
                  onPressed: ai.busy || ai.configuring ? null : _effort,
                  icon: AiEffortGlyph(
                    effort: ai.effort,
                    preset: ai.usePersonal ? null : ai.preset,
                  ),
                ),
                Expanded(
                  child: Text(
                    ai.selectionLabel,
                    style: TextStyle(fontSize: 13, color: p.primary),
                  ),
                ),
                SizedBox(
                  key: _quotaKey,
                  child: AiQuotaButton(
                    remaining: ai.remaining,
                    personal: ai.usePersonal,
                    onPressed: () {
                      _focus.unfocus();
                      showAiControlPanel<void>(
                        context: context,
                        anchor: _anchor(_quotaKey),
                        title: ai.usePersonal ? '个人 API 用量' : '今日额度',
                        builder: (_) => AiQuotaPanel(ai: ai),
                      );
                    },
                  ),
                ),
                const SizedBox(width: 8),
                ListenableBuilder(
                  listenable: _input,
                  builder: (context, _) => IconButton.filled(
                    key: const Key('ai-quick-send'),
                    tooltip: '发送',
                    onPressed: _input.text.trim().isEmpty || ai.busy
                        ? null
                        : () => _finish(true),
                    icon: const Icon(Icons.arrow_upward_rounded),
                    style: IconButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    },
  );
}
