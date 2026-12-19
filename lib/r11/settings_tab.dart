import '../profile_background.dart';

import 'package:flutter/material.dart';

import '../ai/ai_settings_page.dart';
import '../app_info.dart';
import '../home_widgets/home_widgets_page.dart';
import '../p2_backup_export.dart';
import '../p2_import_history.dart';
import '../p2_my.dart';
import '../p2_palette.dart';
import '../p2_setup.dart' show P2TimesPage;
import '../p2_store.dart';
import '../p2_term_weeks.dart';
import '../p2_visual.dart';
import '../p4_reminder_page.dart';
import 'appearance_page.dart';
import 'glass_gate.dart';
import 'holidays_page.dart';
import 'home_settings_page.dart';
import 'r11_widgets.dart';

/// R10 tab 4 "设置". Flat, scannable groups; every row opens an existing,
/// real page (no new fake settings). Legacy "我的" entries remain reachable.
class R11SettingsContent extends StatelessWidget {
  const R11SettingsContent({
    super.key,
    required this.store,
    required this.openPage,
    this.currentWeek,
  });
  final P2Store store;
  final MyOpenPage openPage;
  final int? currentWeek;

  String get _reminderValue {
    if (!store.preferences.remindersEnabled) return '已关闭';
    final status = store.reminderStatus;
    if (status != null && !status.supported) return '当前设备不可用';
    if (store.reminderError != null || status?.error != null) return '待检查';
    if (status == null) return '待检查';
    if (!status.notificationsAllowed) return '未允许通知';
    if (!status.sourceValid) return '待同步';
    return status.checkNeeded ? '待检查' : '已开启 · 课前、下课提醒';
  }

