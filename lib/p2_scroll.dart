import 'package:flutter/material.dart';

/// Use the framework spring and friction for both ends, including short pages.
class P2ScrollBehavior extends MaterialScrollBehavior {
  const P2ScrollBehavior();
  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context)
      ? const ClampingScrollPhysics(parent: AlwaysScrollableScrollPhysics())
      : const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics());
  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;
}
