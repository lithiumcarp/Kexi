import 'preview_notice.dart';
import 'p2_render_selector.dart';
import 'p2_palette.dart';
import 'p2_haptics.dart';
import 'p2_scroll.dart';
import 'p2_week_picker.dart';
import 'p2_course_colors.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'data/sqlite_schedule_repository.dart';
import 'domain/calendar.dart';
import 'domain/models.dart';
import 'domain/occurrence_resolver.dart';
import 'domain/schedule_editing.dart';
import 'p2_course_card.dart';
import 'p2_forms.dart';
import 'p2_grid.dart';
import 'p2_motion.dart';
import 'p2_setup.dart';
import 'p2_csv_import.dart';
import 'p2_store.dart';
import 'p2_visual.dart';
import 'local_preferences.dart';
import 'p4_reminder_page.dart';
import 'p4_reminder_check.dart';
import 'p2_quote_header.dart';
import 'p2_liquid_glass.dart';
import 'p2_primary_header.dart';
import 'p2_primary_pager.dart';
import 'p2_form_sheet.dart';
import 'p2_lifecycle.dart';
import 'p2_optional_setup.dart';
import 'p2_theme.dart';
import 'p2_quote_history.dart';
import 'p2_proactive_tips.dart';
import 'home_widgets/home_widgets_page.dart';
import 'p2_home_state.dart';
import 'p2_countdown.dart';
import 'ai/ai_orb.dart';
import 'ai/ai_page.dart';
import 'r11/adaptive_dock.dart';
import 'r11/day_editor.dart';
import 'r11/day_timeline.dart';
import 'r11/rest_day.dart';
import 'r11/glass_gate.dart';
import 'r11/settings_tab.dart';
import 'r11/tables_tab.dart';
import 'r11/glass_mode.dart';
import 'ai/ai_context.dart';
import 'ai/ai_quote_explanation.dart';
import 'ai/ai_completion_banner.dart';
import 'ai/ai_controller.dart';
import 'ai/ai_system_speech.dart';
import 'ai/ai_voice_controller.dart';
import 'ai/ai_voice_transport.dart';
import 'ai/ai_voice_overlay.dart';
import 'ai/ai_voice_usage.dart';
import 'ai/ai_voice_consent.dart';
import 'domain/shiguang_quote.dart';
import 'r12/day_swipe.dart';
import 'r12/wallpaper_layer.dart';

class TimetableP2App extends StatefulWidget {
  const TimetableP2App({super.key, this.openRepository, this.now});

  final Future<SqliteScheduleRepository> Function()? openRepository;
  final DateTime Function()? now;

  @override
  State<TimetableP2App> createState() => _TimetableP2AppState();
}

class _TimetableP2AppState extends State<TimetableP2App> {
  final _glass = P2GlassController();
  late final _glassNavigation = P2GlassNavigatorObserver(_glass);
  late final _tips = P2TipController(
    store: _store,
    rootReady: () {
      final shell = _shellKey.currentState;
      return shell != null &&
          !_openingWidget &&
          !_openingReply &&
          !_store.saving &&
          !_store.savingPreferences &&
          !_store.pendingCsvImport &&
          !_store.preferences.setupCsvPending &&
          !shell._formSheet.isActive &&
          !shell._aiOpen &&
          !shell._weekPickerOpen &&
          shell._voice.phase == AiVoicePhase.idle;
    },
    assistantReady: () => !_store.ai.viewing,
    open: _openTip,
  );
  final _navigator = GlobalKey<NavigatorState>();
  static const _widgetNavigation = MethodChannel(
    'app.ruqiclass.carp/widget-navigation',
  );
  Map<String, dynamic>? _pendingWidget;
  bool _openingWidget = false;
  String _shellIdentity = '';
  GlobalKey<_P2ShellState> _shellKey = GlobalKey<_P2ShellState>();
  int? _lastShellTab;

  void _openTip(P2Tip tip) {
    final shell = _shellKey.currentState;
    if (shell == null || !mounted) return;
    switch (tip) {
      case P2Tip.notifications:
        unawaited(shell._openEditor(P4ReminderCheckPage(store: _store)));
      case P2Tip.liveCard:
        unawaited(
          shell._openEditor(P4ReminderPage(store: _store, openLive: true)),
        );
      case P2Tip.assistant:
        unawaited(shell._openAi(initialDraft: '我明天几点上第一节课？'));
      case P2Tip.widget:
        unawaited(
          shell._openEditor(
            HomeWidgetsPage(prepare: _store.refreshHomeWidgets),
          ),
        );
    }
  }

  Key _keyForShell(ScheduleSnapshot schedule) {
    final identity =
        '${_store.activeTimetableId}/${schedule.term!.id}/${schedule.term!.firstMonday.iso}/${schedule.term!.totalWeeks}';
    if (identity != _shellIdentity) {
      _shellIdentity = identity;
      _shellKey = GlobalKey<_P2ShellState>();
    }
    return _shellKey;
  }

