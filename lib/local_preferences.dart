import 'package:flutter/widgets.dart' show Characters;

enum AppAppearance { system, light, dark }

enum QuoteCadence {
  daily,
  halfDay,
  weekly,
  appEntry;

  String get label => switch (this) {
    daily => '每天',
    halfDay => '每半天',
    weekly => '每周',
    appEntry => '每次进入 APP',
  };
}

enum GaussianQuality { high, standard }

enum LaunchPage {
  agenda('日程'),
  timetable('课表');

  const LaunchPage(this.label);
  final String label;
}

enum TimetableView {
  day('单日时间轴'),
  week('整周概览');

  const TimetableView(this.label);
  final String label;
}

enum OptionalSetupStage { done, appearance, profile }

/// R11 user-facing material switch. Persisted separately from the effective
/// mode the renderer actually uses (see `P2GlassController`).
enum GlassMode {
  auto('自动'),
  off('关闭'),
  frosted('毛玻璃'),
  liquid('Liquid Glass');

  const GlassMode(this.label);
  final String label;

  /// Legacy mapping for records written before R11 (no `glassMode` key).
  static GlassMode fromLegacy({required bool frosted, required bool liquid}) =>
      !frosted
      ? GlassMode.off
      : liquid
      ? GlassMode.auto
      : GlassMode.frosted;
}

/// Warm-stone A2.5 seed (R10 design baseline) and the previous default.
const p2A2StoneSeed = 0xFF8A8379;
const p2LegacyDefaultSeed = 0xFF527FAE;

enum FrostedGlassLevel {
  low,
  medium,
  high;

  double get blurScale => switch (this) {
    low => .6,
    medium => 1,
    high => 1.5,
  };
  double get opacityScale => switch (this) {
    low => .7,
    medium => 1,
    high => 1.18,
  };
}

/// Optional local presentation choices, independent of course data.
class LocalPreferences {
  const LocalPreferences({
    this.nickname = '',
    this.signature = '',
    this.avatar = 0,
    this.appearance = AppAppearance.system,
    this.backgroundSeed = p2A2StoneSeed,
    this.reduceMotion = false,
    this.frostedGlass = true,
    this.liquidGlass = true,
    this.glassMode = GlassMode.auto,
    this.orbDocked = true,
    this.holidays = const [],
    this.liquidLevel = FrostedGlassLevel.medium,
    this.glassLevel = FrostedGlassLevel.medium,
    this.gaussianQuality = GaussianQuality.standard,
    this.optionalSetupStage = OptionalSetupStage.done,
    this.setupCsvPending = false,
    this.hapticFeedback = true,
    this.avatarPhoto,
    this.remindersEnabled = false,
    this.remindBefore = true,
    this.remindEnding = true,
    this.remindAfter = true,
    this.reminderPrompted = false,
    this.permissionGuideSeen = true,
    this.liveActivities = true,
    this.quotesEnabled = true,
    this.quoteCadence = QuoteCadence.daily,
    this.quoteId,
    this.quotePeriod,
    this.quoteHistory = const [],
    this.quoteAppearances = const {},
    this.quoteLegacyIds = const [],
    this.quoteMutedCategories = const [],
    this.quoteManualDate,
    this.quoteManualCount = 0,
    this.developerMode = false,
    this.unlimitedQuoteChanges = false,
    this.predictiveBack = false,
    this.wallpaperPhoto,
    this.profileBackgroundPhoto,
    this.preview215Seen = 0,
    this.wallpaperBlur = defaultWallpaperBlur,
    this.wallpaperDim = defaultWallpaperDim,
    this.wallpaperEnabled = false,
    this.launchPage = LaunchPage.agenda,
    this.timetableView,
    this.featureTips = true,
    this.tipExposures = const {},
  });
  final String nickname;
  final String signature;
  final int avatar;
  final AppAppearance appearance;
  final int backgroundSeed;
  final bool reduceMotion;
  final bool frostedGlass;
  final bool liquidGlass;

  /// Primary material choice since R11; legacy booleans stay derived from it
  /// so older readers and settings pages see a consistent value.
  final GlassMode glassMode;

  /// AI orb follows the A/B Dock (R10). False keeps the free-floating orb.
  final bool orbDocked;

