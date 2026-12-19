import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import 'app_info.dart';
import 'p2_palette.dart';
import 'p2_visual.dart';

class P2LicenseSource {
  const P2LicenseSource(this.name, this.license, this.use, this.asset);
  final String name, license, use, asset;
}

// Full texts already shipped with the app; no network is needed to read them.
const p2LicenseSources = [
  P2LicenseSource(
    'Shizuku API · RikkaApps',
    'MIT',
    '用于用户主动授权的超级岛实验模式与独立恢复服务。',
    'assets/licenses/Shizuku-API-MIT.txt',
  ),
  P2LicenseSource(
    'MiSans · 小米',
    'MiSans 字体授权协议',
    '用于桌面小组件及其预览。官方授权 PDF 已随应用提供。',
    'assets/licenses/MiSans.txt',
  ),
  P2LicenseSource(
    '源流明体 · GenRyu Serif',
    'SIL OFL 1.1',
    '用于拾光一语的衬线字体。',
    'assets/fonts/OFL.txt',
  ),
  P2LicenseSource(
    'Android HiddenApiBypass · LSPosed',
    'Apache 2.0',
    '用于小米系统通知的可选本地兼容适配。',
    'assets/licenses/HiddenApiBypass-APACHE-2.0.txt',
  ),
  P2LicenseSource(
    'Xiaomi SuperIsland Playground',
    'Apache 2.0',
    '小米超级岛本地兼容实现参考。',
    'assets/licenses/Xiaomi-SuperIsland-Playground-APACHE-2.0.txt',
  ),
  P2LicenseSource(
    'Quota Glass',
    'MIT',
    '玻璃材质按压、回弹与前景合成参考。',
    'assets/licenses/Quota-Glass-MIT.txt',
  ),
  P2LicenseSource(
    'Kyant Backdrop',
    'Apache 2.0',
    '材质折射、色散与圆角几何参考。',
    'assets/licenses/Kyant-Backdrop-APACHE-2.0.txt',
  ),
  P2LicenseSource(
    '底栏材质适配说明',
    'NOTICE',
    '记录引用来源与本应用的适配修改。',
    'assets/licenses/Nav-Glass-NOTICE.txt',
  ),
];

class P2OpenSourcePage extends StatelessWidget {
  const P2OpenSourcePage({super.key});
  @override
  Widget build(BuildContext context) => P2BrandedScaffold(
    title: '开源许可',
    onBack: () => Navigator.maybePop(context),
    body: P2PageList(
      padding: const EdgeInsets.fromLTRB(18, p2BackToolbarExtent + 8, 18, 32),
      children: [
        const P2PageIntro(
          eyebrow: 'OPEN SOURCE',
          title: '开源许可',
          description: '感谢开源社区。许可原文已随应用提供，可离线查看。',
        ),
        const SizedBox(height: 20),
        P2FormSection(
          child: Material(
            type: MaterialType.transparency,
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('框架与依赖组件'),
              subtitle: const Text('Flutter、Dart、SQLite、图标与其他依赖的完整许可'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => showLicensePage(
                context: context,
                applicationName: kexiAppName,
                applicationVersion: kexiAppVersion,
              ),
            ),
          ),
        ),
        const SizedBox(height: 18),
        for (final source in p2LicenseSources) ...[
          P2FormSection(
            child: Material(
              type: MaterialType.transparency,
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(source.name),
                subtitle: Text('${source.license}\n${source.use}'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => _LicenseTextPage(source: source),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
        ],
      ],
    ),
  );
}

class _LicenseTextPage extends StatefulWidget {
  const _LicenseTextPage({required this.source});
  final P2LicenseSource source;
  @override
  State<_LicenseTextPage> createState() => _LicenseTextPageState();
}

class _LicenseTextPageState extends State<_LicenseTextPage> {
  late final text = rootBundle.loadString(widget.source.asset);
  @override
  Widget build(BuildContext context) => P2BrandedScaffold(
    title: widget.source.name,
    onBack: () => Navigator.maybePop(context),
    body: P2PageList(
      padding: const EdgeInsets.fromLTRB(18, p2BackToolbarExtent + 8, 18, 32),
      children: [
        P2PageIntro(
          eyebrow: widget.source.license,
          title: widget.source.name,
          description: widget.source.use,
        ),
        const SizedBox(height: 20),
        FutureBuilder<String>(
          future: text,
          builder: (context, value) {
            if (value.hasError) return const Text('暂时无法读取许可，请返回后重试。');
            if (!value.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            return SelectableText(
              value.data!,
              style: TextStyle(
                fontSize: 13,
                height: 1.65,
                color: P2Palette.of(context).ink,
              ),
            );
          },
        ),
      ],
    ),
  );
}
