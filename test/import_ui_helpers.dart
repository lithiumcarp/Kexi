import 'package:flutter/material.dart';
import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/p2_csv_import.dart';

Future<void> waitForImport(WidgetTester tester) async {
  for (var i = 0; i < 500; i++) {
    await tester.pump(const Duration(milliseconds: 20));
    final page = find.byType(P2CsvImportPage);
    if (page.evaluate().isEmpty) break;
    final dynamic state = tester.state(page.first);
    if (state.busy != true) break;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
  }
  await tester.pumpAndSettle();
}

Future<void> pickImportFile(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('csv-pick')));
  await waitForImport(tester);
}

Future<void> revealImport(WidgetTester tester, Finder finder) async {
  final scrollable = find.byType(Scrollable).first;
  tester.state<ScrollableState>(scrollable).position.jumpTo(0);
  await tester.pumpAndSettle();
  for (var i = 0; i < 100 && finder.hitTestable().evaluate().isEmpty; i++) {
    await tester.drag(scrollable, const Offset(0, -420));
    await tester.pumpAndSettle();
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

Future<void> flushImportDraft(WidgetTester tester) async {
  final page=find.byType(P2CsvImportPage);
  if(page.evaluate().isEmpty)return;
  final dynamic state=tester.state(page.first);
  state.draftTimer?.cancel();
  var complete=false;
  unawaited((state.saveDraft() as Future<void>).whenComplete(()=>complete=true));
  for(var i=0;i<200&&!complete;i++){
    await tester.pump();
    await tester.runAsync(()=>Future<void>.delayed(const Duration(milliseconds:10)));
  }
  await tester.pump();
  expect(complete,isTrue,reason:'Local import draft flush must finish before disposal.');
}
