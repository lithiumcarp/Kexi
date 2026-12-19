import '../r12/ink.dart';

import 'package:flutter/material.dart';

import '../p2_palette.dart';
import 'r11_tokens.dart';

/// Eyebrow + large title used by R10 primary pages (title itself is drawn by
/// P2PrimaryPage's floating header when scrolled).
class R11Eyebrow extends StatelessWidget {
  const R11Eyebrow(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Text(
    text,
    style: TextStyle(
      fontSize: 11.5,
      letterSpacing: .4,
      fontWeight: FontWeight.w600,
      color: P2Palette.of(context).muted,
    ),
  );
}

class R11SectionTitle extends StatelessWidget {
  const R11SectionTitle(this.title, {super.key, this.action, this.onAction});
  final String title;
  final String? action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) {
    final palette = P2Palette.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: R11Tokens.sectionGap, bottom: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: palette.ink,
              ),
            ),
          ),
          if (action != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                foregroundColor: palette.muted,
                minimumSize: const Size(48, 40),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(action!, style: const TextStyle(fontSize: 13)),
                  const Icon(Icons.chevron_right_rounded, size: 18),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// A2 content group: white surface, hairline, 22dp radius (no glass).
class R11Group extends StatelessWidget {
  const R11Group({super.key, required this.children, this.padding});
  final List<Widget> children;
  final EdgeInsetsGeometry? padding;
  @override
  Widget build(BuildContext context) {
    final palette = P2Palette.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(R11Tokens.radiusGroup),
        border: Border.all(color: palette.line, width: .8),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(R11Tokens.radiusGroup),
        child: Material(
          type: MaterialType.transparency,
          child: Padding(
            padding: padding ?? EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < children.length; i++) ...[
                  if (i > 0)
                    Divider(
                      height: 1,
                      thickness: .8,
                      indent: 64,
                      color: palette.line,
                    ),
                  children[i],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Row with a 12dp-radius icon well, title, subtitle and chevron. A null
/// [onTap] renders a disabled row (never a fake "works" control).
class R11Row extends StatelessWidget {
  const R11Row({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
    this.trailing,
    this.iconColor,
  });
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;
  final Color? iconColor;
  @override
  Widget build(BuildContext context) {
    final palette = P2Palette.of(context);
    final enabled = onTap != null;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 64),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Opacity(
            opacity: enabled ? 1 : .5,
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: palette.inset,
                    borderRadius: BorderRadius.circular(
                      R11Tokens.radiusRowIcon,
                    ),
                  ),
                  child: Icon(
                    icon,
                    size: 21,
                    color: iconColor == null
                        ? palette.ink
                        : r12Ink(iconColor!, palette.surface),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: palette.ink,
                        ),
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: palette.muted,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                trailing ??
                    Icon(
                      Icons.chevron_right_rounded,
                      color: palette.muted,
                      size: 22,
                    ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Neutral pill button (primaryAction graphite or soft).
class R11Pill extends StatelessWidget {
  const R11Pill({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.primary = false,
  });
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool primary;
  @override
  Widget build(BuildContext context) {
    final palette = P2Palette.of(context);
    final bg = primary ? palette.primary : palette.inset;
    final fg = primary ? palette.surface : palette.ink;
    return Material(
      color: onPressed == null ? bg.withValues(alpha: .5) : bg,
      borderRadius: BorderRadius.circular(R11Tokens.radiusButton),
      child: InkWell(
        borderRadius: BorderRadius.circular(R11Tokens.radiusButton),
        onTap: onPressed,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44, minWidth: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 18, color: fg),
                  const SizedBox(width: 6),
                ],
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: fg,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
