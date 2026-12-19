import 'package:flutter/material.dart';

import 'ai/ai_quote_explanation.dart';
import 'domain/shiguang_quote.dart';
import 'p2_store.dart';
import 'p2_visual.dart';

Future<void> openP2QuoteDetails(
  BuildContext context,
  P2Store store, {
  ValueChanged<ShiguangQuote>? onExplain,
}) => Navigator.of(context).push<void>(
  MaterialPageRoute(
    builder: (_) => P2QuoteDetailPage(store: store, onExplain: onExplain),
  ),
);

Future<void> openP2QuoteHistory(
  BuildContext context,
  P2Store store, {
  ValueChanged<ShiguangQuote>? onExplain,
}) => Navigator.of(context).push<void>(
  MaterialPageRoute(
    builder: (_) => P2QuoteHistoryPage(store: store, onExplain: onExplain),
  ),
);

String _countLabel(P2Store store, String id) =>
    '${store.quoteCountIsEstimated(id) ? '至少' : ''}出现 ${store.quoteAppearanceCount(id)} 次';

class P2QuoteDetailPage extends StatelessWidget {
  const P2QuoteDetailPage({
    super.key,
    required this.store,
    this.quoteId,
    this.onExplain,
  });
  final P2Store store;
  final String? quoteId;
  final ValueChanged<ShiguangQuote>? onExplain;
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: store,
    builder: (context, _) {
      final quote = quoteId == null
          ? store.currentQuote
          : store.quoteFor(quoteId);
      final theme = Theme.of(context);
      return P2BrandedScaffold(
        title: '拾光一语',
        onBack: () => Navigator.maybePop(context),
        body: P2PageList(
          padding: const EdgeInsets.fromLTRB(
            18,
            p2BackToolbarExtent + 8,
            18,
            36,
          ),
          children: [
            P2PageIntro(
              eyebrow: 'SHIGUANG',
              title: '拾光一语',
              description: quoteId == null ? '此刻的一语，值得慢慢读。' : '再读一次，也许会有新的感受。',
            ),
            const SizedBox(height: 24),
            if (quote != null)
              P2FormSection(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      quoteId == null ? '当前句子' : '一语回顾',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.primary,
                      ),
                    ),
                    const SizedBox(height: 18),
                    SelectableText(
                      quote.text,
                      key: const Key('quote-full-body'),
                      style: const TextStyle(
                        fontFamily: 'ShiguangSerif',
                        fontSize: 20,
                        height: 1.65,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 18),
                    SelectableText(
                      '—— ${quote.attribution}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        height: 1.7,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 22),
                    Text(
                      _countLabel(store, quote.id),
                      key: const Key('quote-detail-count'),
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (store.quoteCountIsEstimated(quote.id)) ...[
                      const SizedBox(height: 8),
                      Text(
                        '旧版记录不含完整次数，已保留可确认的出现记录。',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          height: 1.6,
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    OutlinedButton.icon(
                      key: const Key('quote-ai-explain'),
                      onPressed: () {
                        if (onExplain != null) {
                          onExplain!(quote);
                        } else {
                          openAiQuoteExplanation(context, store, quote);
                        }
                      },
                      icon: const Icon(Icons.auto_awesome_rounded, size: 20),
                      label: const Text('解释此句子'),
                    ),
                  ],
                ),
              )
            else
              const P2FormSection(child: Text('还没有出现过句子，开启拾光一语后会在这里留下记录。')),
            const SizedBox(height: 18),
            _UnlockProgress(store: store),
            if (quoteId == null) ...[
              const SizedBox(height: 18),
              OutlinedButton.icon(
                key: const Key('quote-history-open'),
                onPressed: () =>
                    openP2QuoteHistory(context, store, onExplain: onExplain),
                icon: const Icon(Icons.auto_stories_rounded, size: 20),
                label: const Text('查看已出现的句子'),
              ),
            ],
          ],
        ),
      );
    },
  );
}

class _UnlockProgress extends StatelessWidget {
  const _UnlockProgress({required this.store});
  final P2Store store;
  @override
  Widget build(BuildContext context) {
    final count = store.unlockedQuotes.length;
    final theme = Theme.of(context);
    return P2FormSection(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '已解锁 $count / ${store.totalQuotes} 句',
            key: const Key('quote-unlocked-progress'),
            style: theme.textTheme.titleSmall,
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: store.totalQuotes == 0 ? 0 : count / store.totalQuotes,
              minHeight: 4,
              backgroundColor: theme.colorScheme.primary.withValues(alpha: .08),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            '再次相遇会增加出现次数，已解锁的句子也有机会再出现。',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.6,
            ),
          ),
        ],
      ),
    );
  }
}

class P2QuoteHistoryPage extends StatelessWidget {
  const P2QuoteHistoryPage({super.key, required this.store, this.onExplain});
  final P2Store store;
  final ValueChanged<ShiguangQuote>? onExplain;
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: store,
    builder: (context, _) => P2BrandedScaffold(
      title: '拾光记录',
      onBack: () => Navigator.maybePop(context),
      body: P2PageList(
        padding: const EdgeInsets.fromLTRB(18, p2BackToolbarExtent + 8, 18, 36),
        children: [
          const P2PageIntro(
            eyebrow: 'SHIGUANG',
            title: '拾光记录',
            description: '留住已经遇见的句子，按最近出现的顺序排列。',
          ),
          const SizedBox(height: 20),
          _UnlockProgress(store: store),
          const SizedBox(height: 24),
          if (store.unlockedQuotes.isEmpty)
            const P2FormSection(child: Text('这里还没有记录。开启拾光一语，等待下一次相遇。')),
          for (final quote in store.unlockedQuotes) ...[
            _HistoryRow(store: store, quote: quote, onExplain: onExplain),
            const SizedBox(height: 12),
          ],
        ],
      ),
    ),
  );
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({required this.store, required this.quote, this.onExplain});
  final P2Store store;
  final ShiguangQuote quote;
  final ValueChanged<ShiguangQuote>? onExplain;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      label: '查看一语，${quote.text}，${_countLabel(store, quote.id)}',
      excludeSemantics: true,
      onTap: () => _open(context),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: Key('quote-history-${quote.id}'),
          borderRadius: BorderRadius.circular(19),
          onTap: () => _open(context),
          child: P2FormSection(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 14,
                  runSpacing: 6,
                  children: [
                    if (store.currentQuote?.id == quote.id)
                      Text(
                        '当前句子',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    Text(
                      _countLabel(store, quote.id),
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  quote.text,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'ShiguangSerif',
                    fontSize: 18,
                    height: 1.55,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  '—— ${quote.attribution}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    height: 1.6,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _open(BuildContext context) => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => P2QuoteDetailPage(
        store: store,
        quoteId: quote.id,
        onExplain: onExplain,
      ),
    ),
  );
}
