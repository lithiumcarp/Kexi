import 'package:flutter/material.dart';

import 'p2_visual.dart';
import 'p2_palette.dart';

class P2ImportSectionTitle extends StatelessWidget {
  const P2ImportSectionTitle({
    super.key,
    required this.number,
    required this.title,
    this.status,
    this.warning = false,
  });
  final String number, title;
  final String? status;
  final bool warning;
  @override
  Widget build(BuildContext context) {
    final p = P2Palette.of(context);
    final color = warning ? Theme.of(context).colorScheme.error : p.primary;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          margin: const EdgeInsets.only(right: 10, top: 2),
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
          decoration: BoxDecoration(
            color: p.selected,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            number,
            textScaler: TextScaler.noScaling,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: p.primary,
            ),
          ),
        ),
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              height: 1.4,
            ),
          ),
        ),
        if (status != null)
          Flexible(
            child: Padding(
              padding: const EdgeInsets.only(left: 8, top: 5),
              child: Text(
                status!,
                textAlign: TextAlign.end,
                style: TextStyle(
                  fontSize: 12,
                  color: color,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Keep ink above the section background for interactive list controls.
class P2ImportSection extends StatelessWidget {
  const P2ImportSection({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => P2FormSection(
    child: Material(type: MaterialType.transparency, child: child),
  );
}
