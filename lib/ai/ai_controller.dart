import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'ai_budget.dart';
import 'ai_client.dart';
import 'ai_context.dart';
import 'ai_repository.dart';
import 'ai_secret_store.dart';
import 'ai_trusted_clock.dart';
import 'ai_schedule_actions.dart';
import 'ai_schedule_gateway.dart';
import 'ai_schedule_tools.dart';
import 'ai_background.dart';
import 'ai_orb_action.dart';
import 'ai_ui_protocol.dart';
import 'ai_ui_policy.dart';
export 'ai_orb_action.dart';
part 'ai_agent_controller.dart';

class AiMessage {
  AiMessage(
    this.role,
    this.text, {
    this.effort,
    this.refs = const [],
    this.waitTime,
    this.thinkingObserved = false,
    this.proposal,
    this.sentAt,
  });
  final Duration? waitTime;
  final DateTime? sentAt;
  final bool thinkingObserved;
  final String role;
  String text;
  final String? effort;
  final List<Map<String, dynamic>> refs;
  final AiScheduleProposal? proposal;
}

enum AiCompletionKind { answer, operation, approval, failure }

class AiCompletion {
  const AiCompletion(
    this.sequence,
    this.chat,
    this.timetable,
    this.name, {
    this.kind = AiCompletionKind.answer,
    this.preview = '',
  });
  final int sequence;
  final int? chat;
  final String timetable, name;
  final AiCompletionKind kind;
  final String preview;
  String get title => switch (kind) {
    AiCompletionKind.answer => '回答已完成',
    AiCompletionKind.operation => '操作已完成',
    AiCompletionKind.approval => '操作待确认',
    AiCompletionKind.failure => '暂未完成',
  };
  String get summary =>
      aiCompletionPreview(preview.isEmpty ? '$name · 点此查看详情' : preview);
}

