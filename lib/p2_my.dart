import 'profile_background.dart';
import 'data/shiguang_quotes_r12.dart';
import 'p2_palette.dart';
import 'p2_slider.dart';
import 'p2_slider_text.dart';

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'local_avatar.dart';
import 'p2_backup.dart';
import 'p2_timetables.dart';
import 'p2_avatar_crop.dart';
import 'local_storage.dart';

import 'domain/models.dart';
import 'domain/calendar.dart' show formatClock;
import 'domain/schedule_editing.dart';
import 'local_preferences.dart';
import 'p2_forms.dart';
import 'p2_motion.dart';
import 'p2_scroll.dart';
import 'p2_setup.dart';
import 'p2_setup_progress.dart';
import 'p2_csv_import.dart';
import 'p2_import_history.dart';
import 'p2_palette_page.dart';
import 'p2_licenses.dart';
import 'app_info.dart';
import 'kexi_app_icon.dart';
import 'p2_store.dart';
import 'p2_visual.dart';
import 'p4_reminder_page.dart';
import 'p2_quote_history.dart';
import 'p2_device_visual_card.dart';
import 'ai/ai_page.dart';
import 'home_widgets/home_widgets_page.dart';

typedef MyOpenPage = Future<void> Function(Widget page);

const _avatarIcons = [
  Icons.person_rounded,
  Icons.auto_stories_rounded,
  Icons.school_rounded,
  Icons.spa_rounded,
  Icons.pets_rounded,
  Icons.rocket_launch_rounded,
];
const _avatarColors = [
  Color(0xFF719FEB),
  Color(0xFF9097D9),
  Color(0xFF73AFB1),
  Color(0xFF7BAD92),
  Color(0xFFC994AA),
  Color(0xFFC8A179),
];

class P2LocalAvatar extends StatelessWidget {
  const P2LocalAvatar({
    super.key,
    required this.index,
    this.size = 72,
    this.photo,
    this.storage,
    this.preview,
  });
  final int index;
  final double size;
  final String? photo;
  final LocalAvatarStorage? storage;
  final Uint8List? preview;
  Widget _picture(ImageProvider provider) => ClipOval(
    child: Image(
      image: provider,
      width: size,
      height: size,
      fit: BoxFit.cover,
      frameBuilder: (context, child, frame, synchronous) => frame == null
          ? Icon(_avatarIcons[index], color: Colors.white, size: size * .48)
          : child,
      errorBuilder: (context, error, stack) =>
          Icon(_avatarIcons[index], color: Colors.white, size: size * .48),
    ),
  );
  Widget _content() {
    if (preview != null) return _picture(MemoryImage(preview!));
    if (photo != null && storage != null) {
      final cached = storage!.cachedFile(photo!);
      if (cached != null) return _picture(FileImage(cached));
      return FutureBuilder<File>(
        future: storage!.file(photo!),
        builder: (context, snapshot) => snapshot.hasData
            ? _picture(FileImage(snapshot.data!))
            : Icon(_avatarIcons[index], color: Colors.white, size: size * .48),
      );
    }
    return Icon(_avatarIcons[index], color: Colors.white, size: size * .48);
  }

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          _avatarColors[index].withValues(alpha: .65),
          _avatarColors[index],
        ],
      ),
      border: Border.all(color: Colors.white.withValues(alpha: .75), width: 3),
      boxShadow: [
        BoxShadow(
          color: _avatarColors[index].withValues(alpha: .18),
          blurRadius: 16,
          offset: const Offset(0, 5),
        ),
      ],
    ),
    child: _content(),
  );
}

class _Surface extends StatelessWidget {
  const _Surface({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(17),
    this.frosted = false,
  });
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;
  final bool frosted;
  @override
  Widget build(BuildContext context) {
    final surface = Material(
      color: frosted ? Colors.transparent : P2Palette.of(context).surface,
      borderRadius: BorderRadius.circular(19),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(19),
        child: Padding(padding: padding, child: child),
      ),
    );
    return frosted
        ? ProfileFrostedSurface(radius: 19, isCard: true, child: surface)
        : surface;
  }
}

class _ModuleTile extends StatelessWidget {
  const _ModuleTile({
    super.key,
    required this.title,
    this.subtitle,
    this.value,
    required this.icon,
    required this.onTap,
  });
  final String title;
  final String? subtitle, value;
  final IconData icon;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => P2SettingsRow(
    title: title,
    subtitle: subtitle,
    value: value,
    icon: icon,
    onTap: onTap,
  );
}