  /// Holiday records (R11). The cancellations they cause live in the
  /// schedule itself so every consumer agrees; these records name the days
  /// and remember which occurrences were cancelled so they can be undone.
  final List<R11Holiday> holidays;
  final FrostedGlassLevel liquidLevel;
  final FrostedGlassLevel glassLevel;
  final GaussianQuality gaussianQuality;
  final OptionalSetupStage optionalSetupStage;
  final bool setupCsvPending;
  final bool hapticFeedback;
  final String? avatarPhoto;
  final bool remindersEnabled, remindBefore, remindEnding, remindAfter;
  final bool reminderPrompted;

  /// R12 first-run permission guide. Constructed preferences count as seen;
  /// stored JSON without the key (installs from before R12) shows it once.
  final bool permissionGuideSeen;
  final bool liveActivities;
  final bool quotesEnabled;
  final QuoteCadence quoteCadence;
  final String? quoteId, quotePeriod;
  final List<String> quoteHistory;
  final Map<String, int> quoteAppearances;

  /// Old cycle records prove a sentence appeared, but not its lifetime count.
  final List<String> quoteLegacyIds;

  /// Quote categories the user switched off for the home rotation (R12).
  final List<String> quoteMutedCategories;
  final String? quoteManualDate;
  final int quoteManualCount;
  final bool developerMode, unlimitedQuoteChanges, predictiveBack;

  /// R12 custom wallpaper: a private `wallpaper-*.jpg`, its blur sigma
  /// (0–30) and the scrim opacity over it (0–0.8). Shown only when
  /// [wallpaperEnabled] and a photo is present ([showsWallpaper]).
  final String? wallpaperPhoto;
  final String? profileBackgroundPhoto;
  final int preview215Seen;
  final double wallpaperBlur, wallpaperDim;
  final bool wallpaperEnabled;
  final LaunchPage launchPage;
  final TimetableView? timetableView;
  final bool featureTips;
  final Map<String, int> tipExposures;
  TimetableView defaultTimetableView({required bool hasPeriods}) =>
      timetableView ?? (hasPeriods ? TimetableView.week : TimetableView.day);
  bool get showsWallpaper => wallpaperEnabled && wallpaperPhoto != null;
  static const defaultWallpaperBlur = 12.0, maxWallpaperBlur = 30.0;
  static const defaultWallpaperDim = .35, maxWallpaperDim = .8;
  static final wallpaperNamePattern = RegExp(r'^wallpaper-[a-zA-Z0-9-]+\.jpg$');

  bool get quoteLimitDisabled => developerMode && unlimitedQuoteChanges;
  bool get predictiveBackEnabled => developerMode && predictiveBack;
  static const quoteManualLimit = 10;
  int quoteManualRemaining(DateTime now) {
    final date =
        '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    return quoteManualDate == date
        ? quoteManualLimit - quoteManualCount
        : quoteManualLimit;
  }

  static const avatarCount = 6;

  /// Preference record layout written by this build (absent before R11).
  static const designRevision = 11;

