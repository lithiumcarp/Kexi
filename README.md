# 课汐 Kexi

课汐是一款面向大学生的 Android 课表应用。项目基于 Flutter，提供日程与周课表、课表导入、课程提醒、桌面小组件和 AI 助手。

## 项目结构

- `lib/`：Flutter 界面、业务逻辑与数据处理。
- `android/`：Android 宿主、课程通知、桌面小组件及平台功能。
- `assets/`、`shaders/`：字体、图形资源、第三方许可及着色器。
- `test/`：Dart 和 Flutter 测试。
- `third_party/`：项目使用的本地依赖及其许可证。

## 开发

项目版本为微曦Glimmer Beta 2.0.0，内部构建号为 121，Dart SDK 要求见 `pubspec.yaml`。准备兼容的 Flutter SDK、Android SDK 和 Java 环境后，在项目目录执行：

```shell
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
```

Gradle Wrapper 会按项目配置下载 Gradle。Android 的 `local.properties` 由本机生成，不纳入版本管理。

## AI 与发布签名

仓库不包含共享 AI 密钥、加密载荷、签名证书或密码。未配置内置凭据时，相关 AI 与语音功能可能不可用。正式版构建需要在本地安全配置 `AI_ENCRYPTED_PAYLOAD_FILE` 和 `RUQICLASS_RELEASE_STORE_FILE`、`RUQICLASS_RELEASE_KEY_ALIAS`、`RUQICLASS_RELEASE_STORE_PASSWORD`、`RUQICLASS_RELEASE_KEY_PASSWORD`。不要将这些值或文件提交到仓库。

## 第三方许可

字体和第三方组件的许可与声明位于 `assets/licenses/` 和对应的 `third_party/` 目录。课汐自身的开源许可尚未确定，公开发布前需确认。
