import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';

/// Existing data regression cases now select exact values via wheel scrolling.
Future<void> selectClockWheel(
  WidgetTester tester,
  String label,
  String time,
) async {
  final parts = time.split(':').map(int.parse).toList();
  tester
      .widget<CupertinoPicker>(find.byKey(Key('clock-hour-$label')))
      .scrollController!
      .jumpToItem(parts[0]);
  tester
      .widget<CupertinoPicker>(find.byKey(Key('clock-minute-$label')))
      .scrollController!
      .jumpToItem(parts[1]);
  await tester.pumpAndSettle();
}
