enum AiOrbLongPressAction {
  move('调节位置'),
  quickAsk('按住说话');

  const AiOrbLongPressAction(this.label);
  final String label;
  static AiOrbLongPressAction fromStored(Object? value) =>
      values.where((item) => item.name == value).firstOrNull ?? move;
}
