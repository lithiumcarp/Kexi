import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'data/sqlite_schedule_repository.dart';
import 'domain/models.dart';
import 'domain/calendar.dart';
import 'domain/schedule_editing.dart';
import 'domain/timetable.dart';
import 'domain/occurrence_resolver.dart';
import 'local_preferences.dart';
import 'local_avatar.dart';
import 'p2_haptics.dart';
import 'local_reminders.dart';
import 'domain/reminder_plan.dart';
import 'domain/shiguang_quote.dart';
import 'data/shiguang_quotes_r12.dart';
import 'ai/ai_controller.dart';
import 'ai/ai_context.dart';
import 'ai/ai_schedule_gateway.dart';
import 'home_widgets/home_widget_bridge.dart';

class P2Store extends ChangeNotifier {
  final AiController ai = AiController();
  bool pendingCsvImport = false;
  final LocalAvatarStorage avatarStorage = LocalAvatarStorage();
  final P2Haptics haptics = P2Haptics();
  P2Store({
    Future<SqliteScheduleRepository> Function()? openRepository,
    LocalReminders? reminders,
    DateTime Function()? now,
  }) : _openRepository = openRepository ?? SqliteScheduleRepository.open,
       _now = now ?? DateTime.now,
       reminders = reminders ?? LocalReminders();

  final DateTime Function() _now;
  final QuoteRotation _quoteRotation = QuoteRotation(
    quotes: allShiguangQuotes,
    homeExcluded: shiguangHomeExcluded,
  );
  ShiguangQuote? get currentQuote =>
      _quoteRotation.quoteFor(preferences.quoteId);
  int get totalQuotes => allShiguangQuotes.length;
  List<ShiguangQuote> get unlockedQuotes {
    final ids = {
      ...preferences.quoteAppearances.keys.where(
        (id) => !preferences.quoteHistory.contains(id),
      ),
      ...preferences.quoteHistory,
    }.toList();
    final current = currentQuote;
    if (current != null) {
      ids.remove(current.id);
      ids.add(current.id);
    }
    return ids.reversed
        .map(_quoteRotation.quoteFor)
        .whereType<ShiguangQuote>()
        .toList();
  }

  ShiguangQuote? quoteFor(String? id) => _quoteRotation.quoteFor(id);
  int quoteAppearanceCount(String id) =>
      preferences.quoteAppearances[id] ??
      (preferences.quoteHistory.contains(id) || preferences.quoteId == id
          ? 1
          : 0);
  bool quoteCountIsEstimated(String id) =>
      preferences.quoteLegacyIds.contains(id) ||
      (!preferences.quoteAppearances.containsKey(id) &&
          quoteAppearanceCount(id) > 0);
  Object? quoteError;
  int get quoteManualRemaining => preferences.quoteManualRemaining(_now());
  bool _pendingQuoteRefresh = false, _pendingQuoteEntry = false;

  Future<void> refreshQuote({
    bool appEntry = false,
    bool manual = false,
  }) async {
    if (_disposed || _repository == null || preferencesError != null) return;
    if (savingPreferences) {
      if (!manual) {
        _pendingQuoteRefresh = true;
        _pendingQuoteEntry |= appEntry;
      }
      return;
    }
    final next = _quoteRotation.update(
      preferences,
      _now(),
      appEntry: appEntry,
      manual: manual,
    );
    if (next == null) return;
    try {
      await _writePreferences(next, syncReminders: false);
    } catch (error) {
      quoteError = error;
      if (!_disposed) notifyListeners();
      if (manual) rethrow;
    }
  }

  void _drainQuoteRefresh() {
    if (!_pendingQuoteRefresh || _disposed) return;
    final entry = _pendingQuoteEntry;
    _pendingQuoteRefresh = _pendingQuoteEntry = false;
    unawaited(refreshQuote(appEntry: entry));
  }

  final LocalReminders reminders;
  ReminderStatus? reminderStatus;
  Object? reminderError;
  Future<void>? _reminderSync;
  bool _reminderDirty = false;
  bool get syncingReminders => _reminderSync != null;
  Future<void>? _widgetSync;
  bool _widgetsDirty = false;
  Object? homeWidgetError;

