import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/foundation.dart'
    show LicenseRegistry, LicenseEntryWithLineBreaks;
import 'package:flutter/services.dart' show rootBundle;

import 'course_hero.dart';
import 'demo_data.dart';
import 'week_grid.dart';
import 'p2_app.dart';
import 'p2_ui_perf.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  P2UiPerf.install();
  if (const bool.fromEnvironment('TOP_FRAME_PROBE')) {
    SchedulerBinding.instance.addTimingsCallback((frames) {
      for (final frame in frames) {
        debugPrint(
          'FRAMEPROBE v2117 ${frame.vsyncOverhead.inMicroseconds} ${frame.buildDuration.inMicroseconds} ${frame.rasterDuration.inMicroseconds} ${frame.totalSpan.inMicroseconds}',
        );
      }
    });
  }
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'MiSans',
    ], await rootBundle.loadString('assets/licenses/MiSans.txt'));
    yield LicenseEntryWithLineBreaks(
      ['Android HiddenApiBypass (LSPosed)'],
      await rootBundle.loadString(
        'assets/licenses/HiddenApiBypass-APACHE-2.0.txt',
      ),
    );
    yield LicenseEntryWithLineBreaks(
      ['Xiaomi SuperIsland Playground — local compatibility reference'],
      await rootBundle.loadString(
        'assets/licenses/Xiaomi-SuperIsland-Playground-APACHE-2.0.txt',
      ),
    );
    yield LicenseEntryWithLineBreaks([
      'Quota Glass',
    ], await rootBundle.loadString('assets/licenses/Quota-Glass-MIT.txt'));
    yield LicenseEntryWithLineBreaks(
      ['Kyant Backdrop'],
      await rootBundle.loadString(
        'assets/licenses/Kyant-Backdrop-APACHE-2.0.txt',
      ),
    );
    yield LicenseEntryWithLineBreaks([
      '课汐底栏材质适配',
    ], await rootBundle.loadString('assets/licenses/Nav-Glass-NOTICE.txt'));
    yield LicenseEntryWithLineBreaks([
      '源流明体 (GenRyu Serif)',
    ], await rootBundle.loadString('assets/fonts/OFL.txt'));
  });
  runApp(const TimetableP2App());
}

class TimetableP0App extends StatelessWidget {
  const TimetableP0App({super.key});

  @override
  Widget build(BuildContext context) {
    ThemeData makeTheme(Brightness brightness) {
      final dark = brightness == Brightness.dark;
      return ThemeData(
        useMaterial3: true,
        brightness: brightness,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF5D8FE3),
          brightness: brightness,
        ),
        scaffoldBackgroundColor: dark
            ? const Color(0xFF0D1A2D)
            : const Color(0xFFF4F8FF),
        textTheme: Typography.material2021().black.apply(
          bodyColor: dark ? const Color(0xFFF0F5FF) : const Color(0xFF233B60),
          displayColor: dark
              ? const Color(0xFFF0F5FF)
              : const Color(0xFF233B60),
        ),
      );
    }

    return MaterialApp(
      title: '课汐 · P0 动效验证',
      debugShowCheckedModeBanner: false,
      theme: makeTheme(Brightness.light),
      darkTheme: makeTheme(Brightness.dark),
      home: const RepaintBoundary(
        key: ValueKey('app-canvas'),
        child: _TimetableShell(),
      ),
    );
  }
}

class _TimetableShell extends StatefulWidget {
  const _TimetableShell();

  @override
  State<_TimetableShell> createState() => _TimetableShellState();
}

