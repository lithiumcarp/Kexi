import 'p2_palette.dart';
import 'p2_ui_tokens.dart';

import 'package:flutter/material.dart';

import 'p2_motion.dart';
import 'p2_top_blur.dart';
import 'p2_effects.dart';
import 'p2_liquid_glass.dart';
import 'p2_primary_header.dart';
import 'r12/wallpaper_layer.dart';

export 'p2_top_blur.dart' show p2ToolbarExtent, p2BackToolbarExtent;

String displayPeriodLabel(String label) {
  final generated = RegExp(r'^第\s*(\d+)\s*段$').firstMatch(label.trim());
  return generated == null ? label : '第 ${generated.group(1)} 节';
}

class P2BrandHeader extends StatelessWidget {
  const P2BrandHeader({super.key, this.onBack});

  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) => onBack == null
      ? const SizedBox.shrink()
      : Row(
          key: const Key('p2-back-control'),
          children: [
            P2GlassIconButton(
              icon: Icons.arrow_back_rounded,
              tooltip: '返回',
              onPressed: onBack,
            ),
          ],
        );
}

class P2FrostedBrandHeader extends StatelessWidget {
  const P2FrostedBrandHeader({super.key, this.onBack});
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final extent = onBack == null ? p2ToolbarExtent : p2BackToolbarExtent;
    return SizedBox(
      height: top + extent,
      child: Stack(
        children: [
          Positioned.fill(
            bottom: 0,
            child: P2EffectsScope.enabledOf(context)
                ? P2ProgressiveTopBackdrop(
                    fullBlurEnd: onBack == null
                        ? (top + extent - p2PrimaryFadeExtent).clamp(
                            0.0,
                            top + extent,
                          )
                        : top + 40,
                  )
                : IgnorePointer(
                    child: ColoredBox(
                      key: const Key('p2-top-opaque'),
                      color: P2Palette.of(context).background,
                    ),
                  ),
          ),
          if (onBack != null)
            Positioned(
              top: top,
              left: 18,
              right: 18,
              child: Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 6),
                child: P2BrandHeader(onBack: onBack),
              ),
            ),
        ],
      ),
    );
  }
}

class P2BrandedScaffold extends StatelessWidget {
  const P2BrandedScaffold({
    super.key,
    required this.body,
    this.onBack,
    this.title,
    this.titleInset,
    this.bottomBar,
    this.clearHeaderBackground = false,
    this.topBackground,
  });

  final Widget body;
  final Widget? bottomBar;
  final bool clearHeaderBackground;
  final Widget? topBackground;
  final VoidCallback? onBack;
  final String? title;
  final double? titleInset;

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    final content = SafeArea(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: reduced || !(ModalRoute.of(context)?.isFirst ?? true)
            ? Duration.zero
            : P2Motion.enter,
        curve: P2Motion.arrival,
        child: ListTileTheme(
          data: ListTileTheme.of(context).copyWith(
            minTileHeight: 56,
            minVerticalPadding: 12,
            titleTextStyle: TextStyle(
              fontSize: 15,
              height: 1.35,
              fontWeight: FontWeight.w500,
              color: P2Palette.of(context).ink,
            ),
            subtitleTextStyle: TextStyle(
              fontSize: 13,
              height: 1.5,
              color: P2Palette.of(context).muted,
            ),
          ),
          child: bottomBar == null
              ? body
              : Column(
                  children: [
                    Expanded(child: body),
                    bottomBar!,
                  ],
                ),
        ),
        builder: (context, value, child) => Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(0, (1 - value) * 12),
            child: child,
          ),
        ),
      ),
    );
    return Scaffold(
      body: Stack(
        children: [
          // R12: secondary pages show the custom wallpaper too.
          const Positioned.fill(child: P2AppBackground()),
          if (topBackground != null)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: MediaQuery.sizeOf(context).height * .28,
              child: topBackground!,
            ),
          if (title != null)
            Positioned.fill(
              child: P2SecondaryTitleRegion(
                title: title!,
                clearBackground: clearHeaderBackground,
                titleInset:
                    titleInset ??
                    (onBack == null
                        ? p2ToolbarExtent + 8
                        : p2BackToolbarExtent + 8),
                backControl: onBack == null
                    ? null
                    : P2BrandHeader(onBack: onBack),
                child: content,
              ),
            )
          else ...[
            content,
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: P2FrostedBrandHeader(onBack: onBack),
            ),
          ],
        ],
      ),
    );
  }
}

