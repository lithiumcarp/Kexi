import 'package:flutter/material.dart';

import '../local_preferences.dart';
import '../p2_setup.dart' show showP2Error;
import '../p2_store.dart';
import '../p2_visual.dart';
import 'r11_tokens.dart';
import 'r11_widgets.dart';

class R11HomeSettingsPage extends StatelessWidget {
  const R11HomeSettingsPage({super.key, required this.store});
  final P2Store store;

  Future<void> _save(BuildContext context, LocalPreferences next) async {
    try {
      await store.savePreferences(next);
    } catch (error) {
      if (context.mounted) showP2Error(context, error);
    }
  }

  @override
  Widget build(BuildContext context) => P2BrandedScaffold(
    title: '主页设置',
    onBack: () => Navigator.maybePop(context),
    body: ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final preferences = store.preferences;
        final ready = !store.savingPreferences;
        final view = preferences.defaultTimetableView(
          hasPeriods: store.snapshot?.periods.isNotEmpty ?? false,
        );
        final horizontal = R11Tokens.horizontal(context);
        return P2PageList(
          padding: EdgeInsets.fromLTRB(
            horizontal,
            p2BackToolbarExtent + 8,
            horizontal,
            32,
          ),
          children: [
            const P2PageIntro(title: '主页设置'),
            const R11SectionTitle('进入 App 时打开'),
            SegmentedButton<LaunchPage>(
              key: const Key('home-launch-page'),
              showSelectedIcon: false,
              segments: [
                for (final page in LaunchPage.values)
                  ButtonSegment(value: page, label: Text(page.label)),
              ],
              selected: {preferences.launchPage},
              onSelectionChanged: ready
                  ? (value) => _save(
                      context,
                      preferences.copyWith(launchPage: value.single),
                    )
                  : null,
            ),
            const R11SectionTitle('课表默认显示'),
            SegmentedButton<TimetableView>(
              key: const Key('home-timetable-view'),
              showSelectedIcon: false,
              segments: [
                for (final item in TimetableView.values)
                  ButtonSegment(value: item, label: Text(item.label)),
              ],
              selected: {view},
              onSelectionChanged: ready
                  ? (value) => _save(
                      context,
                      preferences.copyWith(timetableView: value.single),
                    )
                  : null,
            ),
            const SizedBox(height: 24),
            R11Group(
              children: [
                SwitchListTile(
                  key: const Key('home-feature-tips'),
                  title: const Text('功能推荐'),
                  value: preferences.featureTips,
                  onChanged: ready
                      ? (value) => _save(
                          context,
                          preferences.copyWith(featureTips: value),
                        )
                      : null,
                ),
              ],
            ),
          ],
        );
      },
    ),
  );
}