  Future<void> refreshHomeWidgets() {
    if (_disposed ||
        _repository == null ||
        snapshot == null ||
        loadError != null ||
        preferencesError != null) {
      return Future<void>.value();
    }
    _widgetsDirty = true;
    if (_widgetSync != null) return _widgetSync!;
    final completion = Completer<void>();
    _widgetSync = completion.future;
    unawaited(() async {
      try {
        while (_widgetsDirty && !_disposed) {
          _widgetsDirty = false;
          try {
            await HomeWidgetBridge.sync(
              repository: _repository!,
              activeTimetableId: activeTimetableId,
              preferences: preferences,
              now: _now(),
            );
            homeWidgetError = null;
          } catch (error) {
            homeWidgetError = error;
          }
        }
      } finally {
        _widgetSync = null;
        completion.complete();
      }
    }());
    return completion.future;
  }

  /// SQLite commits remain successful if Android scheduling fails. The native
  /// source guard blocks stale plans until a later successful synchronization.
  Future<void> refreshReminders() {
    if (_disposed ||
        snapshot == null ||
        preferencesError != null ||
        loadError != null) {
      return Future.value();
    }
    _reminderDirty = true;
    unawaited(refreshHomeWidgets());
    final running = _reminderSync;
    if (running != null) return running;
    final completion = Completer<void>();
    _reminderSync = completion.future;
    unawaited(_drainReminders(completion));
    return completion.future;
  }

  Future<void> _drainReminders(Completer<void> completion) async {
    try {
      while (_reminderDirty && !_disposed) {
        _reminderDirty = false;
        try {
          final plan = ReminderPlan.fromSchedule(
            snapshot!,
            preferences,
            timetableId: activeTimetableId,
          );
          final status = await reminders.replace(plan);
          if (!_disposed) {
            reminderStatus = status;
            reminderError = status.error;
          }
        } catch (error) {
          if (!_disposed) reminderError = error;
          // Retry only if a newer committed source arrived during this attempt.
        }
      }
    } finally {
      // Exit and clear the running request in the same synchronous continuation.
      _reminderSync = null;
      completion.complete();
      if (!_disposed) notifyListeners();
    }
  }

  final Future<SqliteScheduleRepository> Function() _openRepository;
  SqliteScheduleRepository? _repository;
  ScheduleSnapshot? snapshot;
  List<TimetableInfo> timetables = const [];
  String activeTimetableId = 'default';
  String get activeTimetableName =>
      timetables.where((t) => t.id == activeTimetableId).firstOrNull?.name ??
      '我的课表';
  void _publish(TimetableState state) {
    snapshot = state.snapshot;
    timetables = List.unmodifiable(state.timetables);
    activeTimetableId = state.activeId;
    loadError = null;
  }

  Object? loadError;
  bool saving = false;
  LocalPreferences preferences = const LocalPreferences();
  Object? preferencesError;
  bool savingPreferences = false;
  int saveSequence = 0;
  String saveMessage = '已保存';
  String? _savedCourse;
  String? _savedRule;
  String? _savedOrigin;
  DateTime? _savedAt;

  /// Transient UI feedback only; never persisted as schedule data.
  /// Optional undo for the latest save toast (R12 audit #10).
  Future<void> Function()? saveUndo;

  void announceSaved({
    String message = '已保存',
    String? courseId,
    String? ruleId,
    String? originId,
    Future<void> Function()? undo,
  }) {
    if (_disposed) return;
    saveUndo = undo;
    haptics.confirmed(enabled: preferences.hapticFeedback);
    saveSequence++;
    _savedAt = DateTime.now();
    saveMessage = message;
    _savedCourse = courseId;
    _savedRule = ruleId;
    _savedOrigin = originId;
    notifyListeners();
  }

  bool feedbackMatches(ResolvedOccurrence item) =>
      _savedAt != null &&
      DateTime.now().difference(_savedAt!) < const Duration(seconds: 3) &&
      ((_savedOrigin != null && item.originId == _savedOrigin) ||
          (_savedRule != null && item.ruleId == _savedRule) ||
          (_savedCourse != null && item.courseId == _savedCourse));
  bool _disposed = false;
  final Random _random = Random.secure();