class P2PageIntro extends StatelessWidget {
  const P2PageIntro({
    super.key,
    this.eyebrow = '',
    required this.title,
    this.description = '',
    this.primary = false,
  });

  final String eyebrow;
  final String title;
  final String description;
  final bool primary;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      // Route snapshots must capture the heading at its normal contrast.
      _title(context),
      if (description.trim().isNotEmpty) ...[
        const SizedBox(height: 8),
        Text(
          description,
          style: TextStyle(
            fontSize: 13,
            height: 1.5,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    ],
  );

  Widget _title(BuildContext context) {
    final text = Text(
      title,
      style: Theme.of(context).textTheme.headlineMedium?.copyWith(
        fontSize: primary ? 32 : 28,
        height: 1.15,
        fontWeight: FontWeight.w700,
      ),
    );
    return P2PrimaryLargeTitle(child: text);
  }
}

/// Lazy page content plus enough trailing room to collapse even short pages.
class P2PageList extends StatelessWidget {
  const P2PageList({super.key, required this.children, required this.padding});
  final List<Widget> children;
  final EdgeInsetsGeometry padding;
  @override
  Widget build(BuildContext context) {
    final room = p2TitleScrollRoom(context);
    return LayoutBuilder(
      builder: (context, constraints) => CustomScrollView(
        slivers: [
          SliverPadding(
            padding: P2Layout.pagePadding(
              constraints.maxWidth,
              padding.resolve(Directionality.of(context)),
            ),
            sliver: SliverList(delegate: SliverChildListDelegate(children)),
          ),
          if (room > 0) ...[
            const SliverFillRemaining(
              hasScrollBody: false,
              child: SizedBox.shrink(),
            ),
            SliverToBoxAdapter(child: SizedBox(height: room)),
          ],
        ],
      ),
    );
  }
}

class P2FormSection extends StatelessWidget {
  const P2FormSection({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(P2Layout.cardPadding),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: P2Palette.of(context).surface,
        borderRadius: BorderRadius.circular(P2Layout.cardRadius),
      ),
      child: child,
    );
  }
}

/// Shared two-line navigation row, with natural growth for larger text.
class P2SettingsRow extends StatelessWidget {
  const P2SettingsRow({
    super.key,
    required this.title,
    this.subtitle,
    this.value,
    required this.icon,
    required this.onTap,
  });
  final String title;
  final String? subtitle, value;
  final IconData icon;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final p = P2Palette.of(context);
    return P2PressFeedback(
      child: Material(
        color: p.surface,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: LayoutBuilder(
                builder: (context, limits) {
                  final detail = subtitle?.trim();
                  final current = value?.trim();
                  final hasDetail = detail != null && detail.isNotEmpty;
                  final hasValue = current != null && current.isNotEmpty;
                  final stacked =
                      MediaQuery.textScalerOf(context).scale(15) > 20 ||
                      limits.maxWidth < 280 ||
                      title.length > 12 ||
                      (current?.length ?? 0) > 14;
                  final valueText = hasValue
                      ? Text(
                          current,
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.4,
                            color: p.muted,
                          ),
                        )
                      : null;
                  return Row(
                    children: [
                      SizedBox(
                        width: 24,
                        child: Icon(icon, size: 21, color: p.primary),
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
                                fontWeight: FontWeight.w500,
                                height: 1.35,
                                color: p.ink,
                              ),
                            ),
                            if (hasDetail) ...[
                              const SizedBox(height: 3),
                              Text(
                                detail,
                                style: TextStyle(
                                  fontSize: 13,
                                  height: 1.5,
                                  color: p.muted,
                                ),
                              ),
                            ],
                            if (stacked && valueText != null) ...[
                              const SizedBox(height: 3),
                              valueText,
                            ],
                          ],
                        ),
                      ),
                      if (!stacked && valueText != null) ...[
                        const SizedBox(width: 12),
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: limits.maxWidth * .38,
                          ),
                          child: valueText,
                        ),
                      ],
                      const SizedBox(width: 8),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 22,
                        color: p.muted,
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// An opaque action region inside the resized body; excluded from glass.
class P2ActionBar extends StatelessWidget {
  const P2ActionBar({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => ColoredBox(
    color: P2Palette.of(context).surface,
    child: LayoutBuilder(
      builder: (context, constraints) => Padding(
        padding: P2Layout.pagePadding(
          constraints.maxWidth,
          const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: SizedBox(width: double.infinity, child: child),
        ),
      ),
    ),
  );
}
