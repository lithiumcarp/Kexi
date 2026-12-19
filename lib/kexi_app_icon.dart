import 'package:flutter/material.dart';

/// Uses the app's chosen appearance, independently of the launcher host theme.
class KexiAppIcon extends StatelessWidget {
  const KexiAppIcon({super.key, this.size = 72});
  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
    Theme.of(context).brightness == Brightness.dark
        ? 'assets/brand/kexi_dark.png'
        : 'assets/brand/kexi_light.png',
    width: size,
    height: size,
    semanticLabel: '课汐应用图标',
    filterQuality: FilterQuality.medium,
  );
}