  @override
  Widget build(BuildContext context) {
    final preferences = store.preferences;
    final palette = P2Palette.of(context);
    final schedule = store.snapshot!;
    final glass = P2GlassScope.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const P2PageIntro(
          eyebrow: 'PERSONAL · PREFERENCES',
          title: '设置',
          primary: true,
        ),
        const SizedBox(height: 16),
        R11Group(
          children: [
            Stack(
              children: [
                Positioned.fill(
                  child: ProfileBackgroundLayer(store: store, card: true),
                ),
                InkWell(
                  key: const Key('my-profile'),
                  onTap: () => openPage(P2ProfilePage(store: store)),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        // Shared element with the profile editor's avatar.
                        HeroMode(
                          enabled: !MediaQuery.disableAnimationsOf(context),
                          child: Hero(
                            tag: 'local-profile-avatar',
                            child: P2LocalAvatar(
                              index: preferences.avatar,
                              size: 52,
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
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  color: palette.ink,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                store.preferencesError == null
                                    ? (preferences.signature.trim().isEmpty
                                          ? '每一天，都有自己的节奏'
                                          : preferences.signature)
                                    : '本地资料暂无法读取',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: palette.muted,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${currentWeek == null ? '学期之外' : '第 $currentWeek 教学周'} · ${schedule.courses.length} 门课程 · 资料仅保存在本机',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: palette.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          key: const Key('my-edit-profile'),
                          tooltip: '编辑头像与昵称',
                          onPressed: () =>
                              openPage(P2ProfilePage(store: store)),
                          icon: Icon(
                            Icons.edit_outlined,
                            size: 20,
                            color: palette.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        const R11SectionTitle('课表'),
        R11Group(
          children: [
            R11Row(
              icon: Icons.date_range_outlined,
              title: '学期与教学周',
              subtitle: '开学日期、总周数',
              onTap: () => openPage(P2TermWeeksPage(store: store)),
            ),
            R11Row(
              key: const Key('r11-settings-periods'),
              icon: Icons.schedule_rounded,
              title: '学校作息',
              subtitle: schedule.periods.isEmpty
                  ? '大学自由时间，未使用固定节次'
                  : '${schedule.periods.length} 个课时',
              onTap: () => openPage(P2TimesPage(store: store)),
            ),
            R11Row(
              key: const Key('r11-settings-holidays'),
              icon: Icons.beach_access_outlined,
              title: '节假日与调休',
              subtitle: preferences.holidays.isEmpty
                  ? '一键导入法定假期，调休补课'
                  : '已记录 ${preferences.holidays.length} 项',
              onTap: () => openPage(R12HolidaysPage(store: store)),
            ),
            R11Row(
              key: const Key('my-course-management'),
              icon: Icons.collections_bookmark_outlined,
              title: '课程管理',
              subtitle: '${schedule.courses.length} 门课程 · 单次调课与停课',
              onTap: () => openPage(
                P2CourseManagementPage(store: store, openPage: openPage),
              ),
            ),
          ],
        ),
        const R11SectionTitle('提醒'),
        R11Group(
          children: [
            R11Row(
              key: const Key('r11-settings-reminders'),
              icon: Icons.notifications_none_rounded,
              title: '提醒与实时状态',
              subtitle: _reminderValue,
              onTap: () => openPage(P4ReminderPage(store: store)),
            ),
          ],
        ),
        const R11SectionTitle('个性化'),
        R11Group(
          children: [
            R11Row(
              key: const Key('settings-home'),
              icon: Icons.home_outlined,
              title: '主页设置',
              onTap: () => openPage(R11HomeSettingsPage(store: store)),
            ),
            R11Row(
              key: const Key('settings-appearance'),
              icon: Icons.palette_outlined,
              title: '外观与动效',
              subtitle:
                  '主题、明暗、高级材质（${preferences.glassMode.label}${glass == null ? '' : ' · ${glass.statusLabel}'}）',
              onTap: () => openPage(R11AppearancePage(store: store)),
            ),
            R11Row(
              icon: Icons.auto_awesome_outlined,
              title: 'AI 助手',
              subtitle: '模型、权限与使用额度',
              onTap: () => openPage(AiSettingsPage(ai: store.ai)),
            ),
            R11Row(
              key: const Key('r11-settings-home-widgets'),
              icon: Icons.widgets_outlined,
              title: '桌面小组件',
              subtitle: '首页课程卡片与系统桌面',
              onTap: () =>
                  openPage(HomeWidgetsPage(prepare: store.refreshHomeWidgets)),
            ),
            R11Row(
              key: const Key('r11-settings-shiguang'),
              icon: Icons.format_quote_rounded,
              title: '拾光一语',
              subtitle: preferences.quotesEnabled
                  ? '${preferences.quoteCadence.label}换句'
                  : '已关闭',
              onTap: () => openPage(P2QuoteSettingsPage(store: store)),
            ),
          ],
        ),
        const R11SectionTitle('数据'),
        R11Group(
          children: [
            R11Row(
              key: const Key('r11-settings-backup'),
              icon: Icons.save_alt_rounded,
              title: '备份与恢复',
              subtitle: '完整备份、可编辑 CSV，导入前预览',
              onTap: () => openPage(P2BackupPage(store: store)),
            ),
            R11Row(
              icon: Icons.history_rounded,
              title: '导入历史',
              subtitle: '查看与撤销导入',
              onTap: () => openPage(P2ImportHistoryPage(store: store)),
            ),
            R11Row(
              key: const Key('r11-settings-storage'),
              icon: Icons.storage_rounded,
              title: '存储管理',
              subtitle: '本地缓存与导入草稿',
              onTap: () => openPage(P2StoragePage(store: store)),
            ),
          ],
        ),
        const R11SectionTitle('关于'),
        R11Group(
          children: [
            R11Row(
              key: const Key('my-about'),
              icon: Icons.info_outline_rounded,
              title: '关于课汐',
              subtitle: '版本 $kexiAppVersion',
              onTap: () => openPage(P2AboutPage(store: store)),
            ),
            R11Row(
              key: const Key('my-settings'),
              icon: Icons.tune_rounded,
              title: '全部设置（经典）',
              subtitle: '触感、视觉细项等原有全部选项',
              onTap: () =>
                  openPage(P2SettingsPage(store: store, openPage: openPage)),
            ),
            if (preferences.developerMode)
              R11Row(
                key: const Key('r11-settings-developer'),
                icon: Icons.developer_mode_rounded,
                title: '开发者选项',
                onTap: () => openPage(P2DeveloperSettingsPage(store: store)),
              ),
          ],
        ),
      ],
    );
  }
}
