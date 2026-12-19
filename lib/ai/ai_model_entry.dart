import 'ai_reasoning.dart';

/// Where a "我的模型" entry came from.
enum AiModelSource { remote, preset, manual }

/// One model in the user's list on a provider: alias, depth and JSON are
/// per model. [stored] is null for entries migrated from the R12 single-model
/// config until the controller fills in the old per-model effort.
class AiModelEntry {
  const AiModelEntry(
    this.id, {
    this.alias = '',
    this.source = AiModelSource.manual,
    this.stored,
  });
  final String id, alias;
  final AiModelSource source;
  final AiReasoningSetting? stored;
  AiReasoningSetting get reasoning => stored ?? const AiReasoningSetting();
  String get label => alias.trim().isEmpty ? id : alias.trim();

  AiModelEntry copyWith({
    String? alias,
    AiReasoningSetting? reasoning,
    AiModelSource? source,
  }) => AiModelEntry(
    id,
    alias: alias ?? this.alias,
    source: source ?? this.source,
    stored: reasoning ?? stored,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    if (alias.trim().isNotEmpty) 'alias': alias.trim(),
    'source': source.name,
    'reasoning': reasoning.toJson(),
  };

  static AiModelEntry? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    if (id is! String || id.trim().isEmpty || id.length > 160) return null;
    final alias = raw['alias'];
    return AiModelEntry(
      id.trim(),
      alias: alias is String && alias.length <= 40 ? alias : '',
      source:
          AiModelSource.values
              .where((s) => s.name == raw['source'])
              .firstOrNull ??
          AiModelSource.manual,
      stored: raw.containsKey('reasoning')
          ? AiReasoningSetting.fromJson(raw['reasoning'])
          : null,
    );
  }
}

/// Upper bound on the list; keeps the secret-store payload small.
const aiMaxModelEntries = 24;

/// De-duplicates, caps the list and guarantees [active] is in it.
List<AiModelEntry> aiNormalizeModels(List<AiModelEntry>? list, String active) {
  final seen = <String>{};
  final out = <AiModelEntry>[
    for (final e in list ?? const <AiModelEntry>[])
      if (e.id.isNotEmpty && seen.add(e.id)) e,
  ];
  if (active.isNotEmpty && !seen.contains(active)) {
    out.insert(0, AiModelEntry(active));
  }
  return List.unmodifiable(out.take(aiMaxModelEntries));
}