class _TimetableShellState extends State<_TimetableShell>
    with TickerProviderStateMixin {
  int _selected = 0;
  int _travelDirection = 1;
  final PageStorageBucket _pageStorage = PageStorageBucket();
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 350),
  );
  late final AnimationController _tabEntrance = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 240),
    value: 1,
  );
  bool _introStarted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _intro.value = 1;
      _tabEntrance.value = 1;
    } else if (!_introStarted) {
      _intro.forward();
    }
    _introStarted = true;
  }

  @override
  void dispose() {
    _intro.dispose();
    _tabEntrance.dispose();
    super.dispose();
  }

  void _select(int index) {
    if (index == _selected) return;
    setState(() {
      _travelDirection = index > _selected ? 1 : -1;
      _selected = index;
    });
    if (MediaQuery.disableAnimationsOf(context)) {
      _tabEntrance.value = 1;
    } else {
      _tabEntrance.forward(from: 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: dark
                      ? const [Color(0xFF13243E), Color(0xFF0A1729)]
                      : const [Color(0xFFEAF3FF), Color(0xFFF8FBFF)],
                ),
              ),
            ),
          ),
          SafeArea(
            bottom: false,
            child: Column(
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 16, 16, 24),
                  child: _AppHeader(),
                ),
                Expanded(
                  child: PageStorage(
                    bucket: _pageStorage,
                    child: AnimatedBuilder(
                      animation: _tabEntrance,
                      builder: (context, child) {
                        final progress = Curves.easeOutCubic.transform(
                          _tabEntrance.value,
                        );
                        return Transform.translate(
                          offset: Offset(
                            (1 - progress) * _travelDirection * 14,
                            0,
                          ),
                          child: child,
                        );
                      },
                      child: SingleChildScrollView(
                        key: PageStorageKey<int>(_selected),
                        padding: EdgeInsets.fromLTRB(
                          16,
                          0,
                          16,
                          116 + bottomInset,
                        ),
                        child: switch (_selected) {
                          0 => _HomeContent(intro: _intro),
                          1 => const _WeekContent(),
                          _ => const _AboutContent(),
                        },
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 10,
            child: SafeArea(
              top: false,
              child: _FloatingNav(selected: _selected, onSelect: _select),
            ),
          ),
        ],
      ),
    );
  }
}

class _AppHeader extends StatelessWidget {
  const _AppHeader();

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFFAFBED6)
        : const Color(0xFF7890AF);
    return Row(
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF8DBAFF), Color(0xFF5D8DE0)],
            ),
            borderRadius: BorderRadius.circular(11),
            boxShadow: const [
              BoxShadow(
                color: Color(0x335A93E4),
                blurRadius: 14,
                offset: Offset(0, 5),
              ),
            ],
          ),
          child: const Icon(
            Icons.calendar_view_week_rounded,
            color: Colors.white,
            size: 18,
          ),
        ),
        const SizedBox(width: 10),
        const Text(
          '课汐',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        ),
        if (MediaQuery.textScalerOf(context).scale(1) < 1.3) ...[
          const SizedBox(width: 8),
          Text(
            '/  TIMETABLE',
            style: TextStyle(
              color: muted,
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.7,
            ),
          ),
        ],
        const Spacer(),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
          decoration: BoxDecoration(
            color: Theme.of(context).brightness == Brightness.dark
                ? const Color(0xFF243853)
                : Colors.white.withValues(alpha: 0.75),
            border: Border.all(color: const Color(0x669AB5DB)),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Text(
            'P0 演示数据',
            style: TextStyle(
              color: muted,
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

class _HomeContent extends StatelessWidget {
  const _HomeContent({required this.intro});

  final Animation<double> intro;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFFB6C7DF)
        : const Color(0xFF778CAC);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'TODAY  ·  示意周',
          style: TextStyle(
            color: const Color(0xFF668FCE),
            fontSize: 10,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.4,
          ),
        ),
        const SizedBox(height: 9),
        const Text(
          '把每一天，安排得刚好',
          style: TextStyle(
            fontSize: 23,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.9,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '这是一份可丢弃的布局与动效样例，不代表你的真实课表。',
          style: TextStyle(color: muted, fontSize: 12),
        ),
        const SizedBox(height: 18),
        _Entrance(
          animation: intro,
          start: 0,
          end: 0.75,
          child: CourseHeroCard(
            key: const ValueKey('featured-course'),
            course: demoCourses.first,
            heroTag: 'featured-${demoCourses.first.id}',
            height: 154,
            featured: true,
          ),
        ),
        const SizedBox(height: 20),
        _Entrance(
          animation: intro,
          start: 0.12,
          end: 1,
          child: Column(
            children: [
              const _SectionHeading(title: '今日课程', trailing: '2 节演示'),
              const SizedBox(height: 10),
              _TodayRow(course: demoCourses[0]),
              const SizedBox(height: 8),
              _TodayRow(course: demoCourses[1]),
            ],
          ),
        ),
        const SizedBox(height: 21),
        const _SectionHeading(title: '本周课表', trailing: '周一至周日'),
        const SizedBox(height: 10),
        const WeekGrid(),
      ],
    );
  }
}

class _Entrance extends StatelessWidget {
  const _Entrance({
    required this.animation,
    required this.start,
    required this.end,
    required this.child,
  });

  final Animation<double> animation;
  final double start;
  final double end;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: animation,
    child: child,
    builder: (context, builtChild) {
      final progress = Interval(
        start,
        end,
        curve: Curves.easeOutCubic,
      ).transform(animation.value);
      return Opacity(
        opacity: progress,
        child: Transform.translate(
          offset: Offset(0, (1 - progress) * 8),
          child: builtChild,
        ),
      );
    },
  );
}

