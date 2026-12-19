import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../data/sqlite_schedule_repository.dart';
import '../domain/models.dart';
import '../local_preferences.dart';
import '../p2_palette.dart';
import 'home_widget_plan.dart';

class HomeWidgetBridge {
  static const channel = MethodChannel('app.ruqiclass.carp/home-widgets');
  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  static Future<void> _tail = Future<void>.value();
  static WeakReference<SqliteScheduleRepository>? _lastRepository;
  static String? _lastSignature;
  static DateTime? _publishedFrom, _publishedUntil;

  /// Publish only snapshots sharing a global revision. Native verifies again.
  static Future<void> sync({
    required SqliteScheduleRepository repository,
    required String activeTimetableId,
    required LocalPreferences preferences,
    DateTime? now,
  }) {
    if (!supported) return Future<void>.value();
    // Only successful futures enter the shared chain. Each caller receives a
    // completer belonging to its own error zone, so one test/app request cannot
    // retain an unhandled failure until the next request's zone attaches.
    final completion = Completer<void>();
    _tail = _tail.then((_) async {
      try {
        await _publish(repository, preferences, now);
        completion.complete();
      } on MissingPluginException {
        _lastSignature = null;
        completion.complete();
      } catch (error, stack) {
        completion.completeError(error, stack);
      }
    });
    return completion.future;
  }

  static Future<void> _publish(
    SqliteScheduleRepository repository,
    LocalPreferences preferences,
    DateTime? now,
  ) async {
    // Desktop tests can report Android as their target platform. Probe before
    // reading SQLite or spawning the resolver isolate on those hosts.
    await channel.invokeMethod<Object?>('status');
    for (var attempt = 0; attempt < 3; attempt++) {
      final state = await repository.loadState();
      final clock = now ?? DateTime.now();
      final signature =
          '${state.snapshot.revision}|${state.activeId}|${preferences.appearance.name}|${preferences.backgroundSeed}|${clock.year}-${clock.month}-${clock.day}';
      if (identical(_lastRepository?.target, repository) &&
          signature == _lastSignature &&
          _publishedFrom != null &&
          _publishedUntil != null &&
          !clock.isBefore(_publishedFrom!) &&
          clock.isBefore(_publishedUntil!)) {
        return;
      }
      if (state.timetables.length > 64) {
        _lastSignature = null;
        await channel.invokeMethod<void>('invalidate');
        return;
      }
      final inputs = <_WidgetTableInput>[];
      var changed = false;
      final perTable = state.timetables.isEmpty
          ? 768
          : (8192 ~/ state.timetables.length).clamp(1, 768);
      for (final info in state.timetables) {
        final snapshot = info.id == state.activeId
            ? state.snapshot
            : await repository.readTimetable(info.id);
        if (snapshot.revision != state.snapshot.revision) {
          changed = true;
          break;
        }
        inputs.add(_WidgetTableInput(info.id, info.name, snapshot));
      }
      if (changed) continue;
      // Resolve and serialize the whole batch away from the Flutter UI isolate.
      final plan = await compute(
        _resolveWidgetTables,
        _WidgetResolution(inputs, clock, perTable),
      );
      final latest = await repository.loadState();
      if (changed ||
          latest.snapshot.revision != state.snapshot.revision ||
          latest.activeId != state.activeId) {
        continue;
      }
      await channel.invokeMethod<void>('publish', {
        'schema': 1,
        'revision': state.snapshot.revision,
        'generatedAt': clock.millisecondsSinceEpoch,
        'activeId': state.activeId,
        'appearance': preferences.appearance.name,
        'palettes': {
          for (final brightness in Brightness.values)
            brightness.name: _palette(preferences.backgroundSeed, brightness),
        },
        'tables': plan.tables,
      });
      _lastRepository = WeakReference(repository);
      _lastSignature = signature;
      _publishedFrom = clock;
      _publishedUntil = plan.validUntil;
      return;
    }
    _lastSignature = null;
    await channel.invokeMethod<void>('invalidate');
  }

  static Future<Map<String, dynamic>> status() async => supported
      ? Map<String, dynamic>.from(
          await channel.invokeMapMethod<String, dynamic>('status') ?? {},
        )
      : {'pinSupported': false, 'count': 0};
  static Future<bool> pin(
    String size, {
    String? design,
    String? theme,
    bool? upcoming,
  }) async =>
      supported &&
      (await channel.invokeMethod<bool>('pin', {
            'size': size,
            'design': ?design,
            'theme': ?theme,
            'upcoming': ?upcoming,
          }) ??
          false);

  static Future<Uint8List?> preview(
    String size,
    String design,
    bool dark, {
    bool upcoming = false,
  }) async {
    // An Android target override in desktop tests is not an Android renderer.
    if (!supported || !Platform.isAndroid) return null;
    return channel.invokeMethod<Uint8List>('preview', {
      'size': size,
      'design': design,
      'dark': dark,
      'upcoming': upcoming,
      'width': size == 'small' ? 220.0 : 360.0,
    });
  }

  static Map<String, int> _palette(int seed, Brightness brightness) {
    final p = P2Palette(seed: Color(seed), brightness: brightness);
    return {
      'surface': p.surface.toARGB32(),
      'inset': p.inset.toARGB32(),
      'ink': p.ink.toARGB32(),
      'muted': p.muted.toARGB32(),
      'primary': p.primary.toARGB32(),
      'line': p.line.toARGB32(),
      'background': p.background.toARGB32(),
    };
  }
}

class _WidgetTableInput {
  const _WidgetTableInput(this.id, this.name, this.snapshot);
  final String id, name;
  final ScheduleSnapshot snapshot;
}

class _WidgetResolution {
  const _WidgetResolution(this.tables, this.clock, this.limit);
  final List<_WidgetTableInput> tables;
  final DateTime clock;
  final int limit;
}

class _WidgetResolutionResult {
  const _WidgetResolutionResult(this.tables, this.validUntil);
  final List<Map<String, Object>> tables;
  final DateTime validUntil;
}

_WidgetResolutionResult _resolveWidgetTables(_WidgetResolution request) {
  final tables = request.tables
      .map(
        (input) => HomeWidgetTable.resolve(
          id: input.id,
          name: input.name,
          schedule: input.snapshot,
          now: request.clock,
          maxCourses: request.limit,
        ),
      )
      .toList();
  final until = tables.fold(
    request.clock.add(const Duration(days: 120)),
    (DateTime previous, table) =>
        table.validUntil.isBefore(previous) ? table.validUntil : previous,
  );
  return _WidgetResolutionResult(
    tables.map((table) => table.toJson()).toList(),
    until,
  );
}