  LocalPreferences copyWith({
    LaunchPage? launchPage,
    TimetableView? timetableView,
    bool? featureTips,
    Map<String, int>? tipExposures,
    String? nickname,
    String? signature,
    int? avatar,
    AppAppearance? appearance,
    int? backgroundSeed,
    bool? reduceMotion,
    bool? frostedGlass,
    bool? liquidGlass,
    GlassMode? glassMode,
    bool? orbDocked,
    List<R11Holiday>? holidays,
    FrostedGlassLevel? liquidLevel,
    FrostedGlassLevel? glassLevel,
    GaussianQuality? gaussianQuality,
    OptionalSetupStage? optionalSetupStage,
    bool? setupCsvPending,
    bool? hapticFeedback,
    String? avatarPhoto,
    bool clearAvatarPhoto = false,
    bool? remindersEnabled,
    bool? remindBefore,
    bool? remindEnding,
    bool? remindAfter,
    bool? reminderPrompted,
    bool? permissionGuideSeen,
    bool? liveActivities,
    bool? quotesEnabled,
    QuoteCadence? quoteCadence,
    String? quoteId,
    String? quotePeriod,
    List<String>? quoteHistory,
    Map<String, int>? quoteAppearances,
    List<String>? quoteLegacyIds,
    List<String>? quoteMutedCategories,
    String? quoteManualDate,
    int? quoteManualCount,
    bool? developerMode,
    bool? unlimitedQuoteChanges,
    bool? predictiveBack,
    String? wallpaperPhoto,
    String? profileBackgroundPhoto,
    bool clearProfileBackgroundPhoto = false,
    int? preview215Seen,
    bool clearWallpaperPhoto = false,
    double? wallpaperBlur,
    double? wallpaperDim,
    bool? wallpaperEnabled,
  }) => LocalPreferences(
    nickname: nickname ?? this.nickname,
    signature: signature ?? this.signature,
    avatar: avatar ?? this.avatar,
    appearance: appearance ?? this.appearance,
    backgroundSeed: backgroundSeed ?? this.backgroundSeed,
    reduceMotion: reduceMotion ?? this.reduceMotion,
    // An explicit mode rewrites the legacy pair; an explicit legacy pair
    // (old settings pages, VisualPreset) re-derives the mode. One source.
    frostedGlass: glassMode != null
        ? glassMode != GlassMode.off
        : (frostedGlass ?? this.frostedGlass),
    liquidGlass: glassMode != null
        ? (glassMode == GlassMode.auto || glassMode == GlassMode.liquid)
        : (liquidGlass ?? this.liquidGlass),
    glassMode:
        glassMode ??
        (frostedGlass != null || liquidGlass != null
            ? _modeFromPair(
                frostedGlass ?? this.frostedGlass,
                liquidGlass ?? this.liquidGlass,
                this.glassMode,
              )
            : this.glassMode),
    orbDocked: orbDocked ?? this.orbDocked,
    holidays: holidays ?? this.holidays,
    liquidLevel: liquidLevel ?? this.liquidLevel,
    glassLevel: glassLevel ?? this.glassLevel,
    gaussianQuality: gaussianQuality ?? this.gaussianQuality,
    optionalSetupStage: optionalSetupStage ?? this.optionalSetupStage,
    setupCsvPending: setupCsvPending ?? this.setupCsvPending,
    hapticFeedback: hapticFeedback ?? this.hapticFeedback,
    avatarPhoto: clearAvatarPhoto ? null : (avatarPhoto ?? this.avatarPhoto),
    remindersEnabled: remindersEnabled ?? this.remindersEnabled,
    remindBefore: remindBefore ?? this.remindBefore,
    remindEnding: remindEnding ?? this.remindEnding,
    remindAfter: remindAfter ?? this.remindAfter,
    reminderPrompted: reminderPrompted ?? this.reminderPrompted,
    permissionGuideSeen: permissionGuideSeen ?? this.permissionGuideSeen,
    liveActivities: liveActivities ?? this.liveActivities,
    quotesEnabled: quotesEnabled ?? this.quotesEnabled,
    quoteCadence: quoteCadence ?? this.quoteCadence,
    quoteId: quoteId ?? this.quoteId,
    quotePeriod: quotePeriod ?? this.quotePeriod,
    quoteHistory: quoteHistory ?? this.quoteHistory,
    quoteAppearances: quoteAppearances ?? this.quoteAppearances,
    quoteLegacyIds: quoteLegacyIds ?? this.quoteLegacyIds,
    quoteMutedCategories: quoteMutedCategories ?? this.quoteMutedCategories,
    quoteManualDate: quoteManualDate ?? this.quoteManualDate,
    quoteManualCount: quoteManualCount ?? this.quoteManualCount,
    developerMode: developerMode ?? this.developerMode,
    unlimitedQuoteChanges: unlimitedQuoteChanges ?? this.unlimitedQuoteChanges,
    predictiveBack: predictiveBack ?? this.predictiveBack,
    wallpaperPhoto: clearWallpaperPhoto
        ? null
        : (wallpaperPhoto ?? this.wallpaperPhoto),
    profileBackgroundPhoto: clearProfileBackgroundPhoto
        ? null
        : profileBackgroundPhoto ?? this.profileBackgroundPhoto,
    preview215Seen: preview215Seen ?? this.preview215Seen,
    wallpaperBlur: wallpaperBlur ?? this.wallpaperBlur,
    wallpaperDim: wallpaperDim ?? this.wallpaperDim,
    wallpaperEnabled: wallpaperEnabled ?? this.wallpaperEnabled,
    launchPage: launchPage ?? this.launchPage,
    timetableView: timetableView ?? this.timetableView,
    featureTips: featureTips ?? this.featureTips,
    tipExposures: tipExposures ?? this.tipExposures,
  );

  static GlassMode _modeFromPair(bool frosted, bool liquid, GlassMode old) {
    if (!frosted) return GlassMode.off;
    if (!liquid) return GlassMode.frosted;
    return old == GlassMode.liquid ? GlassMode.liquid : GlassMode.auto;
  }

