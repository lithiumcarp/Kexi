<div align="center">

<img src="assets/brand/kexi_light.png" width="88" alt="课汐图标" />

# 课汐 Kexi

**下一节，一目了然。**

课程、地点与接下来的安排，打开就能看到。

微曦Glimmer Beta 2.0.0 · Android 7.0+ · ARM 32 / 64 位

[下载安装包](https://github.com/lithiumcarp/Kexi/releases/tag/v2.0.0-beta) · [反馈问题](https://github.com/lithiumcarp/Kexi/issues)

</div>

## 把一天，安排得清清楚楚

课汐是一款面向大学生的 Android 课表应用。首页聚焦接下来的课程，今天的课程结束后，继续展示下个上课日的安排。

<div align="center">
<img src="docs/images/home-poster.png" width="480" alt="课汐首页宣传海报，使用真实应用截图合成" />
</div>

## 日常使用

| 功能 | 体验 |
| --- | --- |
| 日程与课表 | 查看接下来的安排，在单日时间轴和整周概览之间切换。 |
| 课表导入 | 识别 CSV 中的课程信息，预览并确认结果，补充缺失的校历和作息。 |
| 课程提醒 | 接收课程相关提示，查看实时课程卡片。 |
| 桌面小组件 | 在桌面查看下一节课程、时间与地点。 |
| 课汐助手 | 询问课表与学习问题，通过授权操作本地课表。 |
| 个性化 | 调整配色、外观与个人资料背景。 |

课程通知、实时卡片和小组件的表现受系统版本、手机厂商和用户授权影响，部分能力需要额外设置。AI 功能需要联网。

## 下载与安装

前往 [Releases](https://github.com/lithiumcarp/Kexi/releases) 下载 APK。当前发布的是 **先行测试版本**，建议更新前导出课表备份。

- Android 7.0 及以上。
- 同一个 APK 包含 `armeabi-v7a` 和 `arm64-v8a`，支持 ARM 32 位及 64 位设备。
- 当前应用版本为 `2.0.0`，内部构建号为 `121`，使用课汐原签名。
- 仓库当前为私有，下载需要拥有仓库访问权限。

## 测试与反馈

欢迎在 [Issues](https://github.com/lithiumcarp/Kexi/issues) 中反馈。请写明手机型号、系统版本、课汐版本、复现步骤，以及预期和实际结果。截图或录屏有助于定位问题，请遮盖姓名、学号、API 密钥等个人信息。

## 本地开发

使用符合 `pubspec.yaml` 要求的 Flutter / Dart SDK，并准备 Android SDK 和 Java 环境。在项目根目录执行以下命令。

```shell
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
```

以上为开发和检查入口，不代表当前所有历史测试均已通过。源码已验证可构建 Android 调试版，发布 APK 已通过版本、签名和对齐检查。

| 目录 | 内容 |
| --- | --- |
| `lib/` | Flutter 界面、业务逻辑与数据处理 |
| `android/` | Android 宿主、通知、小组件及平台功能 |
| `assets/`、`shaders/` | 字体、图形资源、许可与着色器 |
| `test/` | Dart 和 Flutter 测试 |
| `third_party/` | 本地依赖及其许可证 |

Gradle Wrapper 会按项目配置下载 Gradle。本机的 `android/local.properties` 不纳入版本管理。

### AI 与发布签名

源码仓库不包含共享 AI 密钥、加密载荷、签名证书或密码。未配置内置凭据时，相关 AI 与语音功能可能不可用。

正式版构建需要在本地配置 `AI_ENCRYPTED_PAYLOAD_FILE`，以及 `RUQICLASS_RELEASE_STORE_FILE`、`RUQICLASS_RELEASE_KEY_ALIAS`、`RUQICLASS_RELEASE_STORE_PASSWORD`、`RUQICLASS_RELEASE_KEY_PASSWORD`。这些值及文件不应提交到仓库。

## 许可与声明

字体和第三方组件的许可与声明位于 `assets/licenses/` 和对应的 `third_party/` 目录。课汐自身的开源许可尚未确定。