/// A bounded plain-text excerpt. Never render Markdown/links in the banner.
String aiCompletionPreview(String text) {
  final plain = aiUiPlainText(text)
      .replaceAllMapped(RegExp(r'!\[([^\]]*)\]\([^)]*\)'), (m) => m[1]!)
      .replaceAllMapped(RegExp(r'\[([^\]]+)\]\([^)]*\)'), (m) => m[1]!)
      .replaceAll(RegExp(r'(^|\n)\s*(```[^\n]*|#{1,6}\s*|>\s*)'), ' ')
      .replaceAll(RegExp(r'[`*_~|]'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  final characters = plain.runes.toList();
  return characters.length <= 120
      ? plain
      : '${String.fromCharCodes(characters.take(120))}…';
}

class AiController extends ChangeNotifier {
  Future<void> setSchedulePermission(AiSchedulePermission permission) =>
      _setSchedulePermission(permission);
  bool canAutoApply(AiScheduleProposal proposal) => _canAutoApply(proposal);
  Future<void> commitProposal(
    AiScheduleProposal proposal, {
    bool confirmed = false,
    bool automatic = false,
    void Function()? guard,
  }) => _commitProposal(
    proposal,
    confirmed: confirmed,
    automatic: automatic,
    guard: guard,
  );
  Future<void> discardProposal(AiScheduleProposal proposal) =>
      _discardProposal(proposal);
  Future<AiScheduleProposal> prepareUndo([String? id]) => _prepareUndo(id);
  Future<List<Map<String, Object?>>> operationHistory() => _operationHistory();
  AiScheduleGateway? scheduleGateway;
  AiSchedulePermission schedulePermission = AiSchedulePermission.confirm;
  String? operationIssue;
  bool get canManageSchedule =>
      scheduleGateway != null &&
      schedulePermission != AiSchedulePermission.readOnly &&
      readSchedule &&
      consent &&
      enabled;
  AiController({
    Future<AiRepository> Function()? openRepository,
    AiClient? client,
    String? key,
    String? deepSeekKey,
    DateTime Function()? now,
    AiSecretStore? secretStore,
    AiTrustedClock? trustedClock,
    NativeAiBuiltInSecrets? builtInSecrets,
    this._retryDelay,
    AiBackgroundTask? backgroundTask,
  }) : _open = openRepository ?? AiRepository.open,
       _client = client ?? AiClient(),
       _key = key ?? '',
       _deepSeekKey = deepSeekKey ?? '',
       _keysInjected = key != null || deepSeekKey != null,
       _builtInSecrets = builtInSecrets ?? NativeAiBuiltInSecrets(),
       _clock =
           trustedClock ?? (now == null ? AiNetworkClock() : AiFixedClock(now)),
       _now = now ?? DateTime.now,
       _secrets = secretStore ?? NativeAiSecretStore(),
       _backgroundTask = backgroundTask ?? AiBackgroundTask();
  final AiBackgroundTask _backgroundTask;
  bool backgroundAvailable = false;
  String? backgroundIssue;
  int _completionSequence = 0;
  AiCompletion? completion;
  void _complete({
    required AiCompletionKind kind,
    required String preview,
    required int? chat,
    required String timetable,
    required String name,
  }) {
    if (_disposed) return;
    completion = AiCompletion(
      ++_completionSequence,
      chat,
      timetable,
      name,
      kind: kind,
      preview: preview,
    );
  }

  String _operationSummary(AiScheduleProposal proposal) =>
      proposal.items.map((item) => '${item.title}：${item.after}').join('；');
  int _viewers = 0;
  bool get viewing => _viewers > 0;
  void attachView() {
    _viewers++;
  }

  void detachView() {
    if (_viewers > 0) _viewers--;
  }

  String publicSummary = '';
  final Future<void> Function(Duration)? _retryDelay;
  Completer<void>? _retryAbort;
  Timer? _waitPulse;
  final Stopwatch _waitWatch = Stopwatch();
  Duration _waitAccumulated = Duration.zero;
  Duration get waitElapsed => _waitAccumulated + _waitWatch.elapsed;
  bool thinkingObserved = false, retryExhausted = false;
  int retryCount = 0;
  bool get quotaLimited => !usePersonal;
  final AiSecretStore _secrets;
  AiConnection? personalConnection;
  String _personalKey = '';
  bool usePersonal = false, configuring = false, credentialError = false;
  AiBuiltInModel builtInModel = AiBuiltInModel.deepseek;
  AiConnection get connection =>
      usePersonal ? personalConnection! : AiConnection.builtIn(builtInModel);
  int requestCount = 0, reportedTokens = 0, pendingNanos = 0;
  final Future<AiRepository> Function() _open;
  final AiClient _client;
  String _key;
  String _deepSeekKey;
  final bool _keysInjected;

  /// R12: production builds ship no built-in keys; the assistant only runs on
  /// the user's own model service. Tests that inject keys keep the old path.
  bool get byoOnly => !_keysInjected;
  final Map<String, String> _modelEfforts = {};
  // ignore: unused_field
  final NativeAiBuiltInSecrets _builtInSecrets;
  final AiTrustedClock _clock;
  String get _builtInKey =>
      builtInModel == AiBuiltInModel.deepseek ? _deepSeekKey : _key;
  final DateTime Function() _now;
  AiRepository? _repo;
  bool ready = false,
      busy = false,
      consent = false,
      enabled = true,
      readSchedule = true,
      right = true;
  bool voiceConsent = false;
  static const voiceConsentDestination = 'qwen-asr-beijing-v1';

  Future<void> setVoiceConsent(bool accepted) async {
    final repository = _repo;
    if (!ready ||
        repository == null ||
        busy ||
        configuring ||
        (accepted && !consent)) {
      throw StateError('请先完成助手授权，并等待当前操作结束。');
    }
    configuring = true;
    _notify();
    try {
      await repository.saveSettings({
        ...await repository.settings(),
        'voiceConsent': accepted,
        'voiceConsentDestination': voiceConsentDestination,
      });
      voiceConsent = accepted;
    } finally {
      configuring = false;
      _notify();
    }
  }

  bool _disposed = false, _cancelled = false;
  int _contextGeneration = 0;
  double orbFraction = 1;
  AiOrbLongPressAction orbLongPressAction = AiOrbLongPressAction.move;
  AiEffort effort = AiEffort.medium;
  AiPreset get preset => AiPreset.resolve(builtInModel, effort);
  String get selectionLabel => usePersonal ? effort.label : preset.label;
  int spent = 0, weekSpent = 0;
  String? budgetDay;
  DateTime get quotaNow => _clock.now ?? _now();
  int get weekRemaining =>
      (aiWeeklyBudgetNanos - weekSpent).clamp(0, aiWeeklyBudgetNanos);
  int get available => min(remaining, weekRemaining);
  int? chatId;
  String timetableId = '', timetableName = '';
  String? error, loadError;
  String draft = '';
  String phase = '';
  final messages = <AiMessage>[];
  Timer? _paint;
  bool get configured => usePersonal
      ? (_personalKey.isNotEmpty ||
            (personalConnection?.preset.keyOptional ?? false))
      : _builtInKey.isNotEmpty;

  /// Voice input (Qwen ASR) reuses a 阿里云百炼 key when the user connected one.
  String get dashScopeKey =>
      usePersonal && personalConnection?.provider == 'dashscope'
      ? _personalKey
      : '';

  /// True when the user still has to connect a model service.
  bool get needsProvider => byoOnly && personalConnection == null;
  int get remaining => (aiBudgetNanos - spent).clamp(0, aiBudgetNanos);
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> load() async {
    try {
      final repo = _repo ?? await _open();
      if (_disposed) {
        await repo.close();
        return;
      }
      _repo = repo;
      if (!_keysInjected) {
        // Bring-your-own only: no shared keys are read or shipped.
        _key = _deepSeekKey = '';
      }
      try {
        final secret = await _secrets.read();
        if (secret != null) {
          final data = Map<String, dynamic>.from(jsonDecode(secret) as Map);
          personalConnection = AiConnection.fromJson(data);
          _personalKey = data['key'] as String;
          if (_personalKey.isEmpty && !personalConnection!.preset.keyOptional) {
            throw const AiSecretStoreException();
          }
          usePersonal = data['enabled'] == true || byoOnly;
        }
        credentialError = false;
      } catch (_) {
        credentialError = true;
        personalConnection = null;
        _personalKey = '';
        usePersonal = false;
      }
      if (_disposed) return;
      final s = await repo.settings();
      builtInModel =
          AiBuiltInModel.values
              .where((m) => m.name == s['builtInModel'])
              .firstOrNull ??
          AiBuiltInModel.deepseek;
      consent =
          !credentialError &&
          s['consent'] == true &&
          (s['consentEndpoint'] ?? aiEndpoint) == connection.endpoint;
      enabled = s['enabled'] != false;
      voiceConsent =
          s['voiceConsent'] == true &&
          s['voiceConsentDestination'] == voiceConsentDestination;
      readSchedule = s['readSchedule'] != false;
      schedulePermission =
          AiSchedulePermission.values
              .where((p) => p.name == s['agentPermission'])
              .firstOrNull ??
          AiSchedulePermission.confirm;
      // Old scoped grants must not silently expand to the new approval policy.
      if (schedulePermission == AiSchedulePermission.readOnly ||
          (schedulePermission == AiSchedulePermission.automatic &&
              s['agentApprovalVersion'] != 2)) {
        schedulePermission = AiSchedulePermission.confirm;
      }
      right = s['right'] != false;
      orbLongPressAction = AiOrbLongPressAction.fromStored(
        s['orbLongPressAction'],
      );
      orbFraction =
          (s['orbFraction'] is num ? (s['orbFraction'] as num).toDouble() : 1.0)
              .clamp(0, 1);
      effort = connection.reasoning
          ? (AiEffort.values.where((e) => e.name == s['effort']).firstOrNull ??
                AiEffort.medium)
          : AiEffort.medium;
      if (!usePersonal) effort = preset.effort;
      _modelEfforts
        ..clear()
        ..addAll({
          for (final e in ((s['modelEfforts'] as Map?) ?? const {}).entries)
            '${e.key}': '${e.value}',
        });
      final legacyConnection = personalConnection;
      if (legacyConnection != null &&
          legacyConnection.models.any((e) => e.stored == null)) {
        // R12 kept one effort name per model in settings; carry it over into
        // the per-model reasoning setting (persisted on the next save).
        final fallback = s['effort'] is String ? s['effort'] as String : null;
        personalConnection = legacyConnection.withModels([
          for (final e in legacyConnection.models)
            e.stored != null
                ? e
                : e.copyWith(
                    reasoning: legacyConnection.reasoning
                        ? AiReasoningSetting.migrate(
                            legacyConnection.provider,
                            _modelEfforts[e.id] ?? fallback,
                          )
                        : const AiReasoningSetting(),
                  ),
        ]);
      }
      if (usePersonal) effort = aiEffortForSetting(connection);
      await refreshBudget();
      loadError = null;
      ready = true;
    } catch (_) {
      loadError = '助手本地数据读取失败，课表数据不受影响。';
    }
    _notify();
  }

  Future<void> refreshBudget() async {
    if (_repo == null) return;
    await _clock.refresh();
    final q = await _repo!.quota(quotaNow, advance: _clock.now != null);
    budgetDay = q.day;
    spent = q.daySpent;
    weekSpent = q.weekSpent;
    final stats = await _repo!.statistics(
      quotaNow,
      personal: usePersonal,
      advance: _clock.now != null,
    );
    requestCount = stats['requests'] as int;
    reportedTokens = stats['tokens'] as int;
    pendingNanos = stats['pending'] as int;
    _notify();
  }

  Set<String> _acceptedBuiltInEndpoints(Map<String, dynamic> settings) {
    final known = {
      for (final model in AiBuiltInModel.values)
        AiConnection.builtIn(model).endpoint,
    };
    final saved = settings['builtInConsentEndpoints'];
    return {
      if (saved is List) ...saved.whereType<String>().where(known.contains),
      // Migrate only the endpoint the user actually accepted. Consent to a
      // personal API must never authorize a built-in service, even at its URL.
      if (!usePersonal &&
          !credentialError &&
          settings['consent'] == true &&
          (settings['consentEndpoint'] ?? aiEndpoint) == connection.endpoint)
        connection.endpoint,
    };
  }

  Future<void> configure({
    bool? consent,
    bool? enabled,
    bool? readSchedule,
    bool? right,
    double? orbFraction,
    AiOrbLongPressAction? orbLongPressAction,
    AiEffort? effort,
  }) async {
    final r = _repo;
    if (r == null) return;
    if (consent == true && credentialError) {
      throw StateError('请先重试个人配置，或选择恢复为内置连接。');
    }
    if (busy || configuring) throw StateError('请等待回答或设置保存完成。');
    if (effort != null && effort != AiEffort.medium && !connection.reasoning) {
      throw StateError('此连接未启用思考强度参数。');
    }
    configuring = true;
    _notify();
    try {
      final accepted = _acceptedBuiltInEndpoints(await r.settings());
      if (consent == false) {
        // The settings action withdraws AI service consent for every model.
        accepted.clear();
      } else if (consent == true && !usePersonal) {
        accepted.add(connection.endpoint);
      }
      final next = {
        'builtInModel': builtInModel.name,
        'consent': consent ?? this.consent,
        'consentEndpoint': connection.endpoint,
        'voiceConsent': consent == false ? false : voiceConsent,
        'voiceConsentDestination': voiceConsentDestination,
        'builtInConsentEndpoints': accepted.toList(),
        'enabled': enabled ?? this.enabled,
        'readSchedule': readSchedule ?? this.readSchedule,
        'agentPermission': schedulePermission.name,
        'agentApprovalVersion': 2,
        'right': right ?? this.right,
        'orbFraction': (orbFraction ?? this.orbFraction).clamp(0, 1),
        'orbLongPressAction':
            (orbLongPressAction ?? this.orbLongPressAction).name,
        'effort': (effort ?? this.effort).name,
        'modelEfforts': {
          ..._modelEfforts,
          if (usePersonal && personalConnection != null)
            personalConnection!.model: (effort ?? this.effort).name,
        },
      };
      await r.saveSettings(next);
      this.consent = next['consent'] as bool;
      voiceConsent = next['voiceConsent'] as bool;
      this.enabled = next['enabled'] as bool;
      this.readSchedule = next['readSchedule'] as bool;
      this.right = next['right'] as bool;
      this.orbFraction = (next['orbFraction'] as num).toDouble();
      this.orbLongPressAction = AiOrbLongPressAction.fromStored(
        next['orbLongPressAction'],
      );
      this.effort = AiEffort.values.byName(next['effort'] as String);
      _modelEfforts
        ..clear()
        ..addAll(Map<String, String>.from(next['modelEfforts'] as Map));
    } finally {
      configuring = false;
      _notify();
    }
  }

  Future<void> selectBuiltInModel(AiBuiltInModel model) async {
    if (busy || configuring || !ready || usePersonal) {
      throw StateError('请先结束当前操作。');
    }
    if (model == builtInModel) return;
    configuring = true;
    _notify();
    try {
      final config = AiConnection.builtIn(model);
      final settings = await _repo!.settings();
      final accepted = _acceptedBuiltInEndpoints(settings);
      final nextConsent =
          !credentialError && accepted.contains(config.endpoint);
      await _repo!.saveSettings({
        ...settings,
        'builtInModel': model.name,
        // Restore only this destination's own previously granted consent.
        'consent': nextConsent,
        'consentEndpoint': config.endpoint,
        'builtInConsentEndpoints': accepted.toList(),
      });
      if (_disposed) return;
      builtInModel = model;
      consent = nextConsent;
      error = null;
    } finally {
      configuring = false;
      _notify();
    }
  }

  /// Save the paired model and effort in one transaction before exposing them.
  Future<void> selectPreset(AiPreset preset) async {
    if (busy || configuring || !ready || usePersonal) {
      throw StateError('请先结束当前操作。');
    }
    if (preset.model == builtInModel && preset.effort == effort) return;
    configuring = true;
    _notify();
    try {
      final settings = await _repo!.settings();
      final accepted = _acceptedBuiltInEndpoints(settings);
      final nextConsent =
          !credentialError && accepted.contains(preset.connection.endpoint);
      await _repo!.saveSettings({
        ...settings,
        'builtInModel': preset.model.name,
        'effort': preset.effort.name,
        'consent': nextConsent,
        'consentEndpoint': preset.connection.endpoint,
        'builtInConsentEndpoints': accepted.toList(),
      });
      if (_disposed) return;
      builtInModel = preset.model;
      effort = preset.effort;
      consent = nextConsent;
      error = null;
    } finally {
      configuring = false;
      _notify();
    }
  }

  Future<void> configurePersonal({
    required AiConnection config,
    required bool enabled,
    String key = '',
  }) async {
    if (busy || configuring || !ready) throw StateError('请等待回答或设置保存完成。');
    if (!config.custom) throw ArgumentError('需要自定义连接。');
    final supplied = key.trim();
    final sameEndpoint = personalConnection?.endpoint == config.endpoint;
    final nextKey = supplied.isEmpty && sameEndpoint ? _personalKey : supplied;
    if ((nextKey.isEmpty && !config.preset.keyOptional) ||
        nextKey.length > 4096 ||
        RegExp(r'\s').hasMatch(nextKey)) {
      throw ArgumentError('请填写密钥；更换端点时需要重新输入密钥。');
    }
    configuring = true;
    _notify();
    try {
      await _secrets.write(
        jsonEncode({...config.toJson(), 'key': nextKey, 'enabled': enabled}),
      );
      // A model switch on the same service keeps the user's data consent.
      final keepConsent =
          sameEndpoint && usePersonal == enabled && consent && byoOnly;
      if (!keepConsent) {
        await _repo!.saveSettings({
          ...await _repo!.settings(),
          'consent': false,
        });
      } else {
        await _repo!.saveSettings({
          ...await _repo!.settings(),
          'consentEndpoint': config.endpoint,
        });
      }
      if (_disposed) return;
      final modelOnly = sameEndpoint && personalConnection != null;
      personalConnection = config;
      _personalKey = nextKey;
      credentialError = false;
      usePersonal = enabled;
      consent = keepConsent;
      if (!modelOnly) requestCount = reportedTokens = pendingNanos = 0;
      await refreshBudget();
      effort = aiEffortForSetting(config);
      if (!modelOnly) newChat();
    } finally {
      configuring = false;
      _notify();
    }
  }

  /// Key to use for a draft connection: the typed one, else the saved key
  /// when the endpoint is unchanged.
  String keyFor(AiConnection draft, String typed) {
    final t = typed.trim();
    if (t.isNotEmpty) return t;
    return personalConnection?.endpoint == draft.endpoint ? _personalKey : '';
  }

  /// Persist a changed personal connection (model list, order, default,
  /// per-model depth/JSON) in the secret store alongside the existing key.
  Future<void> _writePersonal(AiConnection next) async {
    if (busy || configuring || !ready) throw StateError('请等待回答或设置保存完成。');
    if (personalConnection == null) throw StateError('尚未连接模型服务。');
    configuring = true;
    _notify();
    try {
      await _secrets.write(
        jsonEncode({
          ...next.toJson(),
          'key': _personalKey,
          'enabled': usePersonal || byoOnly,
        }),
      );
      if (_disposed) return;
      personalConnection = next;
      if (usePersonal) effort = aiEffortForSetting(next);
    } finally {
      configuring = false;
      _notify();
    }
  }

  /// Depth/JSON for the active personal model.
  AiReasoningSetting get reasoning =>
      personalConnection?.reasoningSetting ?? const AiReasoningSetting();

  Future<void> setReasoning(AiReasoningSetting next) async {
    final current = personalConnection;
    if (current == null) return;
    final error = aiCustomJsonError(next.customJson);
    if (error != null) throw ArgumentError(error);
    await _writePersonal(
      current.withEntry(current.entry.copyWith(reasoning: next)),
    );
  }

  /// Replace "我的模型" (order, aliases, per-model settings) and the default.
  Future<void> saveModels(
    List<AiModelEntry> models, {
    String? defaultModel,
  }) async {
    final current = personalConnection;
    if (current == null) return;
    for (final e in models) {
      final error = aiCustomJsonError(e.reasoning.customJson);
      if (error != null) throw ArgumentError('${e.label}：$error');
    }
    await _writePersonal(
      current.withModels(models, defaultModel: defaultModel),
    );
  }

  /// Switch model on the current provider; restores that model's depth.
  Future<void> selectModel(String model) async {
    final current = personalConnection;
    if (current == null || model.trim().isEmpty) return;
    if (current.model == model) return;
    if (current.models.any((e) => e.id == model)) {
      // Quick switch inside "我的模型": same endpoint, key and consent.
      await _writePersonal(current.withModel(model));
      return;
    }
    await configurePersonal(config: current.withModel(model), enabled: true);
  }

  Future<void> useBuiltIn() async {
    if (credentialError) return recoverCredentials();
    if (personalConnection == null) return;
    await configurePersonal(config: personalConnection!, enabled: false);
  }

  Future<void> recoverCredentials() async {
    if (busy || configuring || _repo == null) throw StateError('暂时无法恢复设置。');
    configuring = true;
    _notify();
    try {
      await _secrets.clear();
      await _repo!.saveSettings({...await _repo!.settings(), 'consent': false});
      personalConnection = null;
      _personalKey = '';
      usePersonal = false;
      credentialError = false;
      loadError = null;
      await load();
    } finally {
      configuring = false;
      _notify();
    }
  }

  Future<void> clearPersonal() async {
    if (busy || configuring) throw StateError('请先结束当前操作。');
    configuring = true;
    _notify();
    try {
      await _secrets.clear();
      await _repo!.saveSettings({...await _repo!.settings(), 'consent': false});
      if (_disposed) return;
      personalConnection = null;
      _personalKey = '';
      usePersonal = false;
      consent = false;
      requestCount = reportedTokens = pendingNanos = 0;
      await refreshBudget();
      newChat();
    } finally {
      configuring = false;
      _notify();
    }
  }

  Future<void> openContext(AiScheduleContext c) async {
    if (busy && timetableId != c.id) stop();
    if (timetableId != c.id) {
      _contextGeneration++;
      chatId = null;
      messages.clear();
      draft = '';
      error = null;
    }
    timetableId = c.id;
    timetableName = c.name;
    await refreshBudget();
    _notify();
  }

  Future<List<Map<String, Object?>>> history() => _repo!.chats(timetableId);
  Future<bool> hasUsedAssistant() async =>
      consent || (await _repo?.hasUserMessages() ?? true);
  Future<void> selectChat(int id) async {
    if (busy) return;
    final generation = _contextGeneration;
    final chats = await history();
    if (!chats.any((c) => c['id'] == id)) throw StateError('对话不属于当前课表。');
    final rows = await _repo!.messages(id);
    if (_disposed || busy || generation != _contextGeneration) return;
    messages
      ..clear()
      ..addAll(
        rows.map(
          (r) => AiMessage(
            r['role'] as String,
            r['text'] as String,
            effort: r['effort'] as String?,
            sentAt: r['sent_ms'] is int
                ? DateTime.fromMillisecondsSinceEpoch(r['sent_ms'] as int)
                : null,
            waitTime: r['wait_ms'] is int
                ? Duration(milliseconds: r['wait_ms'] as int)
                : null,
            thinkingObserved: r['thinking_observed'] == 1,
            refs: (jsonDecode(r['refs'] as String) as List)
                .map((v) => Map<String, dynamic>.from(v as Map))
                .toList(),
            proposal: _decodeProposal(r['action']),
          ),
        ),
      );
    for (final m in List<AiMessage>.of(messages)) {
      final p = m.proposal;
      if (p == null || scheduleGateway == null) continue;
      final record = await scheduleGateway!.record(p.id);
      if (_disposed || busy || generation != _contextGeneration) return;
      if (record != null) {
        p.state = record['undone_revision'] == null ? 'applied' : 'undone';
      }
    }
    chatId = id;
    error = null;
    _notify();
  }

  void newChat() {
    if (busy) return;
    chatId = null;
    messages.clear();
    draft = '';
    error = null;
    _notify();
  }

  Future<void> deleteChat(int id) async {
    if (busy) return;
    await _repo!.deleteChat(id);
    if (chatId == id) newChat();
    _notify();
  }

  Future<void> clearHistory() async {
    if (busy) return;
    await _repo!.clearChats();
    newChat();
  }

  void stop() {
    _cancelled = true;
    _client.cancel();
    if (_retryAbort != null && !_retryAbort!.isCompleted) {
      _retryAbort!.complete();
    }
  }

  void _startWait() {
    _waitWatch.reset();
    _waitWatch.start();
    _waitPulse?.cancel();
    _waitPulse = Timer.periodic(const Duration(seconds: 1), (_) {
      if (busy) _notify();
    });
  }

  void _finishWait() {
    if (_waitWatch.isRunning) {
      _waitWatch.stop();
      _waitAccumulated += _waitWatch.elapsed;
      _waitWatch.reset();
    }
    _waitPulse?.cancel();
    _waitPulse = null;
  }

  Future<void> _pauseRetry(Duration duration) async {
    final abort = Completer<void>();
    _retryAbort = abort;
    Timer? timer;
    final done = Completer<void>();
    final delayed = _retryDelay?.call(duration) ?? done.future;
    if (_retryDelay == null) timer = Timer(duration, () => done.complete());
    try {
      await Future.any([delayed, abort.future]);
    } finally {
      timer?.cancel();
      if (identical(_retryAbort, abort)) _retryAbort = null;
    }
  }

  void _schedulePaint() {
    _paint ??= Timer(const Duration(milliseconds: 32), () {
      _paint = null;
      _notify();
    });
  }

  Future<void> send(String text, AiScheduleContext Function() context) async {
    if (busy ||
        configuring ||
        !ready ||
        !consent ||
        !enabled ||
        text.trim().isEmpty) {
      return;
    }
    if (!configured) {
      error = '连接密钥暂不可用，请重试读取配置，或在高级设置填写个人 API。';
      _notify();
      return;
    }
    if (text.length > 4000) {
      error = '单次问题请控制在4000字以内。';
      _notify();
      return;
    }
    final initial = context();
    if (initial.id != timetableId) {
      error = '课表已切换，请重新打开助手。';
      _notify();
      return;
    }
    busy = true;
    _cancelled = false;
    error = null;
    phase = '正在连接';
    retryCount = 0;
    retryExhausted = false;
    thinkingObserved = false;
    _waitAccumulated = Duration.zero;
    _waitWatch.reset();
    draft = '';
    publicSummary = '';
    backgroundIssue = null;
    _notify();
    final savedEffort = effort;
    final sentAt = _now();
    final config = connection;
    final prices = config.prices;
    final personalRequest = usePersonal;
    final requestKey = personalRequest ? _personalKey : _builtInKey;
    _client.connection = config;
    final canRead = readSchedule;
    final canWrite = canManageSchedule;
    _client.scheduleTools = aiScheduleTools(writable: canWrite);
    final generation = _contextGeneration;
    var requestChat = chatId;
    final previousMessages = List<AiMessage>.of(messages);
    bool isCurrent() => !_disposed && generation == _contextGeneration;
    void requireActive() {
      if (_cancelled || !isCurrent()) {
        throw const AiFailure('已停止生成。');
      }
      if (context().id != initial.id) {
        throw const AiFailure('课表已切换，生成已停止。');
      }
    }

    void requireUnchangedSchedule() {
      requireActive();
      if (context().snapshot.revision != initial.snapshot.revision) {
        throw const AiFailure('课表已变化，本次操作已停止。请重新发送，以当前课表生成方案。');
      }
    }

    final refs = <String, Map<String, dynamic>>{};
    var responseText = '';
    AiScheduleProposal? proposedAction;
    try {
      void unavailable() {
        backgroundAvailable = false;
        backgroundIssue = '后台保护暂不可用，建议保持应用在前台等待回答。';
        _notify();
      }

      backgroundAvailable = await _backgroundTask.start(
        onExpired: stop,
        onUnavailable: unavailable,
      );
      if (!backgroundAvailable &&
          defaultTargetPlatform == TargetPlatform.android &&
          !kIsWeb) {
        unavailable();
      }
      requireActive();
      if (!personalRequest) {
        phase = '正在校准额度时间';
        _notify();
        final trusted = await _clock.synchronize();
        requireActive();
        await _repo!.acceptTrustedTime(trusted);
        requireActive();
        await refreshBudget();
      }
      requestChat ??= await _repo!.createChat(initial.id, '新对话');
      requireActive();
      chatId = requestChat;
      await _repo!.addMessage(requestChat, 'user', text.trim(), sentAt: sentAt);
      requireActive();
      final userMessage = AiMessage('user', text.trim(), sentAt: sentAt);
      messages.add(userMessage);
      previousMessages.add(userMessage);
      draft = '';
      final payload = <Map<String, dynamic>>[
        {
          'role': 'system',
          'content': initial.instructions(
            _now(),
            canRead,
            manage: canWrite,
            uiRequest: text,
          ),
        },
        for (final m
            in previousMessages
                .where((m) => m.role == 'user' || m.role == 'assistant')
                .toList()
                .reversed
                .take(12)
                .toList()
                .reversed)
          {
            'role': m.role,
            'content': _agentMessageContent(m),
            if (config.isDeepSeek && m.role == 'assistant' && canRead)
              'reasoning_content': '',
          },
      ];
      for (var round = 0; round < 5; round++) {
        requireActive();
        AiEvent? terminal;
        var received = '';
        while (true) {
          requireActive();
          await refreshBudget();
          requireActive();
          // Structured answers need room for useful content and their schema.
          // This remains an upper bound under the existing quota reservation.
          const preferredOutput = 2048;
          // Tool definitions also count toward provider input usage. Include
          // them only in the conservative reservation, never duplicate them
          // into the conversation sent to the model.
          final reservePayload = [
            ...payload,
            if (canRead)
              {'role': 'system', 'content': jsonEncode(_client.scheduleTools)},
          ];
          final inputReserve = aiReserveNanos(
            reservePayload,
            0,
            prices: prices,
          );
          final maxOutput = personalRequest
              ? preferredOutput
              : ((available - inputReserve) ~/ prices.reservationRate).clamp(
                  0,
                  preferredOutput,
                );
          if (maxOutput < 128) {
            throw AiFailure(
              weekRemaining < remaining ? '本周额度不足，请下周再用。' : '今日额度不足，请明日再用。',
            );
          }
          final requestId =
              '${_now().microsecondsSinceEpoch}-${Random.secure().nextInt(1 << 32)}';
          await _repo!.reserve(
            requestId,
            personalRequest ? _now() : quotaNow,
            aiReserveNanos(reservePayload, maxOutput, prices: prices),
            personal: personalRequest,
          );
          terminal = null;
          received = '';
          var activity = false, attempted = false;
          AiUsage? reportedUsage;
          AiFailure? failure;
          _startWait();
          phase = '正在连接';
          _notify();
          try {
            requireActive();
            attempted = true;
            await for (final event in _client.generate(
              key: requestKey,
              messages: payload,
              effort: savedEffort,
              maxOutput: maxOutput,
              tools: canRead,
            )) {
              // Retain the latest report even if stop/context-switch occurs
              // immediately after it arrives. Invalid reports clear stale data.
              if (event.usageReported || event.usage != null) {
                reportedUsage = event.usage;
              }
              requireActive();
              final previousPhase = phase;
              if (event.stage == 'connecting') phase = '正在连接';
              if (event.stage == 'waiting') phase = '等待模型响应';
              if (event.stage == 'thinking') {
                thinkingObserved = true;
                phase = savedEffort == AiEffort.high ? '正在深入思考' : '正在思考';
              }
              if (event.stage == 'tool') {
                phase = '正在准备课表操作';
                _finishWait();
              }
              if (event.publicSummary.isNotEmpty) {
                publicSummary += event.publicSummary;
                if (publicSummary.length > 1200) {
                  publicSummary = publicSummary.substring(
                    publicSummary.length - 1200,
                  );
                }
                _schedulePaint();
              }
              activity |= event.activity || (event.usage?.tokens ?? 0) > 0;
              if (phase != previousPhase) _notify();
              if (event.text.isNotEmpty) {
                activity = true;
                _finishWait();
                phase = '正在生成回答';
                received += event.text;
                responseText += event.text;
                if (responseText.length > 60000) {
                  stop();
                  throw const AiFailure('回答过长，已停止。');
                }
                draft = responseText;
                _schedulePaint();
              }
              if (event.done) terminal = event;
            }
            if (terminal == null) {
              throw const AiFailure('模型没有完成响应。', retryable: true);
            }
            if (terminal.tools.isEmpty && received.trim().isEmpty) {
              throw const AiFailure('模型没有返回可见回答。', retryable: true);
            }
          } catch (e) {
            failure = e is AiFailure ? e : const AiFailure('助手操作未完成。');
          } finally {
            _finishWait();
            if (reportedUsage != null) {
              // Reporting is independent of rendering/transport completion.
              // Do not retain max-output reservation after billed usage exists.
              await _repo!.settle(requestId, reportedUsage);
            } else if (!attempted ||
                (failure?.requestRejected == true && !activity)) {
              // Busy/auth/invalid-request rejection did not start generation.
              // Keep the audit row but release this attempt before retrying.
              await _repo!.settle(requestId, const AiUsage(0, 0));
            }
            await refreshBudget();
          }
          requireActive();
          if (failure == null) break;
          final safeToRetry = failure.requestRejected && !activity;
          if (failure.retryable && safeToRetry && retryCount < 3) {
            retryCount++;
            phase = '正在重新连接 · $retryCount/3';
            _notify();
            await _pauseRetry(Duration(seconds: 1 << retryCount));
            requireActive();
            continue;
          }
          if (failure.retryable && safeToRetry && retryCount >= 3) {
            retryExhausted = true;
            throw const AiFailure('已重新尝试 3 次，模型仍繁忙或无响应，请稍后再试。');
          }
          if (failure.retryable && !safeToRetry && !activity) {
            throw AiFailure('${failure.message} 已停止自动重试，避免重复消耗。');
          }
          throw failure;
        }
        requireActive();
        if (terminal == null) throw const AiFailure('回答未完整结束，预留额度暂予保留。');
        if (terminal.tools.isEmpty) {
          if (responseText.trim().isEmpty) {
            throw const AiFailure('模型没有返回可见回答，请稍后重试。');
          }
          if (terminal.truncated) {
            responseText += '\n\n〔回答达到单次长度上限，可继续回答〕';
          }
          break;
        }
        if (round == 4) throw const AiFailure('本次课表操作已达到查询次数上限，请缩小范围后再问。');
        if (!canRead || context().id != initial.id) {
          throw const AiFailure('课表读取已停止。');
        }
        requireUnchangedSchedule();
        phase = '正在核对当前课表';
        _notify();
        payload.add({
          'role': 'assistant',
          'content': received.isEmpty ? null : received,
          if (config.isDeepSeek) 'reasoning_content': terminal.toolReasoning,
          'tool_calls': terminal.tools.map((t) => t.toJson()).toList(),
        });
        for (final tool in terminal.tools) {
          requireUnchangedSchedule();
          if (tool.id.isEmpty ||
              !{
                'query_schedule',
                'describe_schedule',
                if (canWrite) 'propose_schedule_changes',
                if (canWrite) 'prepare_schedule_undo',
              }.contains(tool.name)) {
            throw const AiFailure('模型请求了未授权的操作，已阻止。');
          }
          phase = switch (tool.name) {
            'query_schedule' => '正在查询课程与上课地点',
            'describe_schedule' => '正在读取当前课表目录',
            'prepare_schedule_undo' => '正在核对可撤销的修改',
            _ => '正在校验课表修改方案',
          };
          _notify();
          Map<String, dynamic> result;
          try {
            final args = Map<String, dynamic>.from(
              jsonDecode(tool.arguments) as Map,
            );
            if (tool.name == 'propose_schedule_changes' ||
                tool.name == 'prepare_schedule_undo') {
              if (terminal.tools.length != 1) {
                throw const AiActionException('请先完成查询，再单独提交一个批量修改方案。');
              }
              if (!canManageSchedule || scheduleGateway == null) {
                throw const AiActionException('课表修改授权已关闭。');
              }
              if (tool.name == 'prepare_schedule_undo') {
                if (args.isNotEmpty) {
                  throw const AiActionException('撤销工具不接受额外参数。');
                }
                proposedAction = await scheduleGateway!.prepareUndo();
              } else {
                if (args.length != 1 || args['operations'] is! List) {
                  throw const AiActionException('修改方案参数不正确。');
                }
                proposedAction = await scheduleGateway!.prepare(
                  (args['operations'] as List)
                      .map((e) => Map<String, dynamic>.from(e as Map))
                      .toList(),
                );
              }
              requireUnchangedSchedule();
              if (canAutoApply(proposedAction)) {
                phase = '正在保存已授权的修改';
                _notify();
                await commitProposal(
                  proposedAction,
                  automatic: true,
                  guard: requireUnchangedSchedule,
                );
                responseText = '已按授权保存修改。下方列出实际变更，可查看或撤销。';
              } else {
                responseText = '已准备好课表修改方案，尚未写入。请核对前后内容和影响范围，再确认执行。';
              }
              draft = responseText;
              result = {'status': proposedAction.state};
            } else if (tool.name == 'describe_schedule') {
              if (args.isNotEmpty) {
                throw const AiActionException('目录查询不接受额外参数。');
              }
              result = initial.catalog();
            } else {
              final query = initial.query(args);
              result = query.data;
              for (final row in query.rows) {
                refs[row.originId] = {
                  'origin': row.originId,
                  'date': row.actualDate.iso,
                  'name': row.title,
                  'start': row.startMinute,
                  'end': row.endMinute,
                  'room': row.room,
                  'timetable': initial.id,
                };
              }
            }
          } on AiFailure {
            rethrow;
          } catch (e) {
            proposedAction = null;
            result = {
              'error': e is AiActionException
                  ? e.message
                  : '操作参数无效或课表已变化。请重新查询准确目标；日期查询每次最多31天。',
            };
          }
          payload.add({
            'role': 'tool',
            'tool_call_id': tool.id,
            'content': jsonEncode(result),
          });
        }
        if (proposedAction != null) break;
        phase = savedEffort == AiEffort.high ? '正在深入整理' : '正在整理回答';
        _notify();
      }
      final citations = refs.values.take(24).toList();
      if (proposedAction == null) {
        responseText = aiSupplementScheduleUi(
          responseText,
          citations,
          request: text,
        );
      }
      final repliedAt = _now();
      await _repo!.addMessage(
        requestChat,
        'assistant',
        responseText,
        effort: savedEffort.name,
        refs: citations,
        waitMillis: waitElapsed.inMilliseconds,
        thinkingObserved: thinkingObserved,
        action: proposedAction?.toJson(),
        sentAt: repliedAt,
      );
      if (isCurrent()) {
        messages.add(
          AiMessage(
            'assistant',
            responseText,
            effort: savedEffort.name,
            refs: citations,
            waitTime: waitElapsed,
            thinkingObserved: thinkingObserved,
            proposal: proposedAction,
            sentAt: repliedAt,
          ),
        );
        if (!_cancelled) {
          _complete(
            kind: proposedAction == null
                ? AiCompletionKind.answer
                : proposedAction.state == 'applied'
                ? AiCompletionKind.operation
                : AiCompletionKind.approval,
            preview: proposedAction == null
                ? responseText
                : _operationSummary(proposedAction),
            chat: requestChat,
            timetable: initial.id,
            name: initial.name,
          );
        }
      }
    } catch (e) {
      if (isCurrent()) {
        error = e is AiFailure
            ? e.message
            : e is AiTimeException
            ? e.toString()
            : '助手操作未完成，原聊天与课表数据已保留。';
        if (!_cancelled) {
          _complete(
            kind: proposedAction?.state == 'applied'
                ? AiCompletionKind.operation
                : AiCompletionKind.failure,
            preview: proposedAction?.state == 'applied'
                ? '${_operationSummary(proposedAction!)}；回答未完整生成，可打开核对。'
                : error!,
            chat: requestChat,
            timetable: initial.id,
            name: initial.name,
          );
        }
      }
      if (responseText.isNotEmpty && requestChat != null) {
        final partial = '$responseText\n\n〔回答未完成〕';
        try {
          await _repo!.addMessage(
            requestChat,
            'assistant',
            partial,
            sentAt: _now(),
            effort: savedEffort.name,
            waitMillis: waitElapsed.inMilliseconds,
            thinkingObserved: thinkingObserved,
          );
          if (isCurrent()) {
            messages.add(
              AiMessage(
                'assistant',
                partial,
                sentAt: _now(),
                effort: savedEffort.name,
                waitTime: waitElapsed,
                thinkingObserved: thinkingObserved,
              ),
            );
          }
        } catch (_) {}
      }
    } finally {
      await _backgroundTask.finish();
      _finishWait();
      _paint?.cancel();
      _paint = null;
      busy = false;
      draft = '';
      phase = '';
      _notify();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    stop();
    _finishWait();
    _paint?.cancel();
    // In-flight send settles/persists before its final close.
    if (busy) {
      Future<void>(() async {
        while (busy) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
        await _repo?.close();
      });
    } else {
      unawaited(_repo?.close());
    }
    super.dispose();
  }
}