  void validate() {
    if (quoteAppearances.length > 4096 ||
        quoteAppearances.entries.any(
          (e) =>
              e.key.isEmpty ||
              e.key.length > 80 ||
              e.value < 1 ||
              e.value > 1000000000,
        )) {
      throw ArgumentError('一语记录不符合要求');
    }
    if (Characters(signature).length > 80) {
      throw ArgumentError('个性签名请控制在80个字符以内');
    }
    if (backgroundSeed < 0xFF000000 || backgroundSeed > 0xFFFFFFFF) {
      throw ArgumentError('背景色必须是有效的不透明颜色');
    }
    if (quoteManualCount < 0 || quoteManualCount > quoteManualLimit) {
      throw ArgumentError('手动换句次数不符合要求');
    }
    if (nickname.runes.length > 24 || avatar < 0 || avatar >= avatarCount) {
      throw ArgumentError('本地昵称或头像不符合要求');
    }
    if (avatarPhoto != null &&
        !RegExp(r'^avatar-[a-zA-Z0-9-]+\.jpg$').hasMatch(avatarPhoto!)) {
      throw ArgumentError('头像文件名不符合要求');
    }
    if (wallpaperPhoto != null &&
        !wallpaperNamePattern.hasMatch(wallpaperPhoto!)) {
      throw ArgumentError('壁纸文件名不符合要求');
    }
    if (preview215Seen < 0 || preview215Seen > 3) {
      throw ArgumentError('预览版本提示次数无效');
    }
    if (profileBackgroundPhoto != null &&
        !wallpaperNamePattern.hasMatch(profileBackgroundPhoto!)) {
      throw ArgumentError('资料背景图文件名不符合要求');
    }
    if (!(wallpaperBlur >= 0 && wallpaperBlur <= maxWallpaperBlur) ||
        !(wallpaperDim >= 0 && wallpaperDim <= maxWallpaperDim)) {
      throw ArgumentError('壁纸模糊或遮罩数值不符合要求');
    }
  }

  /// Older records lack the wallpaper keys; damaged values fall back to the
  /// defaults instead of locking every other preference behind an error.
  static double _wallpaperNumber(Object? raw, double fallback, double max) {
    if (raw is! num || !raw.isFinite) return fallback;
    return raw.toDouble().clamp(0, max).toDouble();
  }

  Map<String, Object> toJson() => {
    'nickname': nickname,
    'signature': signature,
    'avatar': avatar,
    'appearance': appearance.name,
    'backgroundSeed': backgroundSeed,
    'reduceMotion': reduceMotion,
    'frostedGlass': frostedGlass,
    'liquidGlass': liquidGlass,
    'glassMode': glassMode.name,
    'orbDocked': orbDocked,
    'holidays': [for (final h in holidays) h.toJson()],
    'designRevision': designRevision,
    'liquidLevel': liquidLevel.name,
    'glassLevel': glassLevel.name,
    'gaussianQuality': gaussianQuality.name,
    'optionalSetupStage': optionalSetupStage.name,
    'setupCsvPending': setupCsvPending,
    'hapticFeedback': hapticFeedback,
    'avatarPhoto': ?avatarPhoto,
    'remindersEnabled': remindersEnabled,
    'remindBefore': remindBefore,
    'remindEnding': remindEnding,
    'remindAfter': remindAfter,
    'reminderPrompted': reminderPrompted,
    'permissionGuideSeen': permissionGuideSeen,
    'liveActivities': liveActivities,
    'quotesEnabled': quotesEnabled,
    'quoteCadence': quoteCadence.name,
    'quoteId': ?quoteId,
    'quotePeriod': ?quotePeriod,
    'quoteHistory': quoteHistory,
    'quoteAppearances': quoteAppearances,
    'quoteLegacyIds': quoteLegacyIds,
    if (quoteMutedCategories.isNotEmpty)
      'quoteMutedCategories': quoteMutedCategories,
    'quoteManualDate': ?quoteManualDate,
    'quoteManualCount': quoteManualCount,
    'developerMode': developerMode,
    'unlimitedQuoteChanges': unlimitedQuoteChanges,
    'predictiveBack': predictiveBack,
    'wallpaperPhoto': ?wallpaperPhoto,
    'profileBackgroundPhoto': ?profileBackgroundPhoto,
    'preview215Seen': preview215Seen,
    'wallpaperBlur': wallpaperBlur,
    'wallpaperDim': wallpaperDim,
    'wallpaperEnabled': wallpaperEnabled,
    'launchPage': launchPage.name,
    'timetableView': ?timetableView?.name,
    'featureTips': featureTips,
    if (tipExposures.isNotEmpty) 'tipExposures': tipExposures,
  };