class P2MyContent extends StatelessWidget {
  final int? currentWeek;
  const P2MyContent({
    super.key,
    required this.store,
    required this.openPage,
    this.currentWeek,
  });
  final P2Store store;
  final MyOpenPage openPage;
  @override
  Widget build(BuildContext context) {
    final schedule = store.snapshot!;
    final preferences = store.preferences;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const P2PageIntro(
          eyebrow: '',
          title: '我的',
          description: '',
          primary: true,
        ),
        const SizedBox(height: 18),
        P2FormSection(
          child: Column(
            children: [
              P2PressFeedback(
                child: _Surface(
                  padding: EdgeInsets.zero,
                  onTap: () => openPage(P2ProfilePage(store: store)),
                  child: Row(
                    key: const Key('my-profile'),
                    children: [
                      HeroMode(
                        enabled: !MediaQuery.disableAnimationsOf(context),
                        child: Hero(
                          tag: 'local-profile-avatar',
                          child: P2LocalAvatar(
                            index: preferences.avatar,
                            size: 56,
                            photo: preferences.avatarPhoto,
                            storage: store.avatarStorage,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              preferences.nickname.isEmpty
                                  ? '我的课汐'
                                  : preferences.nickname,
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              store.preferencesError == null
                                  ? (preferences.signature.trim().isEmpty
                                        ? '每一天，都有自己的节奏'
                                        : preferences.signature)
                                  : '本地资料暂无法读取',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                height: 1.5,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        key: const Key('my-edit-profile'),
                        tooltip: '编辑头像与昵称',
                        onPressed: () => openPage(P2ProfilePage(store: store)),
                        icon: const Icon(Icons.edit_outlined, size: 20),
                        constraints: const BoxConstraints(
                          minWidth: 48,
                          minHeight: 48,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const Divider(height: 24),
              _Surface(
                padding: EdgeInsets.zero,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _Stat(
                            value: currentWeek?.toString() ?? '—',
                            label: '当前教学周',
                          ),
                        ),
                        Container(
                          height: 30,
                          width: 1,
                          color: Theme.of(context).dividerColor
                              .withValues(alpha: .25),
                        ),
                        Expanded(
                          child: _Stat(
                            value: '${schedule.courses.length}',
                            label: '门课程',
                          ),
                        ),
                        Container(
                          height: 30,
                          width: 1,
                          color: Theme.of(context).dividerColor
                              .withValues(alpha: .25),
                        ),
                        Expanded(
                          child: _Stat(
                            value:
                                '${schedule.rules.length + schedule.additions.length}',
                            label: '上课安排',
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 26),
        Text(
          '我的安排',
          style: TextStyle(
            fontSize: 12,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 9),
        _ModuleGroup(
          children: [
            _ModuleTile(
              key: const Key('my-course-management'),
              title: '课程管理',
              value: '${schedule.courses.length} 门课程',
              icon: Icons.collections_bookmark_outlined,
              onTap: () => openPage(
                P2CourseManagementPage(store: store, openPage: openPage),
              ),
            ),
            _ModuleTile(
              key: const Key('my-settings'),
              title: '设置',
              icon: Icons.tune_rounded,
              onTap: () =>
                  openPage(P2SettingsPage(store: store, openPage: openPage)),
            ),
            _ModuleTile(
              key: const Key('my-about'),
              title: '关于',
              value: kexiAppVersion,
              icon: Icons.info_outline_rounded,
              onTap: () => openPage(P2AboutPage(store: store)),
            ),
          ],
        ),
      ],
    );
  }
}

class _ModuleGroup extends StatelessWidget {
  const _ModuleGroup({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(20),
    child: ColoredBox(
      color: P2Palette.of(context).surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: Divider(height: 1),
              ),
            children[i],
          ],
        ],
      ),
    ),
  );
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});
  final String value;
  final String label;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text(
        value,
        style: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w600,
          color: Theme.of(context).colorScheme.onSurface,
        ),
      ),
      const SizedBox(height: 4),
      Text(
        label,
        style: TextStyle(
          fontSize: 12,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    ],
  );
}

class _MyPage extends StatelessWidget {
  const _MyPage({
    required this.title,
    this.description = '',
    required this.children,
    this.onBack,
    this.leading,
    this.background,
    this.clearHeaderBackground = false,
  });
  final Widget? background;
  final bool clearHeaderBackground;
  final Widget? leading;
  final String title;
  final String description;
  final List<Widget> children;
  final VoidCallback? onBack;
  @override
  Widget build(BuildContext context) => P2BrandedScaffold(
    title: title,
    clearHeaderBackground: clearHeaderBackground,
    topBackground: background,
    onBack: onBack ?? () => Navigator.maybePop(context),
    body: Stack(
      fit: StackFit.expand,
      children: [
        P2PageList(
          padding: const EdgeInsets.fromLTRB(
            18,
            p2BackToolbarExtent + 8,
            18,
            36,
          ),
          children: [
            ?leading,
            P2PageIntro(
              eyebrow: 'MY SPACE',
              title: title,
              description: description,
            ),
            const SizedBox(height: 20),
            ...children,
          ],
        ),
      ],
    ),
  );
}

class P2ProfilePage extends StatefulWidget {
  const P2ProfilePage({
    super.key,
    required this.store,
    this.onboarding = false,
    this.onSkip,
    this.onSetupBack,
  });
  final P2Store store;
  final bool onboarding;
  final Future<void> Function()? onSkip;
  final VoidCallback? onSetupBack;
  @override
  State<P2ProfilePage> createState() => _P2ProfilePageState();
}

class _P2ProfilePageState extends State<P2ProfilePage> {
  final _coverPull = ValueNotifier<double>(0);
  late final _nickname = TextEditingController(
    text: widget.store.preferences.nickname,
  );
  late final _signature = TextEditingController(
    text: widget.store.preferences.signature,
  );
  late int _avatar = widget.store.preferences.avatar;
  final _form = GlobalKey<FormState>();
  bool _saving = false;
  bool _picking = false;
  late String? _photo = widget.store.preferences.avatarPhoto;
  Uint8List? _preview;
  Future<void> _pick() async {
    if (_saving || _picking) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _picking = true);
    try {
      final bytes = await widget.store.avatarStorage.pick();
      if (mounted && bytes != null) {
        final cropped = await Navigator.of(context).push<Uint8List>(
          MaterialPageRoute(
            builder: (_) => P2AvatarCropPage(
              bytes: bytes,
              storage: widget.store.avatarStorage,
            ),
          ),
        );
        if (!mounted || cropped == null) return;
        setState(() {
          _preview = cropped;
          _photo = null;
        });
      }
    } catch (error) {
      if (mounted) showP2Error(context, error);
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  @override
  void dispose() {
    _coverPull.dispose();
    _nickname.dispose();
    _signature.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || _picking || !_form.currentState!.validate()) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _saving = true);
    String? imported;
    final previousPhoto = widget.store.preferences.avatarPhoto;
    try {
      if (_preview != null) {
        imported = await widget.store.avatarStorage.write(_preview!);
      }
      await widget.store.savePreferences(
        widget.store.preferences.copyWith(
          nickname: _nickname.text.trim(),
          signature: _signature.text.trim(),
          avatar: _avatar,
          avatarPhoto: imported ?? _photo,
          clearAvatarPhoto: imported == null && _photo == null,
          optionalSetupStage: widget.onboarding
              ? OptionalSetupStage.done
              : widget.store.preferences.optionalSetupStage,
        ),
      );
      final savedPhoto = imported ?? _photo;
      imported = null; // The committed file belongs to the saved profile now.
      if (previousPhoto != savedPhoto) {
        await widget.store.avatarStorage.remove(previousPhoto);
      }
      if (!mounted) return;
      widget.store.announceSaved(message: '个人资料已保存');
      if (!widget.onboarding) Navigator.pop(context, true);
    } catch (error) {
      await widget.store.avatarStorage.remove(imported);
      if (mounted) showP2Error(context, error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _skip() async {
    if (_saving || _picking) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _saving = true);
    try {
      await widget.onSkip?.call();
    } catch (error) {
      if (mounted) showP2Error(context, error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.store,
    builder: (context, _) => NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification.depth == 0 &&
            notification.metrics.axis == Axis.vertical) {
          // The scroll position supplies the same spring for image and content.
          // Updates repaint the bounded cover only; the form is not rebuilt.
          final pull =
              (notification.metrics.minScrollExtent -
                      notification.metrics.pixels)
                  .clamp(0.0, double.infinity);
          _coverPull.value =
              widget.store.preferences.profileBackgroundPhoto == null
              ? 0
              : pull;
        }
        return false;
      },
      child: ScrollConfiguration(
        behavior: const P2ScrollBehavior(),
        child: _MyPage(
          clearHeaderBackground:
              widget.store.preferences.profileBackgroundPhoto != null,
          title: widget.onboarding ? '个人资料设置' : '个人资料',
          background: ProfileBackgroundLayer(
            store: widget.store,
            pullDistance: _coverPull,
          ),
          onBack: widget.onboarding
              ? () {
                  if (!_saving && !_picking) widget.onSetupBack?.call();
                }
              : null,
          description: '',
          leading: widget.onboarding ? const P2SetupProgress(step: 4) : null,
          children: [
            if (widget.onboarding)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  key: const Key('setup-profile-skip'),
                  onPressed: _saving || _picking ? null : _skip,
                  child: const Text('暂时跳过'),
                ),
              ),
            if (widget.store.preferencesError != null)
              const Text('原有个人资料已保留，请返回设置重试读取后再编辑。'),
            ProfileBackgroundPicker(store: widget.store),
            const SizedBox(height: 14),
            _Surface(
              frosted: widget.store.preferences.profileBackgroundPhoto != null,
              child: Column(
                children: [
                  HeroMode(
                    enabled: !MediaQuery.disableAnimationsOf(context),
                    child: Hero(
                      tag: 'local-profile-avatar',
                      child: P2LocalAvatar(
                        index: _avatar,
                        size: widget.onboarding ? 64 : 80,
                        photo: _photo,
                        storage: widget.store.avatarStorage,
                        preview: _preview,
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Form(
                    key: _form,
                    child: TextFormField(
                      key: const Key('profile-nickname'),
                      controller: _nickname,
                      enabled: !_saving,
                      maxLength: 24,
                      textInputAction: TextInputAction.done,
                      decoration: const InputDecoration(
                        labelText: '昵称',
                        hintText: '怎么称呼你？',
                        helperText: '留空时显示“我的课汐”',
                      ),
                      validator: (text) => (text ?? '').trim().runes.length > 24
                          ? '昵称请控制在 24 个字符以内'
                          : null,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    key: const Key('profile-signature'),
                    controller: _signature,
                    enabled: !_saving,
                    minLines: 1,
                    maxLines: 3,
                    maxLength: 80,
                    decoration: const InputDecoration(
                      labelText: '个性签名（选填）',
                      helperText: '留空时显示“每一天，都有自己的节奏”',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            ProfileFrostedSurface(
              enabled: widget.store.preferences.profileBackgroundPhoto != null,
              child: OutlinedButton.icon(
                key: const Key('profile-pick-photo'),
                style: widget.store.preferences.profileBackgroundPhoto != null
                    ? ProfileFrostedSurface.buttonStyle
                    : null,
                onPressed:
                    _saving || _picking || widget.store.preferencesError != null
                    ? null
                    : _pick,
                icon: const Icon(Icons.photo_library_outlined),
                label: Text(_picking ? '正在读取图片…' : '从相册选择头像'),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              '选择头像',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: List.generate(
                LocalPreferences.avatarCount,
                (index) => Semantics(
                  label: '头像 ${index + 1}',
                  selected:
                      _avatar == index && _photo == null && _preview == null,
                  button: true,
                  child: P2PressFeedback(
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        key: Key('avatar-$index'),
                        borderRadius: BorderRadius.circular(22),
                        onTap: _saving || _picking
                            ? null
                            : () => setState(() {
                                _avatar = index;
                                _photo = null;
                                _preview = null;
                              }),
                        child: AnimatedContainer(
                          duration: MediaQuery.disableAnimationsOf(context)
                              ? Duration.zero
                              : P2Motion.enter,
                          curve: P2Motion.glide,
                          padding: const EdgeInsets.all(7),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(22),
                            color: Theme.of(context).colorScheme.primary
                                .withValues(
                                  alpha:
                                      _avatar == index &&
                                          _photo == null &&
                                          _preview == null
                                      ? .12
                                      : 0,
                                ),
                            border: Border.all(
                              width: 2,
                              color:
                                  _avatar == index &&
                                      _photo == null &&
                                      _preview == null
                                  ? Theme.of(context).colorScheme.primary
                                  : Colors.transparent,
                            ),
                          ),
                          child: P2LocalAvatar(index: index, size: 58),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),
            FilledButton(
              key: const Key('profile-save'),
              onPressed:
                  _saving || _picking || widget.store.preferencesError != null
                  ? null
                  : _save,
              child: Text(
                _saving
                    ? '保存中…'
                    : widget.onboarding
                    ? '保存资料 · 开始使用'
                    : '保存个人资料',
              ),
            ),
            if (widget.onboarding) ...[
              const SizedBox(height: 8),
              TextButton(
                key: const Key('setup-profile-skip-bottom'),
                onPressed: _saving || _picking ? null : _skip,
                child: const Text('暂时跳过 · 开始使用'),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

String _glassLevelName(FrostedGlassLevel level) => switch (level) {
  FrostedGlassLevel.low => '通透',
  FrostedGlassLevel.medium => '标准',
  FrostedGlassLevel.high => '浓郁',
};

/// Keep a drag local; commit once on release through the existing save path.
class _GlassLevelSlider extends StatefulWidget {
  const _GlassLevelSlider({
    required this.value,
    required this.enabled,
    required this.onCommit,
    this.title = '高斯模糊浓度',
    this.keyName = 'glass-level-slider',
  });
  final FrostedGlassLevel value;
  final bool enabled;
  final String title, keyName;
  final Future<void> Function(FrostedGlassLevel) onCommit;

  @override
  State<_GlassLevelSlider> createState() => _GlassLevelSliderState();
}

class _GlassLevelSliderState extends State<_GlassLevelSlider> {
  double? _draft;
  bool _saving = false;

  @override
  void didUpdateWidget(covariant _GlassLevelSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_saving && (!widget.enabled || widget.value != oldWidget.value)) {
      _draft = null;
    }
  }

  Future<void> _commit(double value) async {
    if (!widget.enabled || _saving) return;
    final level = FrostedGlassLevel.values[value.round()];
    if (level == widget.value) {
      setState(() => _draft = null);
      return;
    }
    setState(() {
      _draft = value;
      _saving = true;
    });
    try {
      await widget.onCommit(level);
    } finally {
      if (mounted) {
        // On failure the parent still has the previous, actually saved value.
        setState(() {
          _draft = null;
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final value = _draft ?? widget.value.index.toDouble();
    final enabled = widget.enabled && !_saving;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(widget.title, style: const TextStyle(fontSize: 13)),
            ),
            SizedBox(
              width: 72,
              child: P2SliderText(
                _glassLevelName(FrostedGlassLevel.values[value.round()]),
                align: TextAlign.right,
                style: TextStyle(
                  fontSize: 13,
                  color: P2Palette.of(context).primary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        Semantics(
          label: widget.title,
          child: P2Slider(
            sliderKey: Key(widget.keyName),
            min: 0,
            max: 2,
            divisions: 2,
            stopLabels: [
              for (final level in FrostedGlassLevel.values)
                _glassLevelName(level),
            ],
            value: value,
            label: _glassLevelName(FrostedGlassLevel.values[value.round()]),
            semanticFormatterCallback: (v) =>
                _glassLevelName(FrostedGlassLevel.values[v.round()]),
            onChanged: enabled ? (v) => setState(() => _draft = v) : null,
            onChangeEnd: enabled ? _commit : null,
          ),
        ),
      ],
    );
  }
}

class _SettingsHeading extends StatelessWidget {
  const _SettingsHeading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 0, 4, 9),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );
}

class P2SettingsPage extends StatelessWidget {
  const P2SettingsPage({
    super.key,
    required this.store,
    required this.openPage,
  });
  final P2Store store;
  final MyOpenPage openPage;
  String get _reminderValue {
    if (!store.preferences.remindersEnabled) return '已关闭';
    final status = store.reminderStatus;
    if (status != null && !status.supported) return '当前不可用';
    if (store.reminderError != null || status?.error != null) return '待检查';
    if (status == null) return '待检查';
    if (!status.notificationsAllowed) return '未允许通知';
    if (!status.sourceValid) return '待同步';
    return status.checkNeeded ? '待检查' : '已开启';
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: store,
    builder: (context, _) {
      final preferences = store.preferences;
      return _MyPage(
        title: '设置',
        children: [
          const _SettingsHeading('学习安排'),
          _ModuleGroup(
            children: [
              _ModuleTile(
                key: const Key('settings-periods'),
                title: '学校作息',
                value: '${store.snapshot!.periods.length} 个课时',
                icon: Icons.schedule_rounded,
                onTap: () => openPage(P2TimesPage(store: store)),
              ),
              _ModuleTile(
                key: const Key('settings-reminders'),
                title: '提醒与实时状态',
                value: _reminderValue,
                icon: Icons.notifications_none_rounded,
                onTap: () => openPage(P4ReminderPage(store: store)),
              ),
            ],
          ),
          const SizedBox(height: 24),
          const _SettingsHeading('外观与辅助'),
          _ModuleGroup(
            children: [
              Semantics(
                container: true,
                child: _ModuleTile(
                  key: const Key('settings-visual-haptics'),
                  title: '视觉与触感',
                  icon: Icons.palette_outlined,
                  onTap: () => openPage(
                    P2VisualSettingsPage(store: store, openPage: openPage),
                  ),
                ),
              ),
              _ModuleTile(
                key: const Key('settings-shiguang'),
                title: '拾光一语',
                value: store.preferences.quotesEnabled
                    ? '${store.preferences.quoteCadence.label}换句'
                    : '已关闭',
                icon: Icons.format_quote_rounded,
                onTap: () => openPage(P2QuoteSettingsPage(store: store)),
              ),
              _ModuleTile(
                title: 'AI助手设置',
                icon: Icons.auto_awesome_outlined,
                onTap: () => openPage(AiSettingsPage(ai: store.ai)),
              ),
              _ModuleTile(
                key: const Key('settings-home-widgets'),
                title: '桌面小组件',
                icon: Icons.widgets_outlined,
                onTap: () => openPage(
                  HomeWidgetsPage(prepare: store.refreshHomeWidgets),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          const _SettingsHeading('数据与关于'),
          _ModuleGroup(
            children: [
              _ModuleTile(
                key: const Key('settings-storage'),
                title: '存储管理',
                icon: Icons.storage_rounded,
                onTap: () => openPage(P2StoragePage(store: store)),
              ),
              _ModuleTile(
                key: const Key('settings-backup'),
                title: '课表备份',
                icon: Icons.save_alt_rounded,
                onTap: () => openPage(P2BackupPage(store: store)),
              ),
              if (preferences.developerMode) ...[
                _ModuleTile(
                  key: const Key('settings-developer'),
                  title: '开发者选项',
                  subtitle: preferences.quoteLimitDisabled
                      ? '手动换句限制已解除'
                      : '调整开发与测试选项',
                  icon: Icons.developer_mode_rounded,
                  onTap: () => openPage(P2DeveloperSettingsPage(store: store)),
                ),
              ],
            ],
          ),
          const SizedBox(height: 18),
          if (store.preferencesError != null) ...[
            const Text('本地资料读取失败，原文件已保留，课表仍可使用。'),
            OutlinedButton(
              onPressed: store.savingPreferences
                  ? null
                  : store.retryPreferences,
              child: const Text('重试读取'),
            ),
            const SizedBox(height: 18),
          ],
        ],
      );
    },
  );
}

class P2VisualSettingsPage extends StatelessWidget {
  const P2VisualSettingsPage({
    super.key,
    required this.store,
    required this.openPage,
  });
  final P2Store store;
  final MyOpenPage openPage;
  Future<void> _save(BuildContext context, LocalPreferences value) async {
    try {
      await store.savePreferences(value);
      if (context.mounted) {
        store.haptics.selection(enabled: store.preferences.hapticFeedback);
      }
    } catch (error) {
      if (context.mounted) showP2Error(context, error);
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: store,
    builder: (context, _) {
      final preferences = store.preferences;
      final enabled =
          !store.savingPreferences && store.preferencesError == null;
      return _MyPage(
        title: '视觉与触感',
        children: [
          P2DeviceVisualCard(
            preferences: preferences,
            onSelect: (preset) {
              if (enabled) _save(context, preset.apply(preferences));
            },
          ),
          const SizedBox(height: 16),
          _Surface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '明暗',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final entry in const {
                      AppAppearance.system: '跟随系统',
                      AppAppearance.light: '浅色',
                      AppAppearance.dark: '深色',
                    }.entries)
                      ChoiceChip(
                        key: Key('appearance-${entry.key.name}'),
                        label: Text(entry.value),
                        selected: preferences.appearance == entry.key,
                        onSelected: enabled
                            ? (selected) {
                                if (!selected ||
                                    preferences.appearance == entry.key) {
                                  return;
                                }
                                _save(
                                  context,
                                  preferences.copyWith(appearance: entry.key),
                                );
                              }
                            : null,
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Semantics(
                  container: true,
                  child: _ModuleTile(
                    key: const Key('settings-materials'),
                    title: '高级材质',
                    value: !preferences.frostedGlass
                        ? '已关闭'
                        : preferences.liquidGlass
                        ? '液态玻璃'
                        : '高斯模糊',
                    icon: Icons.blur_on_rounded,
                    onTap: () => openPage(P2MaterialSettingsPage(store: store)),
                  ),
                ),
                const SizedBox(height: 8),
                Semantics(
                  container: true,
                  child: _ModuleTile(
                    key: const Key('settings-background-palette'),
                    title: '背景配色',
                    icon: Icons.palette_outlined,
                    onTap: () => openPage(P2PalettePage(store: store)),
                  ),
                ),
                const SizedBox(height: 8),
                SwitchListTile.adaptive(
                  key: const Key('settings-reduce-motion'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('减少动画', style: TextStyle(fontSize: 15)),
                  value: preferences.reduceMotion,
                  onChanged: enabled
                      ? (value) => _save(
                          context,
                          preferences.copyWith(reduceMotion: value),
                        )
                      : null,
                ),
                const SizedBox(height: 8),
                SwitchListTile.adaptive(
                  key: const Key('settings-haptic-feedback'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('操作触感', style: TextStyle(fontSize: 15)),
                  value: preferences.hapticFeedback,
                  onChanged: enabled
                      ? (value) => _save(
                          context,
                          preferences.copyWith(hapticFeedback: value),
                        )
                      : null,
                ),
              ],
            ),
          ),
        ],
      );
    },
  );
}

class P2MaterialSettingsPage extends StatelessWidget {
  const P2MaterialSettingsPage({super.key, required this.store});
  final P2Store store;
  Future<void> _save(BuildContext context, LocalPreferences value) async {
    try {
      await store.savePreferences(value);
      if (context.mounted) {
        store.haptics.selection(enabled: store.preferences.hapticFeedback);
      }
    } catch (error) {
      if (context.mounted) showP2Error(context, error);
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: store,
    builder: (context, _) {
      final preferences = store.preferences;
      final enabled =
          !store.savingPreferences && store.preferencesError == null;
      return _MyPage(
        title: '高级材质',
        children: [
          _Surface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SwitchListTile.adaptive(
                  key: const Key('settings-frosted-glass'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('高级材质', style: TextStyle(fontSize: 15)),
                  value: preferences.frostedGlass,
                  onChanged: enabled
                      ? (value) => _save(
                          context,
                          preferences.copyWith(frostedGlass: value),
                        )
                      : null,
                ),
                SwitchListTile.adaptive(
                  key: const Key('settings-liquid-glass'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('液态玻璃', style: TextStyle(fontSize: 15)),
                  subtitle: !preferences.frostedGlass
                      ? const Text('先开启高级材质', style: TextStyle(fontSize: 12))
                      : null,
                  value: preferences.liquidGlass,
                  onChanged: enabled && preferences.frostedGlass
                      ? (value) => _save(
                          context,
                          preferences.copyWith(liquidGlass: value),
                        )
                      : null,
                ),
                P2Reveal(
                  open: preferences.frostedGlass,
                  child: SizedBox(
                    width: double.infinity,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 8, bottom: 12),
                      child: _GlassLevelSlider(
                        value: preferences.glassLevel,
                        enabled: enabled,
                        onCommit: (level) => _save(
                          context,
                          preferences.copyWith(glassLevel: level),
                        ),
                      ),
                    ),
                  ),
                ),
                P2Reveal(
                  open: preferences.frostedGlass,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 8, bottom: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '高斯模糊质量',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        RadioGroup<GaussianQuality>(
                          groupValue: preferences.gaussianQuality,
                          onChanged: (value) {
                            if (enabled &&
                                preferences.frostedGlass &&
                                value != null) {
                              _save(
                                context,
                                preferences.copyWith(gaussianQuality: value),
                              );
                            }
                          },
                          child: Column(
                            children: [
                              RadioListTile<GaussianQuality>(
                                key: const Key('gaussian-quality-high'),
                                contentPadding: EdgeInsets.zero,
                                enabled: enabled && preferences.frostedGlass,
                                value: GaussianQuality.high,
                                title: const Text(
                                  '高质量',
                                  style: TextStyle(fontSize: 15),
                                ),
                              ),
                              RadioListTile<GaussianQuality>(
                                key: const Key('gaussian-quality-standard'),
                                contentPadding: EdgeInsets.zero,
                                enabled: enabled && preferences.frostedGlass,
                                value: GaussianQuality.standard,
                                title: const Text(
                                  '标准',
                                  style: TextStyle(fontSize: 15),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                P2Reveal(
                  open: preferences.frostedGlass && preferences.liquidGlass,
                  child: SizedBox(
                    width: double.infinity,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 8, bottom: 12),
                      child: _GlassLevelSlider(
                        title: '液态玻璃浓度',
                        keyName: 'liquid-level-slider',
                        value: preferences.liquidLevel,
                        enabled: enabled,
                        onCommit: (level) => _save(
                          context,
                          preferences.copyWith(liquidLevel: level),
                        ),
                      ),
                    ),
                  ),
                ),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  expansionAnimationStyle:
                      MediaQuery.disableAnimationsOf(context)
                      ? AnimationStyle.noAnimation
                      : null,
                  title: const Text('材质说明', style: TextStyle(fontSize: 13)),
                  children: const [
                    Padding(
                      padding: EdgeInsets.only(bottom: 16),
                      child: Text(
                        '高级材质启用背景模糊；液态玻璃增加折射与光泽。高质量模糊保留更细腻的渐变与背景细节，处理开销较高；标准兼顾清晰与流畅。',
                        style: TextStyle(fontSize: 13, height: 1.6),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      );
    },
  );
}

class P2QuoteSettingsPage extends StatelessWidget {
  const P2QuoteSettingsPage({super.key, required this.store});
  final P2Store store;
  Future<void> _save(BuildContext context, LocalPreferences value) async {
    try {
      await store.savePreferences(value);
      if (context.mounted) {
        store.haptics.selection(enabled: store.preferences.hapticFeedback);
      }
    } catch (error) {
      if (context.mounted) showP2Error(context, error);
    }
  }

  Future<void> _retry(BuildContext context) async {
    try {
      await store.refreshQuote(manual: true);
    } catch (error) {
      if (context.mounted) showP2Error(context, error);
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: store,
    builder: (context, _) {
      final preferences = store.preferences;
      final enabled =
          !store.savingPreferences && store.preferencesError == null;
      return _MyPage(
        title: '拾光一语',
        description: preferences.quoteLimitDisabled
            ? '让一句话，陪你开启今天。开发者设置已解除手动换句限制。'
            : '让一句话，陪你开启今天。手动换句每天最多 10 次。',
        children: [
          _Surface(
            child: SwitchListTile.adaptive(
              key: const Key('quotes-enabled'),
              contentPadding: EdgeInsets.zero,
              title: const Text('开启拾光一语', style: TextStyle(fontSize: 15)),
              subtitle: const Text(
                '关闭后显示「今天，心里有数」',
                style: TextStyle(fontSize: 12),
              ),
              value: preferences.quotesEnabled,
              onChanged: enabled
                  ? (value) => _save(
                      context,
                      store.preferences.copyWith(quotesEnabled: value),
                    )
                  : null,
            ),
          ),
          const SizedBox(height: 18),
          _Surface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '句子切换',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                RadioGroup<QuoteCadence>(
                  groupValue: preferences.quoteCadence,
                  onChanged: (value) {
                    if (enabled &&
                        value != null &&
                        value != preferences.quoteCadence) {
                      _save(
                        context,
                        store.preferences.copyWith(quoteCadence: value),
                      );
                    }
                  },
                  child: Column(
                    children: [
                      for (final cadence in QuoteCadence.values)
                        RadioListTile<QuoteCadence>(
                          key: Key('quote-cadence-${cadence.name}'),
                          value: cadence,
                          enabled: enabled && preferences.quotesEnabled,
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            cadence.label,
                            style: const TextStyle(fontSize: 14),
                          ),
                          subtitle: Text(switch (cadence) {
                            QuoteCadence.daily => '按本地日期，每天换一句',
                            QuoteCadence.halfDay => '按本地时间，在 00:00 和 12:00 换一句',
                            QuoteCadence.weekly => '每周一换一句',
                            QuoteCadence.appEntry => '启动或从后台返回时换一句，切换页面不换句',
                          }, style: const TextStyle(fontSize: 12, height: 1.5)),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          _Surface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '想看的类别',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  '关掉的类别不会出现在首页，记录里仍可查看',
                  style: TextStyle(
                    fontSize: 12,
                    color: P2Palette.of(context).muted,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final category in quoteCategoryOrder)
                      FilterChip(
                        key: Key('quote-category-$category'),
                        label: Text(
                          '$category · ${allShiguangQuotes.where((q) => (q.game != null ? '游戏文学精选' : q.category) == category).length}',
                        ),
                        selected: !preferences.quoteMutedCategories.contains(
                          category,
                        ),
                        onSelected: enabled && preferences.quotesEnabled
                            ? (on) {
                                final muted = {
                                  ...preferences.quoteMutedCategories,
                                };
                                on
                                    ? muted.remove(category)
                                    : muted.add(category);
                                if (muted.length >= quoteCategoryOrder.length) {
                                  showP2Error(context, '至少保留一个类别');
                                  return;
                                }
                                _save(
                                  context,
                                  store.preferences.copyWith(
                                    quoteMutedCategories: List.unmodifiable(
                                      muted,
                                    ),
                                  ),
                                );
                              }
                            : null,
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          _Surface(
            child: ListTile(
              key: const Key('settings-quote-history'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.auto_stories_rounded),
              title: const Text('拾光记录'),
              subtitle: Text(
                '已解锁 ${store.unlockedQuotes.length} / ${store.totalQuotes} 句',
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => openP2QuoteHistory(context, store),
            ),
          ),
          if (store.quoteError != null) ...[
            const SizedBox(height: 18),
            const Text('句子暂未更新，已保留原有内容。请稍后重试。'),
            TextButton(
              onPressed: enabled && preferences.quotesEnabled
                  ? () => _retry(context)
                  : null,
              child: const Text('重试更新'),
            ),
          ],
        ],
      );
    },
  );
}

class P2StoragePage extends StatefulWidget {
  const P2StoragePage({super.key, required this.store, this.storage});
  final P2Store store;
  final LocalStorage? storage;
  @override
  State<P2StoragePage> createState() => _P2StoragePageState();
}

class _P2StoragePageState extends State<P2StoragePage> {
  late final _storage = widget.storage ?? LocalStorage();
  StorageUsage? _usage;
  Object? _error;
  String? _notice;
  bool _loading = false;
  bool _clearing = false;
  bool get _busy => _loading || _clearing;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_busy) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final usage = await _storage.read();
      if (mounted) setState(() => _usage = usage);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error;
          _usage = null;
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _clear() async {
    if (_busy) return;
    setState(() {
      _clearing = true;
      _error = null;
      _notice = null;
    });
    try {
      final result = await _storage.clearCache();
      if (!mounted) return;
      // Drop cached image decodes too; persistent avatar files remain intact.
      PaintingBinding.instance.imageCache.clear();
      setState(() {
        _notice = result.failures > 0
            ? '已清理 ${storageSize(result.removedBytes)}，部分缓存暂时无法清理。'
            : '已清理 ${storageSize(result.removedBytes)} 缓存';
        if (result.retainedBytes > 0) {
          _notice =
              '$_notice\n已安全保留 ${storageSize(result.retainedBytes)} 近期文件、工作文件或运行缓存。';
        }
      });
      if (result.failures == 0 && result.removedBytes > 0) {
        widget.store.haptics.confirmed(
          enabled: widget.store.preferences.hapticFeedback,
        );
      }
      final usage = await _storage.read();
      if (mounted) setState(() => _usage = usage);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error;
          if (_notice != null) _usage = null;
        });
      }
    } finally {
      if (mounted) setState(() => _clearing = false);
    }
  }

  Widget _row(String label, int? bytes, {String? detail, Key? key}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (detail != null) ...[
                const SizedBox(height: 3),
                Text(detail, style: const TextStyle(fontSize: 12, height: 1.5)),
              ],
            ],
          ),
        ),
        const SizedBox(width: 12),
        Text(
          bytes == null ? '未提供' : storageSize(bytes),
          key: key,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final usage = _usage;
    return _MyPage(
      title: '存储管理',
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: OutlinedButton.icon(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => P2ImportSupportPage(store: widget.store),
              ),
            ),
            icon: const Icon(Icons.folder_copy_outlined),
            label: const Text('导入草稿、格式记忆与导入记录'),
          ),
        ),
        _Surface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                usage?.estimated == true ? '可读取文件合计' : '系统统计占用',
                style: const TextStyle(fontSize: 14),
              ),
              const SizedBox(height: 8),
              Text(
                usage == null ? '—' : storageSize(usage.totalBytes),
                key: const Key('storage-total'),
                style: const TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                usage?.estimated == true
                    ? '文件长度估算 · 系统占用统计暂不可用'
                    : 'Android 应用与数据占用合计，数据已包含系统缓存',
                style: const TextStyle(fontSize: 12, height: 1.5),
              ),
              if (usage != null) ...[
                const SizedBox(height: 10),
                Text(
                  '可清理 ${usage.clearableCacheBytes == null ? '—' : storageSize(usage.clearableCacheBytes!)} · 仅清理超过 24 小时的普通缓存',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              OutlinedButton.icon(
                key: const Key('storage-refresh'),
                onPressed: _busy ? null : _load,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('刷新统计'),
              ),
              if (_busy) ...[
                const SizedBox(height: 12),
                const LinearProgressIndicator(),
              ],
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _notice == null
                      ? '暂时无法读取或清理存储，请刷新重试。'
                      : '缓存操作已完成，但统计刷新失败，请重试。',
                  key: const Key('storage-error'),
                  style: const TextStyle(fontSize: 13, height: 1.5),
                ),
              ],
            ],
          ),
        ),
        if (usage != null) ...[
          const SizedBox(height: 18),
          _Surface(
            padding: EdgeInsets.zero,
            child: ExpansionTile(
              key: const Key('storage-details'),
              title: const Text('文件实测详情'),
              initiallyExpanded: false,
              childrenPadding: const EdgeInsets.fromLTRB(17, 0, 17, 17),
              children: [
                if (!usage.estimated) ...[
                  _row('系统应用占用', usage.appBytes),
                  _row('系统数据占用', usage.dataBytes, detail: '已包含系统缓存，不重复相加'),
                  _row(
                    '系统缓存占用',
                    usage.systemCacheBytes,
                    detail: 'Android 分配统计，与文件长度可能不同',
                  ),
                  const Divider(height: 1),
                ],
                _row(
                  usage.hasFileMeasurement ? '本机数据文件' : '已分类本机数据',
                  usage.userBytes,
                  detail: '包含下方分类，不包含缓存；各分类不重复相加',
                ),
                _row('课程与作息', usage.courseBytes, detail: '课程数据库及其日志、学期与单次变动'),
                _row(
                  '个人资料与设置',
                  usage.preferencesBytes,
                  detail: '昵称、外观、触感偏好及系统偏好文件',
                ),
                _row('头像图片', usage.avatarBytes, detail: '保存在本机的相册头像副本'),
                _row(
                  '本地 AI 对话',
                  usage.hasAiMeasurement ? usage.aiBytes : null,
                  key: const Key('storage-ai-size'),
                  detail: usage.hasAiDetails
                      ? '对话、用量与 AI 设置保存在同一数据库\n数据库 ${storageSize(usage.aiDatabaseBytes)} · WAL / SHM / journal ${storageSize(usage.aiSupportBytes)}'
                      : '对话、用量与 AI 设置保存在同一数据库',
                ),
                _row('其他本机文件', usage.otherBytes, detail: '未归入上述分类的实测文件与辅助文件'),
                const Divider(height: 1),
                _row(
                  '缓存文件合计',
                  usage.cacheBytes,
                  key: const Key('storage-cache-size'),
                  detail: '包含下方可清理与安全保留部分',
                ),
                _row(
                  '可清理缓存',
                  usage.clearableCacheBytes,
                  key: const Key('storage-clearable-size'),
                  detail: '超过 24 小时的普通缓存文件',
                ),
                _row(
                  '安全保留缓存',
                  usage.retainedCacheBytes,
                  key: const Key('storage-retained-size'),
                  detail: '近期临时文件、导入、裁切、备份与运行组件',
                ),
                const SizedBox(height: 8),
                const Text(
                  '分类按文件实际长度统计，系统占用按 Android 口径统计，两者不相加。扫描期间文件可能变化，刷新可更新数值。',
                  style: TextStyle(fontSize: 12, height: 1.5),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 18),
        _Surface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '清除缓存',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              const Text(
                '清理超过 24 小时的普通缓存，保留近期文件、导入、裁切、备份与运行组件。课程、头像、设置、AI 对话、用量和密钥均会保留。缓存可能在后续使用时重新生成。',
                style: TextStyle(fontSize: 13, height: 1.6),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                key: const Key('storage-clear-cache'),
                onPressed: _busy || usage == null ? null : _clear,
                icon: const Icon(Icons.cleaning_services_rounded, size: 18),
                label: Text(_clearing ? '正在清理…' : '清除缓存'),
              ),
              if (_notice != null) ...[
                const SizedBox(height: 12),
                Text(
                  _notice!,
                  key: const Key('storage-clear-result'),
                  style: const TextStyle(fontSize: 13, height: 1.5),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class P2CourseManagementPage extends StatelessWidget {
  const P2CourseManagementPage({
    super.key,
    required this.store,
    required this.openPage,
  });
  final P2Store store;
  final MyOpenPage openPage;
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: store,
    builder: (context, _) {
      final schedule = store.snapshot!;
      final cancelled = schedule.effectiveChanges.values
          .where((change) => change.kind == ChangeKind.cancel)
          .toList();
      return _MyPage(
        title: '课程管理',
        children: [
          _Surface(
            child: Material(
              type: MaterialType.transparency,
              child: ListTile(
                key: const Key('manage-timetables'),
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.layers_outlined),
                title: Text(store.activeTimetableName),
                subtitle: Text('共 ${store.timetables.length} 份课表'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: store.saving
                    ? null
                    : () => openPage(P2TimetablesPage(store: store)),
              ),
            ),
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            key: const Key('manage-add-course'),
            onPressed: () => openPage(P2MeetingPage(store: store)),
            icon: const Icon(Icons.add_rounded),
            label: const Text('添加课程安排'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            key: const Key('manage-import-csv'),
            onPressed: () => openPage(P2CsvImportPage(store: store)),
            icon: const Icon(Icons.upload_file_rounded),
            label: const Text('从文件导入课表'),
          ),
          const SizedBox(height: 18),
          if (schedule.courses.isEmpty)
            const _Surface(child: Text('还没有课程。添加课程安排，开始建立自己的课表。')),
          for (final course in schedule.courses) ...[
            _ManagedCourseCard(
              key: ValueKey(course.id),
              course: course,
              schedule: schedule,
              store: store,
              openPage: openPage,
            ),
            const SizedBox(height: 12),
          ],
          if (cancelled.isNotEmpty) ...[
            const SizedBox(height: 10),
            const Text(
              '单次停课',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            for (final change in cancelled) ...[
              _Surface(
                padding: EdgeInsets.zero,
                child: ListTile(
                  title: Text(
                    schedule.courses
                        .singleWhere(
                          (course) =>
                              course.id ==
                              schedule.rules
                                  .singleWhere(
                                    (rule) => rule.id == change.ruleId,
                                  )
                                  .courseId,
                        )
                        .fullName,
                  ),
                  subtitle: Text('${change.originalDate.iso} · 只影响这一次'),
                  trailing: TextButton(
                    onPressed: store.saving
                        ? null
                        : () async {
                            try {
                              await store.apply(
                                (current) => ScheduleEditing.removeChange(
                                  current,
                                  change.originId,
                                ),
                              );
                              store.announceSaved(message: '已恢复这一次课程');
                              if (context.mounted) showP2Saved(context, store);
                            } catch (error) {
                              if (context.mounted) showP2Error(context, error);
                            }
                          },
                    child: const Text('恢复'),
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ],
          ],
        ],
      );
    },
  );
}

class _ManagedCourseCard extends StatefulWidget {
  const _ManagedCourseCard({
    super.key,
    required this.course,
    required this.schedule,
    required this.store,
    required this.openPage,
  });
  final Course course;
  final ScheduleSnapshot schedule;
  final P2Store store;
  final MyOpenPage openPage;
  @override
  State<_ManagedCourseCard> createState() => _ManagedCourseCardState();
}

class _ManagedCourseCardState extends State<_ManagedCourseCard> {
  bool _expanded = false;
  int _visibleDates = 30;
  @override
  Widget build(BuildContext context) {
    final course = widget.course;
    final dated =
        widget.schedule.additions
            .where((item) => item.courseId == course.id)
            .toList()
          ..sort((a, b) {
            final day = a.actualDate.compareTo(b.actualDate);
            return day == 0 ? a.startMinute.compareTo(b.startMinute) : day;
          });
    final rules =
        widget.schedule.rules
            .where((rule) => rule.courseId == course.id)
            .toList()
          ..sort((a, b) {
            final weekday = a.weekday.compareTo(b.weekday);
            if (weekday != 0) return weekday;
            final periods = {
              for (final slot in widget.schedule.periods) slot.id: slot,
            };
            return a
                .timeWith(periods)!
                .startMinute
                .compareTo(b.timeWith(periods)!.startMinute);
          });
    final description = [
      course.teacher,
      course.room,
    ].whereType<String>().where((value) => value.isNotEmpty).join(' · ');
    return _Surface(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListTile(
            key: Key('manage-course-${course.id}'),
            leading: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: Color(course.colorValue ?? 0xFFE6F0FF),
                borderRadius: BorderRadius.circular(13),
              ),
              child: const Icon(
                Icons.menu_book_rounded,
                color: Color(0xFF456A9F),
                size: 20,
              ),
            ),
            title: Text(
              course.fullName,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text(description.isEmpty ? '教师与地点未填写' : description),
            trailing: const Icon(Icons.edit_outlined, size: 20),
            onTap: () => widget.openPage(
              P2CoursePage(store: widget.store, courseId: course.id),
            ),
          ),
          if (rules.isNotEmpty || dated.isNotEmpty) ...[
            ListTile(
              key: Key('manage-arrangements-${course.id}'),
              title: Text(
                '上课安排 · ${rules.length + dated.length} 条',
                style: const TextStyle(fontSize: 13),
              ),
              contentPadding: const EdgeInsets.only(left: 24, right: 16),
              trailing: Icon(
                _expanded
                    ? Icons.expand_less_rounded
                    : Icons.expand_more_rounded,
                size: 22,
              ),
              onTap: () => setState(() => _expanded = !_expanded),
            ),
            P2Reveal(
              open: _expanded,
              child: Column(
                children: [
                  for (final rule in rules)
                    ListTile(
                      key: Key('manage-rule-${rule.id}'),
                      contentPadding: const EdgeInsets.only(
                        left: 24,
                        right: 16,
                      ),
                      title: Text(
                        '${p2Weekdays[rule.weekday - 1]} · ${rule.hasExplicitTime ? '${formatClock(rule.startMinute!)}–${formatClock(rule.endMinute!)}' : displayPeriodLabel(widget.schedule.periods.singleWhere((slot) => slot.id == rule.slotId).label)}',
                        style: const TextStyle(fontSize: 14),
                      ),
                      subtitle: Text(
                        _weeks(rule.weeks),
                        style: const TextStyle(fontSize: 12),
                      ),
                      trailing: const Icon(
                        Icons.chevron_right_rounded,
                        size: 20,
                      ),
                      onTap: () => widget.openPage(
                        P2MeetingPage(
                          store: widget.store,
                          editingRuleId: rule.id,
                        ),
                      ),
                    ),
                  if (_expanded && dated.isNotEmpty) ...[
                    const Padding(
                      padding: EdgeInsets.fromLTRB(24, 10, 16, 6),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '指定日期安排',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    for (final item in dated.take(_visibleDates))
                      ListTile(
                        key: Key('manage-addition-${item.id}'),
                        contentPadding: const EdgeInsets.only(
                          left: 24,
                          right: 16,
                        ),
                        title: Text(
                          '${item.actualDate.iso} · ${formatClock(item.startMinute)}–${formatClock(item.endMinute)}',
                          style: const TextStyle(fontSize: 14),
                        ),
                        subtitle: Text(
                          [
                                item.teacherOverride ?? course.teacher,
                                item.roomOverride ?? course.room,
                              ]
                              .whereType<String>()
                              .where((v) => v.isNotEmpty)
                              .join(' · '),
                          style: const TextStyle(fontSize: 12),
                        ),
                        trailing: const Icon(
                          Icons.chevron_right_rounded,
                          size: 20,
                        ),
                        onTap: () => widget.openPage(
                          P2MakeupPage(store: widget.store, editingId: item.id),
                        ),
                      ),
                    if (dated.length > _visibleDates)
                      TextButton(
                        key: Key('manage-additions-more-${course.id}'),
                        onPressed: () => setState(() => _visibleDates += 30),
                        child: Text('再显示30条 · 共${dated.length}条'),
                      ),
                  ],
                ],
              ),
            ),
          ] else
            const Padding(
              padding: EdgeInsets.fromLTRB(24, 0, 24, 12),
              child: Text('暂无常规上课安排', style: TextStyle(fontSize: 12)),
            ),
        ],
      ),
    );
  }
}

String _weeks(WeekPattern weeks) => switch (weeks.kind) {
  WeekPatternKind.range => '第 ${weeks.startWeek}–${weeks.endWeek} 教学周',
  WeekPatternKind.odd => '第 ${weeks.startWeek}–${weeks.endWeek} 教学周 · 单周',
  WeekPatternKind.even => '第 ${weeks.startWeek}–${weeks.endWeek} 教学周 · 双周',
  WeekPatternKind.custom => '指定教学周：${weeks.customWeeks.join('、')}',
};

class P2AboutPage extends StatefulWidget {
  const P2AboutPage({super.key, required this.store});
  final P2Store store;
  @override
  State<P2AboutPage> createState() => _P2AboutPageState();
}

class _P2AboutPageState extends State<P2AboutPage> with WidgetsBindingObserver {
  Timer? _tapExpiry;
  int _tapCount = 0;
  bool _unlocking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  void _resetTaps() {
    _tapExpiry?.cancel();
    _tapExpiry = null;
    _tapCount = 0;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _resetTaps();
  }

  Future<void> _tap() async {
    final store = widget.store;
    if (_unlocking ||
        store.savingPreferences ||
        store.preferencesError != null) {
      _resetTaps();
      return;
    }
    if (store.preferences.developerMode) return;
    _tapExpiry?.cancel();
    _tapCount++;
    if (_tapCount < 8) {
      _tapExpiry = Timer(const Duration(seconds: 2), _resetTaps);
      return;
    }
    _resetTaps();
    _unlocking = true;
    try {
      await store.savePreferences(
        store.preferences.copyWith(developerMode: true),
      );
      if (!mounted) return;
      store.haptics.selection(enabled: store.preferences.hapticFeedback);
      final messenger = ScaffoldMessenger.of(context);
      messenger.clearSnackBars();
      messenger.showSnackBar(const SnackBar(content: Text('开发者选项已开启，可在设置中查看')));
    } catch (error) {
      if (mounted) showP2Error(context, error);
    } finally {
      _unlocking = false;
    }
  }

  @override
  void dispose() {
    _resetTaps();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _MyPage(
    title: '关于课汐',
    children: [
      _Surface(
        key: const Key('about-app-module'),
        onTap: _tap,
        child: const Column(
          children: [
            KexiAppIcon(),
            SizedBox(height: 12),
            Text(
              kexiAppName,
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
            ),
            SizedBox(height: 6),
            Text(
              '版本 $kexiAppVersion · Android',
              style: TextStyle(fontSize: 12),
            ),
          ],
        ),
      ),
      const SizedBox(height: 18),
      _FontLicenseTile(onOpen: _resetTaps),
    ],
  );
}

class _FontLicenseTile extends StatelessWidget {
  const _FontLicenseTile({this.onOpen});
  final VoidCallback? onOpen;
  @override
  Widget build(BuildContext context) => _ModuleTile(
    title: '素材与许可',
    icon: Icons.article_outlined,
    onTap: () {
      onOpen?.call();
      Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => const P2OpenSourcePage()));
    },
  );
}

class P2DeveloperSettingsPage extends StatelessWidget {
  const P2DeveloperSettingsPage({super.key, required this.store});
  final P2Store store;

  Future<void> _save(BuildContext context, LocalPreferences preferences) async {
    try {
      await store.savePreferences(preferences);
      if (context.mounted) {
        store.haptics.selection(enabled: store.preferences.hapticFeedback);
      }
    } catch (error) {
      if (context.mounted) showP2Error(context, error);
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: store,
    builder: (context, _) {
      final preferences = store.preferences;
      final editable =
          preferences.developerMode &&
          !store.savingPreferences &&
          store.preferencesError == null;
      return _MyPage(
        title: '开发者选项',
        description: '',
        children: [
          _Surface(
            child: SwitchListTile.adaptive(
              key: const Key('developer-unlimited-quotes'),
              contentPadding: EdgeInsets.zero,
              title: const Text('解除换句限制', style: TextStyle(fontSize: 15)),
              subtitle: const Text(
                '开启后，手动换句不受每天 10 次限制。关闭后恢复正常额度。',
                style: TextStyle(fontSize: 12, height: 1.5),
              ),
              value: preferences.quoteLimitDisabled,
              onChanged: editable
                  ? (value) => _save(
                      context,
                      store.preferences.copyWith(unlimitedQuoteChanges: value),
                    )
                  : null,
            ),
          ),
          _Surface(
            child: SwitchListTile.adaptive(
              key: const Key('developer-predictive-back'),
              contentPadding: EdgeInsets.zero,
              title: const Text('预测返回动画', style: TextStyle(fontSize: 15)),
              subtitle: const Text(
                'Android 14 及以上可在应用内跟随侧滑手势预览上一页。',
                style: TextStyle(fontSize: 12, height: 1.5),
              ),
              value: preferences.predictiveBackEnabled,
              onChanged: editable
                  ? (value) => _save(
                      context,
                      store.preferences.copyWith(predictiveBack: value),
                    )
                  : null,
            ),
          ),
        ],
      );
    },
  );
}
