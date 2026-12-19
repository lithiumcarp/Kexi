import 'package:flutter/material.dart';

import '../p2_motion.dart';
import 'ai_controller.dart';

Future<bool> requestAiVoiceConsent(
  BuildContext context,
  AiController ai,
) async {
  if (ai.voiceConsent) return true;
  final accepted = await showP2Dialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: const Text('开启语音快捷输入'),
      content: const Text(
        '按住期间的录音会发送至阿里云语音识别服务，转成文字后交给你选择的助手模型。\n\n单次最长30秒，录音不在本机保存。使用个人 API 时，也会通过此语音识别服务转写。',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog, false),
          child: const Text('暂不开启'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialog, true),
          child: const Text('同意并开启'),
        ),
      ],
    ),
  );
  if (accepted != true) return false;
  await ai.setVoiceConsent(true);
  return true;
}