  factory LocalPreferences.fromJson(Map<String, dynamic> json) {
    final history = json['quoteHistory'] is List
        ? (json['quoteHistory'] as List).whereType<String>().take(4096).toList()
        : <String>[];
    final counts = json['quoteAppearances'] is Map
        ? Map<String, int>.from(json['quoteAppearances'] as Map)
        : <String, int>{};
    final legacy = json['quoteLegacyIds'] is List
        ? (json['quoteLegacyIds'] as List)
              .whereType<String>()
              .take(4096)
              .toSet()
        : <String>{};
    for (final id in {
      ...history,
      if (json['quoteId'] is String) json['quoteId'] as String,
    }) {
      if (!counts.containsKey(id)) {
        counts[id] = 1;
        legacy.add(id);
      }
    }
    final preferences = LocalPreferences(
      launchPage: LaunchPage.values.firstWhere(
        (page) => page.name == json['launchPage'],
        orElse: () => LaunchPage.agenda,
      ),
      timetableView: TimetableView.values
          .where((view) => view.name == json['timetableView'])
          .firstOrNull,
      featureTips: json['featureTips'] != false,
      tipExposures: Map.unmodifiable({
        if (json['tipExposures'] case Map<Object?, Object?> entries)
          for (final entry in entries.entries.take(16))
            if (entry.key is String &&
                entry.value is int &&
                (entry.value as int) > 0)
              entry.key as String: entry.value as int,
      }),
      nickname: json['nickname'] as String,
      optionalSetupStage: OptionalSetupStage.values.firstWhere(
        (stage) => stage.name == json['optionalSetupStage'],
        orElse: () => OptionalSetupStage.done,
      ),
      setupCsvPending: json['setupCsvPending'] as bool? ?? false,
      signature: json['signature'] as String? ?? '',
      quotesEnabled: json['quotesEnabled'] as bool? ?? true,
      quoteCadence: QuoteCadence.values.firstWhere(
        (value) => value.name == json['quoteCadence'],
        orElse: () => QuoteCadence.daily,
      ),
      quoteId: json['quoteId'] is String ? json['quoteId'] as String : null,
      quotePeriod: json['quotePeriod'] is String
          ? json['quotePeriod'] as String
          : null,
      quoteHistory: List.unmodifiable(history),
      quoteAppearances: Map.unmodifiable(counts),
      quoteLegacyIds: List.unmodifiable(legacy.where(counts.containsKey)),
      quoteMutedCategories: json['quoteMutedCategories'] is List
          ? List.unmodifiable(
              (json['quoteMutedCategories'] as List).whereType<String>().take(
                32,
              ),
            )
          : const [],
      quoteManualDate: json['quoteManualDate'] is String
          ? json['quoteManualDate'] as String
          : null,
      quoteManualCount: json['quoteManualCount'] as int? ?? 0,
      developerMode: json['developerMode'] as bool? ?? false,
      unlimitedQuoteChanges: json['unlimitedQuoteChanges'] as bool? ?? false,
      predictiveBack: json['predictiveBack'] == true,
      remindersEnabled: json['remindersEnabled'] as bool? ?? false,
      remindBefore: json['remindBefore'] as bool? ?? true,
      remindEnding: json['remindEnding'] as bool? ?? true,
      remindAfter: json['remindAfter'] as bool? ?? true,
      reminderPrompted: json['reminderPrompted'] as bool? ?? false,
      permissionGuideSeen: json['permissionGuideSeen'] as bool? ?? false,
      liveActivities: json['liveActivities'] as bool? ?? true,
      avatar: json['avatar'] as int,
      appearance: AppAppearance.values.byName(json['appearance'] as String),
      // Pre-R11 records that still carry the untouched old default move to the
      // A2.5 warm-stone baseline; any colour the user picked is kept.
      backgroundSeed: json['backgroundSeed'] is int
          ? (json['designRevision'] == null &&
                    json['backgroundSeed'] == p2LegacyDefaultSeed
                ? p2A2StoneSeed
                : json['backgroundSeed'] as int)
          : (json['designRevision'] == null
                ? p2A2StoneSeed
                : p2LegacyDefaultSeed),
      reduceMotion: json['reduceMotion'] as bool,
      gaussianQuality: GaussianQuality.values.firstWhere(
        (quality) => quality.name == json['gaussianQuality'],
        orElse: () => GaussianQuality.standard,
      ),
      glassLevel: FrostedGlassLevel.values.firstWhere(
        (level) => level.name == json['glassLevel'],
        orElse: () => FrostedGlassLevel.medium,
      ),
      frostedGlass: json.containsKey('frostedGlass')
          ? json['frostedGlass'] as bool
          : true,
      liquidGlass: json['liquidGlass'] as bool? ?? true,
      glassMode: GlassMode.values.firstWhere(
        (mode) => mode.name == json['glassMode'],
        orElse: () => GlassMode.fromLegacy(
          frosted: json.containsKey('frostedGlass')
              ? json['frostedGlass'] as bool
              : true,
          liquid: json['liquidGlass'] as bool? ?? true,
        ),
      ),
      orbDocked: json['orbDocked'] as bool? ?? true,
      holidays: [
        for (final item in (json['holidays'] as List? ?? const []))
          if (item is Map) R11Holiday.fromJson(Map<String, dynamic>.from(item)),
      ],
      liquidLevel: FrostedGlassLevel.values.firstWhere(
        (level) => level.name == json['liquidLevel'],
        orElse: () => FrostedGlassLevel.medium,
      ),
      avatarPhoto: json['avatarPhoto'] as String?,
      profileBackgroundPhoto:
          json['profileBackgroundPhoto'] is String &&
              wallpaperNamePattern.hasMatch(
                json['profileBackgroundPhoto'] as String,
              )
          ? json['profileBackgroundPhoto'] as String
          : null,
      preview215Seen: json['preview215Seen'] is int
          ? (json['preview215Seen'] as int).clamp(0, 3)
          : 0,
      hapticFeedback: json.containsKey('hapticFeedback')
          ? json['hapticFeedback'] as bool
          : true,
      wallpaperPhoto:
          json['wallpaperPhoto'] is String &&
              wallpaperNamePattern.hasMatch(json['wallpaperPhoto'] as String)
          ? json['wallpaperPhoto'] as String
          : null,
      wallpaperBlur: _wallpaperNumber(
        json['wallpaperBlur'],
        defaultWallpaperBlur,
        maxWallpaperBlur,
      ),
      wallpaperDim: _wallpaperNumber(
        json['wallpaperDim'],
        defaultWallpaperDim,
        maxWallpaperDim,
      ),
      wallpaperEnabled: json['wallpaperEnabled'] as bool? ?? false,
    );
    preferences.validate();
    return preferences;
  }
}

