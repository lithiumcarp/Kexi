import 'package:flutter/material.dart';

import 'p2_store.dart';
import 'p2_motion.dart';
import 'p2_setup.dart' show showP2Error;
import 'p2_effects.dart';
import 'p2_quote_history.dart';

class P2QuoteHeader extends StatelessWidget {
  const P2QuoteHeader({super.key, required this.store, this.onOpen});
  final P2Store store;
  final VoidCallback? onOpen;
  Future<void> _next(BuildContext context) async {
    try {
      await store.refreshQuote(manual: true);
      if (context.mounted) {
        store.haptics.selection(enabled: store.preferences.hapticFeedback);
      }
    } catch (error) {
      if (context.mounted) showP2Error(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final quote = store.currentQuote!;
    final theme = Theme.of(context);
    final reduced = MediaQuery.disableAnimationsOf(context);
    final scale = MediaQuery.textScalerOf(context);
    final unlimited = store.preferences.quoteLimitDisabled;
    final content = ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: scale.scale(22) * 2.9 + scale.scale(12) * 1.5 + 8,
      ),
      child: P2ContentTransition(
        identity: quote.id,
        axis: Axis.vertical,
        distance: 6,
        blurSigma: P2EffectsScope.enabledOf(context)
            ? P2EffectsScope.sigmaOf(context, 3)
            : 0,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              button: true,
              label: '查看完整一语',
              child: InkWell(
                key: const Key('quote-full-open'),
                borderRadius: BorderRadius.circular(6),
                onTap: onOpen ?? () => openP2QuoteDetails(context, store),
                child: SizedBox(
                  width: double.infinity,
                  child: Text(
                    quote.text,
                    key: const Key('quote-body'),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontFamily: 'ShiguangSerif',
                      fontSize: 22,
                      height: 1.45,
                      fontWeight: FontWeight.w500,
                      color: theme.colorScheme.onSurface.withValues(alpha: .86),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: Text(
                '—— ${quote.attribution}',
                key: const Key('quote-source'),
                style: TextStyle(
                  fontSize: 12,
                  height: 1.5,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    key: const Key('quote-title-open'),
                    onTap: onOpen ?? () => openP2QuoteDetails(context, store),
                    borderRadius: BorderRadius.circular(6),
                    child: SizedBox(
                      height: 44,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '拾光一语',
                          style: TextStyle(
                            fontSize: 10,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                TextButton.icon(
                  key: const Key('quote-next'),
                  onPressed:
                      !store.savingPreferences &&
                          store.preferencesError == null &&
                          (unlimited || store.quoteManualRemaining > 0)
                      ? () => _next(context)
                      : null,
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: Wrap(
                    spacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        !unlimited && store.quoteManualRemaining == 0
                            ? '明日再换'
                            : '换一句',
                        style: const TextStyle(fontSize: 12),
                      ),
                      if (unlimited || store.quoteManualRemaining > 0)
                        Text(
                          unlimited ? '∞' : '${store.quoteManualRemaining}',
                          style: const TextStyle(fontSize: 10),
                        ),
                    ],
                  ),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 44),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    return SizedBox(
      key: const Key('home-shiguang'),
      width: double.infinity,
      child: reduced
          ? content
          : AnimatedSize(
              duration: P2Motion.panel,
              curve: P2Motion.arrival,
              alignment: Alignment.topLeft,
              child: content,
            ),
    );
  }
}