  Future<void> load() async {
    if (saving) return;
    SqliteScheduleRepository? opened;
    try {
      final repository = _repository ?? await _openRepository();
      if (_repository == null) opened = repository;
      final loaded = await repository.loadState();
      try {
        preferences = await repository.loadPreferences();
        preferencesError = null;
      } catch (error) {
        // Keep the timetable usable; never overwrite unreadable profile data.
        preferencesError = error;
      }
      if (_disposed) {
        await repository.close();
        return;
      }
      _repository = repository;
      loadError = null;
      await refreshQuote(appEntry: true);
      if (_disposed) return;
      // Keep cold-start content behind the loader until its persisted quote is
      // ready, rather than briefly presenting yesterday's or last entry's text.
      _publish(loaded);
      ai.scheduleGateway = AiScheduleGateway(
        repository: repository,
        context: () => AiScheduleContext(
          snapshot!,
          activeTimetableId,
          activeTimetableName,
        ),
        onCommitted: () async {
          final refreshed = await repository.loadState();
          if (_disposed) return;
          _publish(refreshed);
          notifyListeners();
          await refreshReminders();
        },
      );
      notifyListeners();
      await refreshReminders();
    } catch (error) {
      if (opened != null) await opened.close();
      if (_disposed) return;
      loadError = error;
      notifyListeners();
    }
  }