/// A named day range off (e.g. 国庆节 10/1–10/7). `cancelled` lists the
/// occurrence origin IDs this record cancelled, so removing it restores
/// exactly those and never touches cancellations the user made by hand.
class R11Holiday {
  const R11Holiday({
    required this.id,
    required this.name,
    required this.startIso,
    required this.endIso,
    this.cancelled = const [],
    this.followIso,
    this.added = const [],
  });
  final String id, name, startIso, endIso;
  final List<String> cancelled;

  /// 调休补课: when set, this record is a single make-up day ([startIso])
  /// that runs the classes of [followIso]. [added] lists the one-off
  /// occurrences created for it so removal deletes exactly those.
  final String? followIso;
  final List<String> added;
  bool get isMakeup => followIso != null;
  bool covers(String iso) =>
      startIso.compareTo(iso) <= 0 && endIso.compareTo(iso) >= 0;
  Map<String, Object> toJson() => {
    'id': id,
    'name': name,
    'start': startIso,
    'end': endIso,
    'cancelled': cancelled,
    'follow': ?followIso,
    'added': added,
  };
  factory R11Holiday.fromJson(Map<String, dynamic> j) => R11Holiday(
    id: j['id'] as String? ?? '',
    name: j['name'] as String? ?? '假期',
    startIso: j['start'] as String? ?? '',
    endIso: j['end'] as String? ?? '',
    cancelled: [for (final c in (j['cancelled'] as List? ?? const [])) '$c'],
    followIso: j['follow'] as String?,
    added: [for (final c in (j['added'] as List? ?? const [])) '$c'],
  );
}