  void _checkWidgetLaunch() {
    if (!mounted ||
        _openingWidget ||
        _pendingWidget == null ||
        _store.snapshot == null ||
        _store.saving) {
      return;
    }
    _openingWidget = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final launch = _pendingWidget;
      _pendingWidget = null;
      try {
        if (!mounted || launch == null) return;
        final id = launch['timetableId'];
        if (id is! String ||
            !_store.timetables.any((table) => table.id == id)) {
          throw StateError('这份课表已删除，请重新配置桌面组件。');
        }
        if (_store.ai.busy && id != _store.activeTimetableId) {
          throw StateError('助手正在处理，请稍后再切换课表。');
        }
        if (id != _store.activeTimetableId) await _store.switchTimetable(id);
        if (!mounted) return;
        final nav = _navigator.currentState;
        nav?.popUntil((route) => route.isFirst);
        final nextFrame = WidgetsBinding.instance.endOfFrame;
        WidgetsBinding.instance.scheduleFrame();
        await nextFrame;
        if (!mounted) return;
        _shellKey.currentState?._select(1);
        final origin = launch['originId'], date = launch['date'];
        if (origin == null) return;
        final occurrence = OccurrenceResolver(_store.snapshot!)
            .allOccurrences()
            .where(
              (item) =>
                  item.originId == origin &&
                  item.actualDate.iso == date &&
                  item.courseId == launch['courseId'],
            )
            .firstOrNull;
        if (occurrence == null) throw StateError('这节课程已变更或删除，请查看最新课表。');
        if (nav == null) return;
        unawaited(
          nav.push<void>(
            MaterialPageRoute(
              builder: (context) => P2DetailPage(
                store: _store,
                occurrence: occurrence,
                heroTag: 'widget-${occurrence.originId}',
                backdropAnimation: const AlwaysStoppedAnimation(1),
                reduceMotion: MediaQuery.disableAnimationsOf(context),
              ),
            ),
          ),
        );
      } catch (error) {
        if (mounted && _navigator.currentState?.overlay != null) {
          showP2Error(_navigator.currentState!.overlay!.context, error);
        }
      } finally {
        _openingWidget = false;
        if (mounted && _pendingWidget != null) _checkWidgetLaunch();
      }
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  bool _openingReply = false;
  Future<void> _openReply(AiCompletion result) async {
    final nav = _navigator.currentState;
    if (nav == null ||
        _openingReply ||
        _store.ai.viewing ||
        _store.snapshot == null) {
      return;
    }
    if (result.timetable != _store.activeTimetableId) {
      ScaffoldMessenger.of(nav.overlay!.context).showSnackBar(
        const SnackBar(content: Text('这段回答保存在对应课表的聊天记录中，请切换课表后查看。')),
      );
      return;
    }
    _openingReply = true;
    AiScheduleContext current() => AiScheduleContext(
      _store.snapshot!,
      _store.activeTimetableId,
      _store.activeTimetableName,
    );
    try {
      if (_store.ai.busy && _store.ai.chatId != result.chat) {
        ScaffoldMessenger.of(nav.overlay!.context).showSnackBar(
          const SnackBar(content: Text('当前回答仍在生成，请稍后从聊天记录中查看这段对话。')),
        );
        return;
      }
      await _store.ai.openContext(current());
      if (result.chat != null) await _store.ai.selectChat(result.chat!);
      if (!mounted) return;
      await nav.push<void>(
        MaterialPageRoute(
          builder: (_) => AiPage(
            ai: _store.ai,
            contextProvider: current,
            onCourse: (ref) {
              if (ref['timetable'] != _store.activeTimetableId ||
                  _store.snapshot == null) {
                return;
              }
              final occurrence = OccurrenceResolver(_store.snapshot!)
                  .allOccurrences()
                  .where((o) => o.originId == ref['origin'])
                  .firstOrNull;
              if (occurrence == null) {
                showP2Error(nav.overlay!.context, '课程已变更或删除，请重新查询。');
                return;
              }
              nav.push<void>(
                MaterialPageRoute(
                  builder: (_) => P2DetailPage(
                    store: _store,
                    occurrence: occurrence,
                    heroTag: 'ai-${occurrence.originId}',
                    backdropAnimation: const AlwaysStoppedAnimation(1),
                    reduceMotion: MediaQuery.disableAnimationsOf(
                      nav.overlay!.context,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(nav.overlay!.context).showSnackBar(
          const SnackBar(content: Text('这段对话已删除或暂时无法读取，请到聊天记录中查看。')),
        );
      }
    } finally {
      _openingReply = false;
    }
  }

  late final P2Store _store = P2Store(
    openRepository: widget.openRepository,
    now: widget.now,
  )..load();

  @override
  void initState() {
    super.initState();
    _tips.start();
    _store.addListener(_checkWidgetLaunch);
    _widgetNavigation.setMethodCallHandler((call) async {
      if (call.method == 'open' && call.arguments is Map) {
        _pendingWidget = Map<String, dynamic>.from(call.arguments as Map);
        _checkWidgetLaunch();
      }
    });
    unawaited(() async {
      try {
        final launch = await _widgetNavigation.invokeMapMethod<String, dynamic>(
          'take',
        );
        if (mounted && launch != null && _pendingWidget == null) {
          _pendingWidget = launch;
          _checkWidgetLaunch();
        }
      } catch (_) {
        /* Not available on desktop test hosts. */
      }
    }());
    unawaited(_store.ai.load());
  }

  @override
  void dispose() {
    _widgetNavigation.setMethodCallHandler(null);
    _tips.dispose();
    _store.removeListener(_checkWidgetLaunch);
    _store.dispose();
    _glass.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return P2RenderSelector<LocalPreferences>(
      source: _store,
      select: () => _store.preferences,
      builder: (context, preferences, _) => MaterialApp(
        navigatorKey: _navigator,
        navigatorObservers: [_glassNavigation, _tips],
        title: '课汐',
        scrollBehavior: const P2ScrollBehavior(),
        debugShowCheckedModeBanner: false,
        theme: p2AppTheme(
          Brightness.light,
          preferences.backgroundSeed,
          predictiveBack: preferences.predictiveBackEnabled,
        ),
        darkTheme: p2AppTheme(
          Brightness.dark,
          preferences.backgroundSeed,
          predictiveBack: preferences.predictiveBackEnabled,
        ),
        themeMode: switch (_store.preferences.appearance) {
          AppAppearance.system => ThemeMode.system,
          AppAppearance.light => ThemeMode.light,
          AppAppearance.dark => ThemeMode.dark,
        },
        builder: (context, child) => P2WallpaperScope(
          wallpaper: P2Wallpaper.fromPreferences(
            _store.preferences,
            _store.avatarStorage,
          ),
          child: P2GlassGate(
            controller: _glass,
            preferences: _store.preferences,
            child: P2HapticScope(
              enabled: _store.preferences.hapticFeedback,
              feedback: _store.haptics,
              child: MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  disableAnimations:
                      MediaQuery.disableAnimationsOf(context) ||
                      _store.preferences.reduceMotion,
                ),
                child: P2RouteCanvas(
                  child: P2SystemAppearance(
                    child: P2LifecycleGate(
                      child: NotificationListener<ScrollNotification>(
                        onNotification: (notification) {
                          if (notification is ScrollUpdateNotification &&
                              notification.metrics is PageMetrics) {
                            _glass.pauseForMotion();
                          }
                          if (notification is ScrollStartNotification ||
                              notification is ScrollEndNotification) {
                            _tips.interaction();
                          }
                          return false;
                        },
                        child: AiCompletionHost(
                          ai: _store.ai,
                          onOpen: _openReply,
                          glass: _glass,
                          tips: _tips.notice,
                          child: Listener(
                            onPointerDown: (e) => _tips.pointerDown(e.pointer),
                            onPointerUp: (e) => _tips.pointerUp(e.pointer),
                            onPointerCancel: (e) => _tips.pointerUp(e.pointer),
                            child: child!,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        home: AnimatedBuilder(
          animation: _store,
          builder: (context, child) {
            if (_store.loadError != null) {
              return Scaffold(
                appBar: AppBar(title: const Text('课表读取失败')),
                body: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.error_outline_rounded, size: 46),
                        const SizedBox(height: 16),
                        const Text('原有数据已保留。请稍后重试，或保存错误信息以便排查。'),
                        const SizedBox(height: 12),
                        SelectableText('${_store.loadError}'),
                        const SizedBox(height: 20),
                        FilledButton(
                          onPressed: _store.load,
                          child: const Text('重试读取'),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }
            final schedule = _store.snapshot;
            if (schedule == null) {
              return const Scaffold(
                body: Center(child: CircularProgressIndicator()),
              );
            }
            return PreviewNoticeGate(
              store: _store,
              child: schedule.term == null
                  ? P2Setup(
                      key: ValueKey(_store.activeTimetableId),
                      store: _store,
                      isAdditionalTimetable:
                          _store.timetables.length > 1 ||
                          _store.activeTimetableId != 'default',
                    )
                  : _store.preferences.optionalSetupStage !=
                        OptionalSetupStage.done
                  ? P2OptionalSetup(store: _store)
                  : _P2Shell(
                      key: _keyForShell(schedule),
                      store: _store,
                      now: widget.now ?? DateTime.now,
                      initialTab: _lastShellTab ?? preferences.launchPage.index,
                      onTabChanged: (index) => _lastShellTab = index,
                    ),
            );
          },
        ),
      ),
    );
  }
}

class _P2Shell extends StatefulWidget {
  const _P2Shell({
    super.key,
    required this.store,
    required this.now,
    required this.initialTab,
    required this.onTabChanged,
  });
  final P2Store store;
  final DateTime Function() now;
  final int initialTab;
  final ValueChanged<int> onTabChanged;

  @override
  State<_P2Shell> createState() => _P2ShellState();
}

class _P2ShellState extends State<_P2Shell>
    with WidgetsBindingObserver, TickerProviderStateMixin {
  final _formSheet = P2FormSheetController();
  late final _dock = R11DockScrollState(vsync: this);
  // R13: the settled tab lives in a notifier only the dock listens to. A
  // shell setState on every settle rebuilt the whole shell (~205 elements on
  // the frame a tab switch lands, probe r12f_transition_cost).
  late final _selectedTab = ValueNotifier<int>(widget.initialTab);
  int get _selected => _selectedTab.value;
  final _pager = GlobalKey<P2PrimaryPagerState>();
  late final _pageProgress = ValueNotifier<double>(
    widget.initialTab.toDouble(),
  );
  final PageStorageBucket _storage = PageStorageBucket();
  final Map<int, double> _scrollOffsets = {};
  int _weekDirection = 1;
  late int _week = _initialWeek();
  // R10 week tab: single-day time axis (default for free-time schedules) or
  // the legacy whole-week period grid.
  late TimetableView _defaultView = _configuredView;
  TimetableView get _configuredView =>
      widget.store.preferences.defaultTimetableView(
        hasPeriods: widget.store.snapshot!.periods.isNotEmpty,
      );
  late bool _dayView = _defaultView == TimetableView.day;
  late int _viewDay = widget.now().weekday;
  Timer? _dateRefresh;
  ScheduleSnapshot? _scheduledSnapshot;
  DateTime Function()? _scheduledClock;
  int _homeEpoch = 0;
  // R12c: the pager caches page widgets until sceneRevision changes. Any
  // local state a page reads (day view, viewed weekday, …) must invalidate
  // it, or taps "do nothing" (device report: 单日/整周 and day strip dead).
  int _pageEpoch = 0;
  @override
  void setState(VoidCallback fn) {
    _pageEpoch++;
    super.setState(fn);
  }

  bool _leftApp = false;
  bool _weekPickerOpen = false;
  final GlobalKey _weekAnchor = GlobalKey();
  final BackdropKey _weekBackdrop = BackdropKey();
  bool _aiOpen = false;
  String? _voiceTimetable;
  bool _voiceConsentOpen = false;
  late final AiVoiceController _voice = AiVoiceController(
    capture: NativeAiVoiceCapture(),
    transportFactory: QwenVoiceTransport.new,
    loadKey: () async => widget.store.ai.byoOnly
        ? widget.store.ai.dashScopeKey
        : await const MethodChannel('app.ruqiclass.carp/ai-secrets')
                  .invokeMethod<String>('voiceKey') ??
              '',
    onReady: () => widget.store.haptics.selection(
      enabled: widget.store.preferences.hapticFeedback,
    ),
    onUsage: AiVoiceUsage.record,
    onSubmit: _submitVoice,
    systemCapture: _systemSpeech,
    systemTransport: _systemSpeech.transport,
  );
  late final SystemSpeechVoice _systemSpeech = SystemSpeechVoice();

  Future<void> _startVoice() async {
    if (_aiOpen || _formSheet.isActive || !widget.store.ai.ready) return;
    final ai = widget.store.ai;
    if (!ai.consent) {
      await _openAi();
      return;
    }
    // R13 (D1): no 百炼 key -> the phone's own recognizer. Nothing goes to
    // Alibaba then, so the Qwen voice consent does not apply.
    final system = ai.byoOnly && ai.dashScopeKey.isEmpty;
    if (!system && !ai.voiceConsent) {
      if (_voiceConsentOpen) return;
      _voiceConsentOpen = true;
      try {
        final accepted = await requestAiVoiceConsent(context, ai);
        if (mounted && accepted) showP2Error(context, '已开启语音快捷输入，请重新长按开始说话。');
      } catch (_) {
        if (mounted) showP2Error(context, '语音授权未保存，请等待当前操作结束后重试。');
      } finally {
        _voiceConsentOpen = false;
      }
      return;
    }
    if (ai.busy || ai.configuring) {
      showP2Error(context, '助手正在处理，请稍后再说，或单击查看对话。');
      return;
    }
    if (!ai.enabled || !ai.configured) {
      showP2Error(
        context,
        ai.needsProvider ? '先在 AI 设置里连接你的模型服务。' : '请先在设置中启用并配置助手。',
      );
      return;
    }
    if (ai.quotaLimited && ai.available <= 0) {
      showP2Error(context, '助手额度已用完，恢复后再试。');
      return;
    }
    if (system && !await SystemSpeechVoice.available()) {
      if (mounted) {
        showP2Error(context, '这台手机没有可用的系统语音识别，连接阿里云百炼后即可使用语音。');
      }
      return;
    }
    if (!mounted) return;
    _voiceTimetable = widget.store.activeTimetableId;
    await _voice.begin();
  }

  Future<void> _submitVoice(String text, bool Function() isCurrent) async {
    final ai = widget.store.ai;
    if (!isCurrent() ||
        !mounted ||
        widget.store.activeTimetableId != _voiceTimetable ||
        ai.busy ||
        !ai.enabled ||
        !ai.consent) {
      throw const AiVoiceException('助手或课表状态已变化，请重新发送。');
    }
    AiScheduleContext current() => AiScheduleContext(
      widget.store.snapshot!,
      widget.store.activeTimetableId,
      widget.store.activeTimetableName,
    );
    await ai.openContext(current());
    if (!isCurrent() ||
        !mounted ||
        !ai.voiceConsent ||
        widget.store.activeTimetableId != _voiceTimetable) {
      throw const AiVoiceException('课表已切换，请重新发送。');
    }
    final sending = ai.send(text, current);
    // send validates synchronously before starting. Do not claim submission
    // when a missing key or changed context rejected the request.
    if (!ai.busy && ai.error != null) {
      throw AiVoiceException(ai.error!);
    }
    unawaited(sending);
  }

  Future<void> _openAi({
    String? initialPrompt,
    String? initialDraft,
    bool focusInput = false,
    bool startNewChat = true,
  }) async {
    if (_aiOpen || _formSheet.isActive || !widget.store.ai.ready) return;
    await _voice.cancel();
    if (!mounted) return;
    // R13: no page reads _aiOpen (only the orb layer). A plain setState
    // bumped _pageEpoch and rebuilt all four cached pages on the very frame
    // the assistant sheet starts to rise.
    super.setState(() => _aiOpen = true);
    final ai = widget.store.ai;
    AiScheduleContext current() => AiScheduleContext(
      widget.store.snapshot!,
      widget.store.activeTimetableId,
      widget.store.activeTimetableName,
    );
    try {
      await ai.openContext(current());
      if (initialPrompt != null && startNewChat) ai.newChat();
      if (!mounted) return;
      await showP2FormSheet<void>(
        context: context,
        background: _formSheet,
        label: '课汐助手',
        expandedHandle: true,
        builder: (_) => AiPage(
          ai: ai,
          initialPrompt: initialPrompt,
          initialDraft: initialDraft,
          focusInput: focusInput,
          contextProvider: current,
          onCourse: (ref) {
            if (ref['timetable'] != widget.store.activeTimetableId) return;
            final occurrence = OccurrenceResolver(widget.store.snapshot!)
                .allOccurrences()
                .where((o) => o.originId == ref['origin'])
                .firstOrNull;
            if (occurrence == null) {
              showP2Error(context, '课程已变更或删除，请重新查询。');
              return;
            }
            Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => P2DetailPage(
                  store: widget.store,
                  occurrence: occurrence,
                  heroTag: 'ai-${occurrence.originId}',
                  backdropAnimation: const AlwaysStoppedAnimation(1),
                  reduceMotion: MediaQuery.disableAnimationsOf(context),
                ),
              ),
            );
          },
        ),
      );
    } catch (e) {
      if (mounted) showP2Error(context, '助手暂时无法打开，请稍后重试。');
    } finally {
      if (mounted) super.setState(() => _aiOpen = false);
    }
  }

  Future<void> _openQuote() async {
    final quote = await showP2FormSheet<ShiguangQuote>(
      context: context,
      background: _formSheet,
      label: '拾光一语',
      builder: (panelContext) => P2QuoteDetailPage(
        store: widget.store,
        onExplain: (q) {
          final ai = widget.store.ai;
          if (!ai.ready || !ai.enabled || ai.busy || ai.configuring) {
            showP2Error(
              panelContext,
              !ai.enabled ? '请先在设置中开启 AI 助手。' : '助手正在处理，请稍后再试。',
            );
            return;
          }
          final route = ModalRoute.of(panelContext);
          final nav = Navigator.of(panelContext);
          nav.popUntil((r) => identical(r, route));
          nav.pop(q);
        },
      ),
    );
    if (!mounted || quote == null) return;
    await _openAi(initialPrompt: buildAiQuoteExplanationPrompt(quote));
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.store.addListener(_onScheduleChanged);
    _scheduleDateRefresh();
    if (widget.store.pendingCsvImport ||
        widget.store.preferences.setupCsvPending) {
      widget.store.pendingCsvImport = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _openEditor(P2CsvImportPage(store: widget.store)).then((_) async {
          if (widget.store.preferences.setupCsvPending) {
            try {
              await widget.store.savePreferences(
                widget.store.preferences.copyWith(setupCsvPending: false),
              );
            } catch (error) {
              if (mounted) showP2Error(context, error);
            }
          }
        });
      });
    }
  }

  void _onScheduleChanged() {
    _scheduleDateRefresh();
    if (widget.store.snapshot?.term != null &&
        _defaultView != _configuredView) {
      setState(() {
        _defaultView = _configuredView;
        _dayView = _defaultView == TimetableView.day;
      });
    }
  }

  @override
  void didUpdateWidget(covariant _P2Shell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != widget.store) {
      oldWidget.store.removeListener(_onScheduleChanged);
      widget.store.addListener(_onScheduleChanged);
    }
    _scheduleDateRefresh();
  }

  void _scheduleDateRefresh() {
    final snapshot = widget.store.snapshot;
    if (snapshot == null) return;
    if (identical(snapshot, _scheduledSnapshot) &&
        identical(widget.now, _scheduledClock) &&
        _dateRefresh?.isActive == true) {
      return;
    }
    _dateRefresh?.cancel();
    _scheduledSnapshot = snapshot;
    _scheduledClock = widget.now;
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle != null && lifecycle != AppLifecycleState.resumed) return;
    final now = widget.now();
    final nextBoundary = p2NextHomeChange(
      OccurrenceResolver(widget.store.snapshot!).allOccurrences(),
      now,
    );
    _dateRefresh = Timer(
      nextBoundary.difference(now) + const Duration(milliseconds: 10),
      () {
        if (!mounted) return;
        setState(() => _homeEpoch++);
        unawaited(widget.store.refreshQuote());
        _scheduleDateRefresh();
      },
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final entry = _leftApp;
      _leftApp = false;
      unawaited(widget.store.refreshQuote(appEntry: entry));
      setState(() => _homeEpoch++);
      _dateRefresh?.cancel();
      _scheduleDateRefresh();
      unawaited(widget.store.refreshReminders());
    } else {
      if (state != AppLifecycleState.inactive ||
          _voice.phase != AiVoicePhase.preparing) {
        unawaited(_voice.cancel());
      }
      if (state == AppLifecycleState.paused ||
          state == AppLifecycleState.hidden) {
        _leftApp = true;
      }
      _dateRefresh?.cancel();
    }
  }

  @override
  void dispose() {
    _voice.dispose();
    widget.store.removeListener(_onScheduleChanged);
    _dateRefresh?.cancel();
    _pageProgress.dispose();
    _selectedTab.dispose();
    _dock.dispose();
    _formSheet.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  int _initialWeek() {
    final now = widget.now();
    final term = widget.store.snapshot!.term!;
    final today = CalendarDate(now.year, now.month, now.day);
    // After the semester, open on its last week rather than jumping to week 1.
    return term.weekOf(today) ??
        (today.daysSince(term.firstMonday) > 0 ? term.totalWeeks : 1);
  }

  void _select(int index) => _pager.currentState?.goTo(index);

  void _settlePage(int index) {
    if (index == _selected) return;
    widget.store.haptics.selection(
      enabled: widget.store.preferences.hapticFeedback,
    );
    // R12f: only the dock reads _selected. A plain setState bumps _pageEpoch
    // and re-built all four cached pages on the frame a swipe settles
    // (probe: 1383 element rebuilds on that one frame = the tab-switch hitch).
    // R13: not even a shell rebuild; only the dock listens.
    _selectedTab.value = index;
    widget.onTabChanged(index);
    _dock.settle(0); // a new tab always starts in the expanded A state
    // R12f: only drop a real focus (a text field). Unfocusing the scope
    // itself notified the root focus scope and rebuilt ~1380 elements on a
    // plain tab switch (probe).
    final focus = FocusManager.instance.primaryFocus;
    if (focus != null && focus is! FocusScopeNode) focus.unfocus();
  }

  bool _canStepDay(int delta) {
    final total = widget.store.snapshot?.term?.totalWeeks ?? 1;
    final d = _viewDay + delta;
    if (d < 1) return _week > 1;
    if (d > 7) return _week < total;
    return true;
  }

  void _stepDay(int delta) {
    if (!_canStepDay(delta)) return;
    final d = _viewDay + delta;
    if (d < 1 || d > 7) {
      _showWeek(_week + delta);
      setState(() => _viewDay = d < 1 ? 7 : 1);
      return;
    }
    P2HapticScope.selection(context);
    setState(() => _viewDay = d);
  }

  void _changeWeek(int delta) {
    _showWeek(_week + delta);
  }

  ValueChanged<double> _rememberOffset(int index) => (value) {
    _scrollOffsets[index] = value;
  };

  void _showWeek(int week) {
    final total = widget.store.snapshot!.term!.totalWeeks;
    final nextWeek = week.clamp(1, total);
    if (nextWeek == _week) return;
    widget.store.haptics.selection(
      enabled: widget.store.preferences.hapticFeedback,
    );
    setState(() {
      _weekDirection = (nextWeek - _week).sign;
      _week = nextWeek;
    });
  }

  Future<void> _pickWeek() async {
    if (_weekPickerOpen || _weekAnchor.currentContext == null) return;
    final box = _weekAnchor.currentContext!.findRenderObject()! as RenderBox;
    final anchor = box.localToGlobal(Offset.zero) & box.size;
    final term = widget.store.snapshot!.term!;
    final now = widget.now();
    _weekPickerOpen = true;
    try {
      final selected = await showP2WeekPicker(
        context: context,
        anchor: anchor,
        term: term,
        viewedWeek: _week,
        currentWeek: term.weekOf(CalendarDate(now.year, now.month, now.day)),
      );
      if (mounted && selected != null) _showWeek(selected);
    } finally {
      _weekPickerOpen = false;
    }
  }

  Future<void> _openEditor(Widget page, {bool sheet = false}) async {
    if (sheet && _formSheet.isActive) return;
    ScaffoldMessenger.of(context).removeCurrentSnackBar();
    final bool? updated;
    if (sheet) {
      updated = await showP2FormSheet<bool>(
        context: context,
        background: _formSheet,
        label: page is P2MakeupPage ? '添加单次补课' : '添加课程安排',
        builder: (_) => page,
      );
    } else {
      final route = MaterialPageRoute<bool>(builder: (_) => page);
      updated = await Navigator.of(context).push<bool>(route);
      await route.completed;
    }
    if (updated == true && mounted) showP2Saved(context, widget.store);
  }

  void _addMeeting(int weekday, String slotId) {
    _openEditor(
      P2MeetingPage(
        store: widget.store,
        prefillWeekday: weekday,
        prefillSlotId: slotId,
      ),
      sheet: true,
    );
  }

  /// R13: tap on a cancelled placeholder brings the class back for that day;
  /// the snackbar offers to cancel it again.
  Future<void> _restoreCancelled(ResolvedOccurrence o) async {
    final store = widget.store;
    final before = store.snapshot?.effectiveChanges[o.originId];
    if (before == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final bottom = MediaQuery.paddingOf(context).bottom;
    try {
      // The class held this slot before; an overlap it brings back is shown
      // side by side with a red edge, like the editor, not refused.
      await store.apply(
        (current) => ScheduleEditing.applyEditorDraft(
          current,
          courses: current.courses,
          rules: current.rules,
          changes: [
            for (final c in current.changes)
              if (c.originId != o.originId) c,
          ],
        ),
      );
    } catch (error) {
      if (mounted) showP2Error(context, error);
      return;
    }
    store.announceSaved(
      message: '已恢复这一次课程',
      originId: o.originId,
      undo: () async {
        await store.apply(
          (current) =>
              ScheduleEditing.putChange(current, before, allowConflicts: true),
        );
        store.announceSaved(message: '已撤销');
      },
    );
    showP2SavedWithMessenger(
      messenger,
      store.saveMessage,
      bottom,
      undo: store.saveUndo,
    );
  }

  Widget _card(
    ResolvedOccurrence occurrence,
    String tag, {
    bool grid = false,
    bool featured = false,
    bool timeline = false,
    bool highlighted = true,
    List<ResolvedOccurrence> group = const [],
    bool day = false,
  }) => P2OccurrenceCard(
    key: Key('p2-card-$tag'),
    store: widget.store,
    occurrence: occurrence,
    group: group,
    day: day,
    heroTag: tag,
    grid: grid,
    featured: featured,
    embedded: featured,
    timeline: timeline,
    highlighted: highlighted,
  );

  @override
  Widget build(BuildContext context) {
    final schedule = widget.store.snapshot!;

    return P2FormSheetHost(
      controller: _formSheet,
      onMotion: P2GlassScope.read(context)?.pauseForMotion,
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        body: Stack(
          fit: StackFit.expand,
          children: [
            // R12: custom wallpaper when enabled, else the palette gradient.
            const Positioned.fill(child: P2AppBackground()),
            PageStorage(
              bucket: _storage,
              child: NotificationListener<ScrollNotification>(
                onNotification: (n) {
                  _dock.reduced = MediaQuery.disableAnimationsOf(context);
                  return _dock.handle(n);
                },
                child: P2PrimaryPager(
                  key: _pager,
                  initialIndex: widget.initialTab,
                  progress: _pageProgress,
                  sceneRevision: (
                    schedule,
                    widget.store.preferences,
                    _week,
                    (
                      widget.now().year,
                      widget.now().month,
                      widget.now().day,
                      widget.now().hour,
                      widget.now().minute,
                    ),
                    _homeEpoch,
                    _pageEpoch,
                    widget.store.reminderStatus,
                    widget.store.reminderError,
                    widget.store.preferencesError,
                    widget.store.quoteError,
                    widget.store.saving,
                    widget.store.savingPreferences,
                    widget.store.timetables,
                  ),
                  onSettled: _settlePage,
                  itemBuilder: (context, index) => P2PrimaryPage(
                    key: ValueKey('primary-$index'),
                    index: index,
                    title: const ['接下来', '周课表', '课表集', '设置'][index],
                    initialOffset: _scrollOffsets[index] ?? 0,
                    onOffset: _rememberOffset(index),
                    child: switch (index) {
                      0 => _home(schedule),
                      1 => _weekContent(schedule),
                      2 => R11TablesContent(
                        store: widget.store,
                        openPage: _openEditor,
                        now: widget.now,
                        onOpenWeek: () => _select(1),
                      ),
                      _ => R11SettingsContent(
                        store: widget.store,
                        openPage: _openEditor,
                        currentWeek: schedule.term!.weekOf(
                          CalendarDate(
                            widget.now().year,
                            widget.now().month,
                            widget.now().day,
                          ),
                        ),
                      ),
                    },
                  ),
                ),
              ),
            ),
            // Own layers: dock/orb animate every scroll and page frame; keep
            // those repaints from dirtying the page content (perf audit #5).
            Positioned.fill(
              child: RepaintBoundary(
                child: ValueListenableBuilder<int>(
                  valueListenable: _selectedTab,
                  builder: (context, selected, _) => R11AdaptiveDock(
                    selected: selected,
                    onSelect: _select,
                    dock: _dock,
                    pageProgress: _pageProgress,
                  ),
                ),
              ),
            ),
            // R13: keyed so hiding the orb while the assistant is open does
            // not shift the voice overlay into the orb's slot (it used to be
            // torn down and re-inflated on every open/close).
            if (!_aiOpen)
              Positioned.fill(
                key: const ValueKey('shell-ai-orb'),
                child: RepaintBoundary(
                  child: AiOrb(
                    dock: widget.store.preferences.orbDocked ? _dock : null,
                    ai: widget.store.ai,
                    onOpen: _openAi,
                    onVoiceStart: () => unawaited(_startVoice()),
                    onVoiceMove: _voice.move,
                    onVoiceEnd: () => unawaited(_voice.release()),
                    onVoiceCancel: () => unawaited(_voice.cancel()),
                    onDragStart: () => widget.store.haptics.selection(
                      enabled: widget.store.preferences.hapticFeedback,
                    ),
                  ),
                ),
              ),
            Positioned.fill(
              key: const ValueKey('shell-ai-voice'),
              child: AiVoiceOverlay(
                voice: _voice,
                onOpen: () => unawaited(_openAi()),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _home(ScheduleSnapshot schedule) {
    final now = widget.now();
    final today = CalendarDate(now.year, now.month, now.day);
    final resolver = OccurrenceResolver(schedule);
    final state = resolver.at(now);
    final todayCourses = resolver.forDate(today);
    final remainingToday = todayCourses
        .where((item) => p2TodayStatus(item, now) != P2TodayStatus.ended)
        .toList();
    final ended = todayCourses
        .where((item) => p2TodayStatus(item, now) == P2TodayStatus.ended)
        .toList();
    final currentWeek = schedule.term!.weekOf(today);
    final featuredOrNull = p2FeaturedWithin36Hours(state, now);
    final todayComplete =
        state.current == null &&
        todayCourses.isNotEmpty &&
        remainingToday.isEmpty;
    // A day with no class at all is a rest day: say so warmly and keep the
    // next class as a quiet hint, never a loud countdown card (R11 feedback).
    final restDay = state.current == null && todayCourses.isEmpty;
    final nextDay = state.next?.actualDate;
    final upcoming = restDay || todayComplete
        ? (nextDay == null ? <ResolvedOccurrence>[] : resolver.forDate(nextDay))
        : remainingToday;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          key: const Key('p2-home-date'),
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: P2PrimaryLargeTitle(
                child: Text(
                  '接下来',
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontSize: 32,
                    height: 1.15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Align(
                alignment: Alignment.centerRight,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary.withValues(alpha: .1),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Text(
                    currentWeek == null ? '学期之外' : '第 $currentWeek 教学周',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          '${today.month} 月 ${today.day} 日 · ${p2Weekdays[today.weekday - 1]} · ${todayCourses.isEmpty ? (widget.store.holidayOn(today)?.name ?? '今天没有课') : '今天 ${todayCourses.length} 节课'}',
          style: TextStyle(
            fontSize: 12,
            height: 1.7,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        if (widget.store.timetables.length > 1)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              widget.store.activeTimetableName,
              style: theme.textTheme.bodySmall,
            ),
          ),
        if (widget.store.preferences.remindersEnabled &&
            widget.store.reminderStatus?.checkNeeded == true)
          P4ReminderCheckBanner(
            onOpen: () => _openEditor(P4ReminderCheckPage(store: widget.store)),
          ),
        const SizedBox(height: 20),
        if (restDay || todayComplete)
          R11RestDayCard(
            key: Key(todayComplete ? 'home-day-complete' : 'home-rest-day'),
            today: today,
            finishedToday: todayComplete,
            holiday: widget.store.holidayOn(today),
            termStart: schedule.term?.firstMonday,
            termEnd: schedule.term
                ?.mondayOfWeek(schedule.term!.totalWeeks)
                .addDays(6),
            next: state.next,
            empty: schedule.rules.isEmpty && schedule.additions.isEmpty,
            onAdd: () => _select(1),
            onOpenNext: state.next == null ? null : () => _select(1),
          )
        else ...[
          // Reached only with a class still ahead today (or in progress).
          for (final featured in [featuredOrNull!])
            DecoratedBox(
              decoration: BoxDecoration(
                color: P2CourseColors(
                  featured.colorValue,
                  theme.brightness,
                ).background,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(17, 15, 17, 0),
                    child: Wrap(
                      spacing: 12,
                      runSpacing: 5,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          state.current != null ? '正在上课' : '下一节课程',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: P2CourseColors(
                              featured.colorValue,
                              theme.brightness,
                            ).ink,
                          ),
                        ),
                        RepaintBoundary(
                          child: P2CourseCountdown(
                            key: ValueKey(
                              'countdown-${featured.originId}-${state.current != null}',
                            ),
                            item: featured,
                            now: widget.now,
                            current: state.current != null,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _card(
                    featured,
                    'featured-${featured.originId}',
                    featured: true,
                  ),
                  if (state.current == null && featured.actualDate != today)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(17, 0, 17, 14),
                      child: Text(
                        '${featured.actualDate.iso} · ${formatClock(featured.startMinute)}–${formatClock(featured.endMinute)}',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                ],
              ),
            ),
        ],
        const SizedBox(height: 17),
        if (widget.store.preferences.quotesEnabled &&
            widget.store.currentQuote != null)
          P2QuoteHeader(store: widget.store, onOpen: _openQuote)
        else
          Text(
            '今天，心里有数',
            style: theme.textTheme.titleLarge?.copyWith(
              fontSize: 20,
              fontWeight: FontWeight.w500,
            ),
          ),
        if (upcoming.isNotEmpty || (!restDay && !todayComplete)) ...[
          const SizedBox(height: 26),
          _sectionTitle(
            restDay || todayComplete ? '下个上课日' : '今天的安排',
            restDay || todayComplete
                ? '${r11RelativeDay(today, nextDay!)} · ${upcoming.length} 节'
                : '${upcoming.length} 节',
          ),
          const SizedBox(height: 12),
          if (upcoming.isEmpty)
            const _EmptyNotice('今天的课都结束了')
          else
            _todayList(upcoming, now, state.current?.originId),
        ],
        const SizedBox(height: 22),
        if (!widget.store.preferences.reminderPrompted &&
            (schedule.rules.isNotEmpty || schedule.additions.isNotEmpty)) ...[
          P2FormSection(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '让课程提醒，跟上你的课表',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                const Text(
                  '可选开启课前、下课和下一节提示。所有提醒在本机安排。',
                  style: TextStyle(fontSize: 12),
                ),
                Wrap(
                  spacing: 8,
                  children: [
                    TextButton(
                      key: const Key('reminder-invite-open'),
                      onPressed: () =>
                          _openEditor(P4ReminderPage(store: widget.store)),
                      child: const Text('设置提醒'),
                    ),
                    TextButton(
                      key: const Key('reminder-invite-dismiss'),
                      onPressed: widget.store.savingPreferences
                          ? null
                          : () async {
                              try {
                                await widget.store.savePreferences(
                                  widget.store.preferences.copyWith(
                                    reminderPrompted: true,
                                  ),
                                );
                              } catch (error) {
                                if (mounted) showP2Error(context, error);
                              }
                            },
                      child: const Text('暂不'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 17),
        ],
        if (ended.isNotEmpty) ...[
          const SizedBox(height: 24),
          _sectionTitle('已结束', '${ended.length} 节'),
          const SizedBox(height: 12),
          _todayList(ended, now, state.current?.originId),
        ],
      ],
    );
  }

  Widget _todayList(
    List<ResolvedOccurrence> courses,
    DateTime now,
    String? currentId,
  ) {
    final theme = Theme.of(context);
    return Column(
      children: [
        for (final (i, item) in courses.indexed) ...[
          P2EntryStagger(
            key: ValueKey('stagger-${item.originId}'),
            index: i,
            child: _TodayCourseStatus(
              status: p2TodayStatus(item, now),
              courseColor: P2CourseColors(
                item.colorValue,
                theme.brightness,
              ).accent,
              child: Container(
                margin: EdgeInsets.only(bottom: item == courses.last ? 0 : 8),
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: P2CourseColors(
                    item.colorValue,
                    theme.brightness,
                  ).background,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: DefaultTextStyle.merge(
                  style: TextStyle(
                    color: P2CourseColors(
                      item.colorValue,
                      theme.brightness,
                    ).ink,
                  ),
                  child: Row(
                    key: Key('p2-timeline-${item.originId}'),
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 62,
                        child: Padding(
                          padding: const EdgeInsets.only(top: 17, left: 14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                formatClock(item.startMinute),
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                formatClock(item.endMinute),
                                style: TextStyle(
                                  fontSize: 11,
                                  color: P2CourseColors(
                                    item.colorValue,
                                    theme.brightness,
                                  ).muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      Expanded(
                        child: _card(
                          item,
                          'today-${item.originId}',
                          timeline: true,
                          highlighted: currentId == item.originId,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _weekContent(ScheduleSnapshot schedule) {
    final term = schedule.term!;
    final now = widget.now();
    final today = CalendarDate(now.year, now.month, now.day);
    final currentWeek = term.weekOf(today);
    final isCurrent = _week == currentWeek;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        P2PageIntro(
          key: const Key('p2-week-heading'),
          eyebrow: '',
          title: '周课表',
          primary: true,
          description: widget.store.timetables.length > 1
              ? widget.store.activeTimetableName
              : '',
        ),
        const SizedBox(height: 18),
        BackdropGroup(
          backdropKey: _weekBackdrop,
          child: Row(
            children: [
              P2GlassIconButton(
                key: const Key('p2-prev-week'),
                tooltip: '上一教学周',
                icon: Icons.chevron_left_rounded,
                onPressed: _week > 1 ? () => _changeWeek(-1) : null,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: P2LiquidGlass(
                  key: _weekAnchor,
                  semanticsKey: Key(
                    isCurrent ? 'p2-current-week' : 'p2-viewed-week',
                  ),
                  onTap: _pickWeek,
                  semanticsLabel:
                      '${isCurrent ? '本周' : '正在查看'}，第 $_week 教学周，共 ${term.totalWeeks} 周，始于 ${term.mondayOfWeek(_week).iso}',
                  radius: 24,
                  sigma: 8,
                  child: GestureDetector(
                    key: const Key('p2-week-picker-button'),
                    behavior: HitTestBehavior.opaque,
                    excludeFromSemantics: true,
                    onTap: _pickWeek,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 8,
                      ),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          minHeight: 40,
                          minWidth: double.infinity,
                        ),
                        child: P2ContentTransition(
                          identity: _week,
                          direction: _weekDirection,
                          child: Semantics(
                            container: true,
                            excludeSemantics: true,
                            label:
                                '${isCurrent ? '本周' : '正在查看'}，第 $_week 教学周，共 ${term.totalWeeks} 周，始于 ${term.mondayOfWeek(_week).iso}',
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Wrap(
                                  alignment: WrapAlignment.center,
                                  spacing: 7,
                                  runSpacing: 3,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      '第 $_week / ${term.totalWeeks} 教学周',
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    Text(
                                      isCurrent ? '本周' : '查看中',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .primary,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${term.mondayOfWeek(_week).month}/${term.mondayOfWeek(_week).day} – ${term.mondayOfWeek(_week).addDays(6).month}/${term.mondayOfWeek(_week).addDays(6).day}',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(fontSize: 11),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              P2GlassIconButton(
                key: const Key('p2-next-week'),
                tooltip: '下一教学周',
                icon: Icons.chevron_right_rounded,
                onPressed: _week < term.totalWeeks
                    ? () => _changeWeek(1)
                    : null,
              ),
            ],
          ),
        ),
        P2Reveal(
          key: const Key('p2-week-return-region'),
          open: currentWeek != null && !isCurrent,
          child: Center(
            child: TextButton.icon(
              key: const Key('p2-return-current-week'),
              onPressed: currentWeek == null
                  ? null
                  : () => _showWeek(currentWeek),
              icon: const Icon(Icons.today_rounded, size: 16),
              label: Text('当前第 $currentWeek 周 · 回到本周'),
            ),
          ),
        ),
        if (currentWeek == null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Center(
              child: Text(
                '当前不在教学学期',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ),
        const SizedBox(height: 12),
        Row(
          children: [
            for (var d = 1; d <= 7; d++)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: _dayView && d == _viewDay,
                  excludeSemantics: true,
                  label:
                      '${p2Weekdays[d - 1]} ${term.mondayOfWeek(_week).addDays(d - 1).day} 日',
                  child: InkWell(
                    key: Key('r11-day-strip-$d'),
                    borderRadius: BorderRadius.circular(14),
                    onTap: () {
                      P2HapticScope.selection(context);
                      setState(() {
                        _viewDay = d;
                        _dayView = true;
                      });
                    },
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      decoration: BoxDecoration(
                        color: _dayView && d == _viewDay
                            ? P2Palette.of(context).surface
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: _dayView && d == _viewDay
                              ? P2Palette.of(context).line
                              : Colors.transparent,
                        ),
                      ),
                      child: Column(
                        children: [
                          Text(
                            p2Weekdays[d - 1],
                            style: TextStyle(
                              fontSize: 11.5,
                              color: P2Palette.of(context).muted,
                            ),
                          ),
                          Text(
                            '${term.mondayOfWeek(_week).addDays(d - 1).day}',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color:
                                  term.mondayOfWeek(_week).addDays(d - 1) ==
                                      today
                                  ? P2Palette.of(context).navSelected
                                  : P2Palette.of(context).ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: SegmentedButton<bool>(
                key: const Key('p2-week-view-mode'),
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: true, label: Text('单日时间轴')),
                  ButtonSegment(value: false, label: Text('整周概览')),
                ],
                selected: {_dayView},
                onSelectionChanged: (v) {
                  P2HapticScope.selection(context);
                  setState(() => _dayView = v.single);
                },
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              key: const Key('p2-open-day-editor'),
              tooltip: '排课编辑',
              onPressed: () => _openEditor(
                R11DayEditorPage(
                  store: widget.store,
                  now: widget.now,
                  initialWeek: _week,
                  initialWeekday: _viewDay,
                ),
              ),
              icon: const Icon(Icons.edit_calendar_outlined),
            ),
          ],
        ),
        const SizedBox(height: 14),
        // R12c: switching 单日/整周 or the viewed weekday fades through
        // (M3 FadeThrough, hand-written: the `animations` 3.x package pulls
        // material_ui whose ink_sparkle shader asset collides in tests).
        AnimatedSwitcher(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 340),
          layoutBuilder: (current, previous) => Stack(
            alignment: Alignment.topCenter,
            children: [...previous, ?current],
          ),
          transitionBuilder: p2FadeThrough,
          child: KeyedSubtree(
            key: ValueKey(_dayView ? 'day-$_viewDay' : 'week'),
            child: _dayView
                ? P2WeekMotion(
                    week: _week,
                    direction: _weekDirection,
                    child: R12DaySwipe(
                      onStep: _stepDay,
                      canStep: _canStepDay,
                      child: R11DayTimeline(
                        key: Key('r11-day-$_week-$_viewDay'),
                        date: term.mondayOfWeek(_week).addDays(_viewDay - 1),
                        items: OccurrenceResolver(schedule).forDate(
                          term.mondayOfWeek(_week).addDays(_viewDay - 1),
                        ),
                        cardBuilder: (item, tag) => _card(item, tag, day: true),
                        groupCardBuilder: (group, tag) =>
                            _card(group.first, tag, day: true, group: group),
                        cancelled: OccurrenceResolver(schedule).cancelledOn(
                          term.mondayOfWeek(_week).addDays(_viewDay - 1),
                        ),
                        onRestore: _restoreCancelled,
                        iconKeyOf: (id) => schedule.courses
                            .where((c) => c.id == id)
                            .firstOrNull
                            ?.iconKey,
                        onEdit: () => _openEditor(
                          R11DayEditorPage(
                            store: widget.store,
                            now: widget.now,
                            initialWeek: _week,
                            initialWeekday: _viewDay,
                          ),
                        ),
                      ),
                    ),
                  )
                : P2WeekMotion(
                    week: _week,
                    direction: _weekDirection,
                    child: P2WeekGrid(
                      key: Key('p2-week-grid-$_week'),
                      schedule: schedule,
                      week: _week,
                      today: today,
                      onEmptyCell: _addMeeting,
                      cardBuilder: (item, tag) =>
                          _card(item, tag, grid: tag.startsWith('grid-')),
                      groupCardBuilder: (group, tag) => _card(
                        group.first,
                        tag,
                        grid: tag.startsWith('grid-'),
                        group: group,
                      ),
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 14),
        OutlinedButton.icon(
          key: const Key('p2-add-makeup'),
          onPressed: schedule.courses.isEmpty
              ? null
              : () => _openEditor(
                  P2MakeupPage(
                    store: widget.store,
                    initialDate: term.mondayOfWeek(_week),
                  ),
                  sheet: true,
                ),
          icon: const Icon(Icons.add_circle_outline_rounded),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(double.infinity, 48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          label: const Text('添加单次补课'),
        ),
      ],
    );
  }

  Widget _sectionTitle(String title, String trailing) => Row(
    children: [
      Expanded(
        child: Text(
          title,
          style: Theme.of(context).textTheme.titleLarge
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
      ),
      const SizedBox(width: 8),
      Text(trailing, style: TextStyle(color: P2Palette.of(context).primary)),
    ],
  );
}

class _TodayCourseStatus extends StatelessWidget {
  const _TodayCourseStatus({
    required this.status,
    required this.courseColor,
    required this.child,
  });
  final P2TodayStatus status;
  final Color courseColor;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final ended = status == P2TodayStatus.ended;
    final active = status == P2TodayStatus.current;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : P2Motion.settle;
    final scale = ended ? .97 : 1.0;
    final content = Align(
      heightFactor: scale,
      child: AnimatedScale(
        scale: scale,
        duration: duration,
        curve: P2Motion.glide,
        alignment: Alignment.topCenter,
        child: AnimatedOpacity(
          duration: duration,
          opacity: ended ? .72 : 1,
          child: AnimatedContainer(
            duration: duration,
            margin: const EdgeInsets.only(bottom: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (active)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 7, 14, 5),
                    child: Text(
                      active ? '上课中' : '已结束',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                        color: active
                            ? courseColor
                            : P2Palette.of(context).muted,
                      ),
                    ),
                  ),
                child,
              ],
            ),
          ),
        ),
      ),
    );
    return duration == Duration.zero
        ? content
        : AnimatedSize(
            duration: duration,
            curve: P2Motion.glide,
            alignment: Alignment.topCenter,
            child: content,
          );
  }
}

class _EmptyNotice extends StatelessWidget {
  const _EmptyNotice(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: P2Palette.of(context).surface,
      borderRadius: BorderRadius.circular(18),
    ),
    child: Text(text),
  );
}