  Future<void> apply(
    ScheduleSnapshot Function(ScheduleSnapshot) transform,
  ) async {
    final repository = _repository;
    final current = snapshot;
    if (repository == null || current == null || saving) {
      throw StateError('Schedule is not ready for editing');
    }
    saving = true;
    notifyListeners();
    var committed = false;
    try {
      final draft = transform(current);
      await repository.save(draft);
      committed = true;
      _publish(await repository.loadState());
      await refreshReminders();
    } catch (error) {
      if (committed) loadError = error;
      rethrow;
    } finally {
      saving = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> _changeTimetables(
    Future<TimetableState> Function(SqliteScheduleRepository) operation,
  ) async {
    final repository = _repository;
    if (repository == null || snapshot == null || saving || loadError != null) {
      throw StateError('课表暂不可用，请稍后重试');
    }
    saving = true;
    notifyListeners();
    try {
      final state = await operation(repository);
      _publish(state);
      pendingCsvImport = false;
      _savedCourse = _savedRule = _savedOrigin = null;
      _savedAt = null;
      await refreshReminders();
    } finally {
      saving = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> createTimetable(String name, {bool copyCurrent = false}) =>
      _changeTimetables(
        (repo) => repo.createTimetable(
          newId('table'),
          name,
          copyCurrent: copyCurrent,
        ),
      );
  Future<void> switchTimetable(String id) =>
      _changeTimetables((repo) => repo.switchTimetable(id));
  Future<void> renameTimetable(String id, String name) =>
      _changeTimetables((repo) => repo.renameTimetable(id, name));
  Future<void> deleteTimetable(String id) =>
      _changeTimetables((repo) => repo.deleteTimetable(id));

  SqliteScheduleRepository get _importRepository {
    final repository = _repository;
    if (repository == null || _disposed) {
      throw StateError('导入资料暂不可用，请先读取课表。');
    }
    return repository;
  }

  Future<TimetableState> _saveImport(
    Future<TimetableState> Function(SqliteScheduleRepository) operation,
  ) async {
    final repository = _importRepository;
    if (snapshot == null || saving || loadError != null) {
      throw StateError('课表暂不可用，请稍后重试');
    }
    saving = true;
    notifyListeners();
    try {
      final state = await operation(repository);
      if (!_disposed) {
        _publish(state);
        pendingCsvImport = false;
        _savedCourse = _savedRule = _savedOrigin = null;
        _savedAt = null;
        await refreshReminders();
      }
      return state;
    } finally {
      saving = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<TimetableState> commitImport({
    required String id,
    required String targetId,
    required int expectedRevision,
    required ScheduleSnapshot draft,
    required String filename,
    String? newTimetableName,
    Map<String, dynamic> provenance = const {},
  }) => _saveImport(
    (repo) => repo.commitImport(
      id: id,
      targetId: targetId,
      expectedRevision: expectedRevision,
      draft: draft,
      filename: filename,
      newTimetableName: newTimetableName,
      provenance: provenance,
    ),
  );

  Future<List<Map<String, Object?>>> loadImportHistory(String timetableId) =>
      _importRepository.loadImportHistory(timetableId);

  Future<ScheduleSnapshot> readTimetable(String id) =>
      _importRepository.readTimetable(id);

  Future<Map<String, dynamic>> previewImportUndo(String id) =>
      _importRepository.previewImportUndo(id);

  Future<TimetableState> undoImport(
    String id, {
    required int expectedRevision,
  }) => _saveImport(
    (repo) => repo.undoImport(id, expectedRevision: expectedRevision),
  );

  Future<void> saveImportDraft(String id, Map<String, dynamic> value) =>
      _importRepository.saveImportDraft(id, value);
  Future<List<Map<String, dynamic>>> loadImportDrafts() =>
      _importRepository.loadImportDrafts();
  Future<void> deleteImportDraft(String id) =>
      _importRepository.deleteImportDraft(id);
  Future<void> saveImportRecipe(String id, Map<String, dynamic> value) =>
      _importRepository.saveImportRecipe(id, value);
  Future<Map<String, Map<String, dynamic>>> loadImportRecipes() =>
      _importRepository.loadImportRecipes();
  Future<void> clearImportSupport({bool history = false}) =>
      _importRepository.clearImportSupport(history: history);
  Future<int> importSupportBytes() => _importRepository.importSupportBytes();

  String newId(String prefix) {
    final time = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    final entropy = _random.nextInt(0x7fffffff).toRadixString(36);
    return '$prefix-$time-$entropy';
  }

  Future<void> savePreferences(LocalPreferences value) async {
    final next = _quoteRotation.update(value, _now()) ?? value;
    await _writePreferences(next);
  }

  Future<void> recordTipExposure(String tip, DateTime shownAt) =>
      _writePreferences(
        preferences.copyWith(
          tipExposures: {
            ...preferences.tipExposures,
            tip: shownAt.millisecondsSinceEpoch,
          },
        ),
        syncReminders: false,
      );

  Future<void> _writePreferences(
    LocalPreferences value, {
    bool syncReminders = true,
  }) async {
    final repository = _repository;
    if (repository == null || savingPreferences || preferencesError != null) {
      throw StateError('本地资料暂不可用，请先重试读取；原有资料已保留');
    }
    savingPreferences = true;
    notifyListeners();
    try {
      await repository.savePreferences(value);
      if (!_disposed) {
        preferences = value;
        quoteError = null;
      }
      if (syncReminders) await refreshReminders();
    } finally {
      savingPreferences = false;
      if (!_disposed) notifyListeners();
      _drainQuoteRefresh();
    }
  }

  Future<void> retryPreferences() async {
    final repository = _repository;
    if (repository == null || savingPreferences) return;
    savingPreferences = true;
    notifyListeners();
    try {
      final value = await repository.loadPreferences();
      if (!_disposed) {
        preferences = value;
        preferencesError = null;
        await refreshQuote();
        await refreshReminders();
      }
    } catch (error) {
      if (!_disposed) preferencesError = error;
    } finally {
      savingPreferences = false;
      if (!_disposed) notifyListeners();
      _drainQuoteRefresh();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    ai.dispose();
    haptics.dispose();
    unawaited(_repository?.close());
    super.dispose();
  }

  // ---- R11 holidays -------------------------------------------------------

  R11Holiday? holidayOn(CalendarDate date) {
    final iso = date.iso;
    for (final h in preferences.holidays) {
      if (!h.isMakeup && h.covers(iso)) return h;
    }
    return null;
  }

  R11Holiday? makeupOn(CalendarDate date) {
    final iso = date.iso;
    for (final h in preferences.holidays) {
      if (h.isMakeup && h.startIso == iso) return h;
    }
    return null;
  }

  /// 调休补课: copies the classes of [follow] onto [date] as one-off
  /// occurrences (same course, time, room), so every consumer shows them.
  Future<R11Holiday> addMakeup({
    required String name,
    required CalendarDate date,
    required CalendarDate follow,
  }) async {
    if (makeupOn(date) != null) throw StateError('这一天已经设置过调休补课');
    final added = <String>[];
    await apply((current) {
      final source = OccurrenceResolver(current).forDate(follow);
      final additions = [...current.additions];
      for (final o in source) {
        final id = newId('makeup');
        additions.add(
          AddedOccurrence(
            id: id,
            courseId: o.courseId,
            actualDate: date,
            startMinute: o.startMinute,
            endMinute: o.endMinute,
            teacherOverride: o.teacher,
            roomOverride: o.room,
          ),
        );
        added.add(id);
      }
      return ScheduleEditing.applyEditorDraft(
        current,
        courses: current.courses,
        rules: current.rules,
        changes: current.changes,
        additions: additions,
      );
    });
    final record = R11Holiday(
      id: newId('holiday'),
      name: name.trim().isEmpty ? '调休补课' : name.trim(),
      startIso: date.iso,
      endIso: date.iso,
      followIso: follow.iso,
      added: added,
    );
    await savePreferences(
      preferences.copyWith(holidays: [...preferences.holidays, record]),
    );
    return record;
  }

  /// Records a holiday and cancels every class that falls in it. The
  /// cancellations are ordinary schedule changes, so home, week, reminders,
  /// widgets and AI all see the same days off. Already-cancelled classes are
  /// left alone and not recorded, so removing the holiday never revives a
  /// class the user cancelled by hand.
  Future<R11Holiday> addHoliday({
    required String name,
    required CalendarDate start,
    required CalendarDate end,
  }) async {
    if (end.compareTo(start) < 0) throw StateError('结束日期不能早于开始日期');
    final cancelled = <String>[];
    await apply((current) {
      final resolver = OccurrenceResolver(current);
      final changes = [...current.changes];
      for (final o in resolver.between(start, end)) {
        final ruleId = o.ruleId;
        final original = o.originalDate;
        if (ruleId == null || original == null) continue; // one-off additions
        final latest = changes
            .where((c) => c.originId == o.originId)
            .fold<int>(0, (m, c) => c.revision > m ? c.revision : m);
        changes.removeWhere((c) => c.originId == o.originId);
        changes.add(
          OccurrenceChange.cancel(
            ruleId: ruleId,
            originalDate: original,
            revision: latest + 1,
          ),
        );
        cancelled.add(o.originId);
      }
      return ScheduleEditing.applyEditorDraft(
        current,
        courses: current.courses,
        rules: current.rules,
        changes: changes,
      );
    });
    final holiday = R11Holiday(
      id: newId('holiday'),
      name: name.trim().isEmpty ? '假期' : name.trim(),
      startIso: start.iso,
      endIso: end.iso,
      cancelled: cancelled,
    );
    await savePreferences(
      preferences.copyWith(holidays: [...preferences.holidays, holiday]),
    );
    return holiday;
  }

  /// Removes the record and restores only the classes it cancelled (and only
  /// while they are still in that cancelled state).
  Future<void> removeHoliday(String id) async {
    final holiday = preferences.holidays.where((h) => h.id == id).firstOrNull;
    if (holiday == null) return;
    final ids = holiday.cancelled.toSet();
    final addedIds = holiday.added.toSet();
    if (addedIds.isNotEmpty) {
      await apply(
        (current) => ScheduleEditing.applyEditorDraft(
          current,
          courses: current.courses,
          rules: current.rules,
          changes: current.changes,
          additions: current.additions
              .where((a) => !addedIds.contains(a.id))
              .toList(),
        ),
      );
    }
    if (ids.isNotEmpty) {
      await apply(
        (current) => ScheduleEditing.applyEditorDraft(
          current,
          courses: current.courses,
          rules: current.rules,
          changes: current.changes
              .where(
                (c) =>
                    !(ids.contains(c.originId) && c.kind == ChangeKind.cancel),
              )
              .toList(),
        ),
      );
    }
    await savePreferences(
      preferences.copyWith(
        holidays: preferences.holidays.where((h) => h.id != id).toList(),
      ),
    );
  }
}
