import 'package:flutter/material.dart';

/// A compact orientation cue; it never owns or changes onboarding state.
class P2SetupProgress extends StatelessWidget {
  const P2SetupProgress({super.key, required this.step});

  final int step;

  @override
  Widget build(BuildContext context) {
    const names = ['校历', '作息', '外观', '资料'];
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Semantics(
        label:
            '开始使用，第 $step 步，共 4 步：${names[step - 1]}${step > 2 ? '，可选' : ''}',
        child: LayoutBuilder(
          builder: (context, constraints) {
            final columns = MediaQuery.textScalerOf(context).scale(12) > 17
                ? 2
                : 4;
            final width = (constraints.maxWidth - (columns - 1) * 8) / columns;
            return Wrap(
              spacing: 8,
              runSpacing: 12,
              children: [
                for (var i = 0; i < names.length; i++)
                  SizedBox(
                    width: width,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          height: 3,
                          decoration: BoxDecoration(
                            color: i < step
                                ? theme.colorScheme.primary
                                : theme.colorScheme.onSurface.withValues(
                                    alpha: .12,
                                  ),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        const SizedBox(height: 7),
                        Text(
                          '${i + 1} ${names[i]}${i > 1 ? ' · 可选' : ''}',
                          maxLines: 2,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: i == step - 1
                                ? FontWeight.w700
                                : FontWeight.w400,
                            color: i == step - 1
                                ? theme.colorScheme.primary
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
