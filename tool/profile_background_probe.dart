// Local GPU rendering fixture. The release app continues to use lib/main.dart.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:ruqiclass_p0/data/sqlite_schedule_repository.dart';
import 'package:ruqiclass_p0/p2_effects.dart';
import 'package:ruqiclass_p0/p2_my.dart';
import 'package:ruqiclass_p0/p2_store.dart';
import 'package:ruqiclass_p0/p2_theme.dart';
import 'package:ruqiclass_p0/profile_background.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  final folder = await Directory.systemTemp.createTemp('profile-seam-');
  final repo = await SqliteScheduleRepository.open(
    path: '${folder.path}/probe.db',
  );
  final store = P2Store(openRepository: () async => repo);
  await store.load();
  final recording = ui.PictureRecorder();
  final canvas = Canvas(recording);
  canvas.drawRect(
    const Rect.fromLTWH(0, 0, 1000, 700),
    Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xff5da3d6), Color(0xffa671b9), Color(0xff09164c)],
      ).createShader(const Rect.fromLTWH(0, 0, 1000, 700)),
  );
  final grid = Paint()
    ..color = Colors.white
    ..strokeWidth = 7;
  for (double x = -200; x < 1200; x += 70) {
    canvas.drawLine(Offset(x, 0), Offset(x + 200, 700), grid);
  }
  for (double y = 25; y < 700; y += 70) {
    canvas.drawLine(Offset(0, y), Offset(1000, y), grid);
  }
  final picture = recording.endRecording();
  final image = await picture.toImage(1000, 700);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  final photo = await store.avatarStorage.write(
    bytes!.buffer.asUint8List(),
    wallpaper: true,
  );
  picture.dispose();
  image.dispose();
  await store.savePreferences(
    store.preferences.copyWith(
      nickname: '衔接测试',
      profileBackgroundPhoto: photo,
      preview215Seen: 3,
    ),
  );
  runApp(_Probe(store: store));
}

class _Probe extends StatefulWidget {
  const _Probe({required this.store});
  final P2Store store;
  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe> {
  bool dark = false;
  bool isolated = false;
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: p2AppTheme(dark ? Brightness.dark : Brightness.light, 0xff8a8379),
    builder: (context, child) =>
        P2EffectsScope(frostedGlass: true, child: child!),
    home: Stack(
      children: [
        if (!isolated)
          P2ProfilePage(store: widget.store)
        else
          Scaffold(
            body: Stack(
              children: [
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: 300,
                  child: ProfileBackgroundLayer(store: widget.store),
                ),
              ],
            ),
          ),
        Positioned(
          bottom: 40,
          right: 16,
          child: Row(
            children: [
              FloatingActionButton.small(
                heroTag: 'isolate',
                onPressed: () => setState(() => isolated = !isolated),
                child: const Icon(Icons.layers_outlined),
              ),
              const SizedBox(width: 8),
              FloatingActionButton.small(
                heroTag: 'theme',
                onPressed: () => setState(() => dark = !dark),
                child: const Icon(Icons.contrast),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
