import 'package:cupertino_ui/cupertino_ui.dart';

class PrismAccent {
  const PrismAccent(this.name, this.color);

  final String name;
  final Color color;

  bool get isLight => color.computeLuminance() > 0.5;

  Color get on => isLight ? const Color(0xFF000000) : const Color(0xFFFFFFFF);

  Color get lip {
    final hsl = HSLColor.fromColor(color);
    if (hsl.lightness < 0.2) {
      return hsl.withLightness(hsl.lightness + 0.28).toColor();
    }
    return hsl
        .withLightness((hsl.lightness - 0.14).clamp(0.0, 1.0))
        .withSaturation((hsl.saturation * 0.95).clamp(0.0, 1.0))
        .toColor();
  }

  Color get highlight => Color.lerp(color, on, 0.28)!;

  Color get soft => color.withValues(alpha: 0.14);

  @override
  bool operator ==(Object other) => other is PrismAccent && other.name == name;

  @override
  int get hashCode => name.hashCode;

  static const _choices = [
    ('Mono', Color(0xFF000000), Color(0xFFFFFFFF)),
    ('Indigo', Color(0xFF5856D6), Color(0xFF5E5CE6)),
    ('Blue', Color(0xFF007AFF), Color(0xFF0A84FF)),
    ('Teal', Color(0xFF30B0C7), Color(0xFF40C8E0)),
    ('Green', Color(0xFF34C759), Color(0xFF30D158)),
    ('Orange', Color(0xFFFF9500), Color(0xFFFF9F0A)),
    ('Red', Color(0xFFFF3B30), Color(0xFFFF453A)),
    ('Pink', Color(0xFFFF2D55), Color(0xFFFF375F)),
    ('Purple', Color(0xFFAF52DE), Color(0xFFBF5AF2)),
  ];

  static List<String> get names => [for (final c in _choices) c.$1];

  static List<PrismAccent> palette(Brightness brightness) => [
    for (final (name, light, dark) in _choices)
      PrismAccent(name, brightness == Brightness.dark ? dark : light),
  ];

  static List<Color> get tints => [for (final c in _choices.skip(1)) c.$2];
}

Color onColor(Color background) => background.computeLuminance() > 0.5
    ? const Color(0xFF000000)
    : const Color(0xFFFFFFFF);

abstract final class PrismColors {
  static const spectrum = [
    Color(0xFFFF3B30),
    Color(0xFFFF9500),
    Color(0xFFFFCC00),
    Color(0xFF34C759),
    Color(0xFF007AFF),
    Color(0xFF5856D6),
    Color(0xFFAF52DE),
  ];

  static const success = Color(0xFF30D158);
  static const danger = Color(0xFFFF453A);

  static const card = CupertinoDynamicColor.withBrightness(
    color: Color(0xFFFFFFFF),
    darkColor: Color(0xFF111113),
  );
  static const cardBorder = CupertinoDynamicColor.withBrightness(
    color: Color(0xFFE5E5EA),
    darkColor: Color(0xFF2C2C2E),
  );
  static const cardLip = CupertinoDynamicColor.withBrightness(
    color: Color(0xFFD8D8DD),
    darkColor: Color(0xFF242426),
  );
  static const incomingBubble = CupertinoDynamicColor.withBrightness(
    color: Color(0xFFE9E9EB),
    darkColor: Color(0xFF1F1F22),
  );
}
