import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/local_preferences.dart';
import 'package:ruqiclass_p0/local_avatar.dart';
import 'package:ruqiclass_p0/p2_effects.dart';
import 'package:ruqiclass_p0/p2_motion.dart';

void main() {
  test('old preferences keep glass enabled; new fields persist safely', () {
    final old = LocalPreferences.fromJson({
      'nickname': '原昵称',
      'avatar': 2,
      'appearance': 'system',
      'reduceMotion': false,
    });
    expect(old.frostedGlass, true);
    expect(old.avatarPhoto, isNull);
    final edited = old.copyWith(
      frostedGlass: false,
      avatarPhoto: 'avatar-123.jpg',
    );
    final roundtrip = LocalPreferences.fromJson(edited.toJson());
    expect(roundtrip.frostedGlass, false);
    expect(roundtrip.avatarPhoto, 'avatar-123.jpg');
    expect(edited.copyWith(clearAvatarPhoto: true).avatarPhoto, isNull);
    expect(
      () => old.copyWith(avatarPhoto: '../outside.jpg').validate(),
      throwsArgumentError,
    );
  });

  test(
    'import uses independent private files and cleanup never escapes directory',
    () async {
      final folder = Directory.systemTemp.createTempSync('avatar_storage_');
      final storage = LocalAvatarStorage(directory: () async => folder.path);
      final name = await storage.write(Uint8List.fromList([1, 2, 3]));
      expect(await (await storage.file(name)).readAsBytes(), [1, 2, 3]);
      await expectLater(storage.file('../outside.jpg'), throwsArgumentError);
      await storage.remove(name);
      expect(await (await storage.file(name)).exists(), false);
      folder.deleteSync();
    },
  );

  testWidgets(
    'disabled glass gives fully opaque modal background without filtering',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: P2EffectsScope(
            frostedGlass: false,
            child: Builder(
              builder: (context) => SizedBox.expand(
                child: P2LiveBackdrop(
                  animation: const AlwaysStoppedAnimation(.4),
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.byType(BackdropFilter), findsNothing);
      final box = tester.widget<ColoredBox>(
        find.byKey(const Key('p2-modal-opaque')),
      );
      expect(box.color.a, 1);
    },
  );
}