class _WeekContent extends StatelessWidget {
  const _WeekContent();

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFFB6C7DF)
        : const Color(0xFF778CAC);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'WEEKLY SCHEDULE',
          style: TextStyle(
            color: Color(0xFF668FCE),
            fontSize: 11,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.3,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          '一周，一眼看清',
          style: TextStyle(fontSize: 25, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 5),
        Text(
          '七天同屏 · 纵向滚动 · 演示课程不保存',
          style: TextStyle(color: muted, fontSize: 12),
        ),
        const SizedBox(height: 18),
        const WeekGrid(),
      ],
    );
  }
}

class _AboutContent extends StatelessWidget {
  const _AboutContent();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Theme.of(context).brightness == Brightness.dark
            ? const Color(0xFF203650)
            : Colors.white,
        borderRadius: BorderRadius.circular(26),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'P0 技术实验',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          ),
          SizedBox(height: 14),
          Text('当前仅验证 Android 构建、七列布局和课程卡往返形变。'),
          SizedBox(height: 8),
          Text('没有真实课程、学期配置、保存、提醒或超级岛功能。'),
        ],
      ),
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.title, required this.trailing});
  final String title;
  final String trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        ),
        const Spacer(),
        Text(
          trailing,
          style: const TextStyle(
            color: Color(0xFF6C96D2),
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _TodayRow extends StatelessWidget {
  const _TodayRow({required this.course});
  final DemoCourse course;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(13, 10, 13, 10),
      decoration: BoxDecoration(
        color: dark
            ? const Color(0xFF1D304A)
            : Colors.white.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: dark ? const Color(0xFF314767) : const Color(0xFFE8F0FA),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 32,
            decoration: BoxDecoration(
              color: Color.lerp(course.tint, const Color(0xFF5D8FE3), 0.45),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  course.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${course.time} · ${course.room}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF879AB5),
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          const Text(
            '演示',
            style: TextStyle(color: Color(0xFF7D9EC9), fontSize: 10),
          ),
        ],
      ),
    );
  }
}

class _FloatingNav extends StatelessWidget {
  const _FloatingNav({required this.selected, required this.onSelect});
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    const activeColor = Color(0xFF5486D9);
    const idleColor = Color(0xFF7489A8);
    const labels = ['首页', '课表', '我的'];
    const icons = [
      Icons.home_outlined,
      Icons.calendar_month_outlined,
      Icons.person_outline_rounded,
    ];
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
        child: Container(
          height: 64,
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: dark
                ? const Color(0xDB1E304A)
                : Colors.white.withValues(alpha: 0.86),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: dark ? const Color(0xFF415977) : Colors.white,
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x1A668DC7),
                blurRadius: 24,
                offset: Offset(0, 10),
              ),
            ],
          ),
          child: LayoutBuilder(
            builder: (context, constraints) => Stack(
              children: [
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  child: AnimatedSlide(
                    offset: Offset(selected.toDouble(), 0),
                    duration: reduceMotion
                        ? Duration.zero
                        : const Duration(milliseconds: 260),
                    curve: Curves.easeOutCubic,
                    child: SizedBox(
                      width: constraints.maxWidth / 3,
                      child: DecoratedBox(
                        key: const ValueKey('nav-indicator'),
                        decoration: BoxDecoration(
                          color: dark
                              ? const Color(0xFF314F7A)
                              : const Color(0xFFEAF2FF),
                          borderRadius: BorderRadius.circular(20),
                        ),
                      ),
                    ),
                  ),
                ),
                Row(
                  children: [
                    for (var index = 0; index < 3; index++)
                      Expanded(
                        child: InkWell(
                          key: index == 0 && selected == 0
                              ? const ValueKey('nav-home-selected')
                              : index == 1
                              ? const ValueKey('nav-week')
                              : ValueKey('nav-$index'),
                          onTap: () => onSelect(index),
                          borderRadius: BorderRadius.circular(20),
                          child: TweenAnimationBuilder<Color?>(
                            tween: ColorTween(
                              end: selected == index ? activeColor : idleColor,
                            ),
                            duration: reduceMotion
                                ? Duration.zero
                                : const Duration(milliseconds: 180),
                            builder: (context, color, child) => Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                AnimatedScale(
                                  scale: selected == index ? 1.06 : 1,
                                  duration: reduceMotion
                                      ? Duration.zero
                                      : const Duration(milliseconds: 180),
                                  child: Icon(
                                    icons[index],
                                    size: 19,
                                    color: color,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  labels[index],
                                  style: TextStyle(
                                    color: color,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
