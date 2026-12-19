import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/occurrence_resolver.dart';
import 'package:ruqiclass_p0/p2_course_card.dart';
import 'package:ruqiclass_p0/p2_forms.dart';
import 'package:ruqiclass_p0/p2_palette.dart';

double contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return ((x > y ? x : y) + .05) / ((x > y ? y : x) + .05);
}

void main() {
  testWidgets(
    'featured stripe follows the course hue instead of the app palette',
    (tester) async {
      const color = Color(0xFFFFF1E8);
      for (final dark in [false, true]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(
              brightness: dark ? Brightness.dark : Brightness.light,
              extensions: [
                P2Palette(
                  seed: const Color(0xFF9484B2),
                  brightness: dark ? Brightness.dark : Brightness.light,
                ),
              ],
            ),
            home: Scaffold(
              body: SizedBox(
                width: 350,
                height: 210,
                child: P2CourseSurface(
                  occurrence: ResolvedOccurrence(
                    originId: 'stripe',
                    courseId: 'c',
                    title: '主题色课程',
                    actualDate: CalendarDate(2026, 10, 8),
                    startMinute: 480,
                    endMinute: 525,
                    colorValue: color.toARGB32(),
                  ),
                  progress: 0,
                  featured: true,
                ),
              ),
            ),
          ),
        );
        final stripe = tester
            .widgetList<Container>(find.byType(Container))
            .firstWhere((c) => c.constraints?.maxWidth == 4);
        final accent = (stripe.decoration! as BoxDecoration).color!;
        expect(
          (HSLColor.fromColor(accent).hue - HSLColor.fromColor(color).hue)
              .abs(),
          lessThan(4),
        );
        expect(tester.takeException(), isNull);
      }
    },
  );
  test('ten course colors retain all six existing stored ARGB identities', () {
    expect(p2CourseColors.length, 10);
    expect(p2CourseColors.take(6).map((c) => c.toARGB32()), [
      0xFFE6F0FF,
      0xFFE9F6EE,
      0xFFF0EBFF,
      0xFFFFF1E8,
      0xFFE8F5F9,
      0xFFFFEDF2,
    ]);
    expect(p2CourseColors.toSet().length, 10);
  });
  for (final dark in [false, true]) {
    testWidgets(
      'home/list/detail retain course hue and legibility dark=$dark',
      (tester) async {
        for (final color in p2CourseColors) {
          final item = ResolvedOccurrence(
            originId: 'r@2026-10-08',
            courseId: 'c',
            ruleId: 'r',
            title: '颜色识别课程',
            room: '教室',
            actualDate: CalendarDate(2026, 10, 8),
            startMinute: 480,
            endMinute: 525,
            colorValue: color.toARGB32(),
          );
          Color? closed;
          for (final (featured, timeline, progress) in [
            (true, false, 0.0),
            (false, true, 0.0),
            (false, false, 1.0),
          ]) {
            await tester.pumpWidget(
              MaterialApp(
                theme: ThemeData(
                  brightness: dark ? Brightness.dark : Brightness.light,
                ),
                home: Scaffold(
                  body: SizedBox(
                    width: 350,
                    height: 650,
                    child: P2CourseSurface(
                      occurrence: item,
                      progress: progress,
                      featured: featured,
                      timeline: timeline,
                      highlighted: false,
                    ),
                  ),
                ),
              ),
            );
            final surface = tester
                .widgetList<DecoratedBox>(find.byType(DecoratedBox))
                .map((w) => w.decoration)
                .whereType<BoxDecoration>()
                .firstWhere((d) => d.gradient is LinearGradient);
            final backgrounds = (surface.gradient! as LinearGradient).colors;
            if (!dark) {
              expect(backgrounds.first, color);
            } else {
              expect(
                HSLColor.fromColor(backgrounds.first).lightness,
                lessThan(.3),
              );
              expect(
                (HSLColor.fromColor(backgrounds.first).hue -
                        HSLColor.fromColor(color).hue)
                    .abs(),
                lessThan(4),
              );
            }
            closed ??= backgrounds.first;
            expect(backgrounds.first, closed);
            for (final bg in backgrounds) {
              expect(
                contrast(
                  tester.widget<Text>(find.text(item.title)).style!.color!,
                  bg,
                ),
                greaterThanOrEqualTo(4.5),
              );
              expect(
                contrast(
                  tester
                      .widget<Text>(find.textContaining('教室').first)
                      .style!
                      .color!,
                  bg,
                ),
                greaterThanOrEqualTo(4.5),
              );
            }
            expect(tester.takeException(), isNull);
          }
        }
      },
    );
  }
}
