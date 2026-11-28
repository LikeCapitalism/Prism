import 'package:cupertino_ui/cupertino_ui.dart';

class PrismAccent {
  const PrismAccent(this.name, this.color);

  final String name;
  final Color color;

  Color get lip {
    final hsl = HSLColor.fromColor(color);
    return hsl
        .withLightness((hsl.lightness - 0.14).clamp(0.0, 1.0))
        .withSaturation((hsl.saturation * 0.95).clamp(0.0, 1.0))
        .toColor();
  }

  Color get soft => color.withValues(alpha: 0.14);

  static const all = [
    PrismAccent('Indigo', Color(0xFF5856D6)),
    PrismAccent('Blue', Color(0xFF007AFF)),
    PrismAccent('Teal', Color(0xFF30B0C7)),
    PrismAccent('Green', Color(0xFF34C759)),
    PrismAccent('Orange', Color(0xFFFF9500)),
    PrismAccent('Red', Color(0xFFFF3B30)),
    PrismAccent('Pink', Color(0xFFFF2D55)),
    PrismAccent('Purple', Color(0xFFAF52DE)),
  ];
}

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

  static const success = Color(0xFF34C759);
  static const successSoft = CupertinoDynamicColor.withBrightness(
    color: Color(0xFFE3F8E8),
    darkColor: Color(0xFF12301B),
  );
  static const danger = Color(0xFFFF3B30);
  static const dangerSoft = CupertinoDynamicColor.withBrightness(
    color: Color(0xFFFFE5E3),
    darkColor: Color(0xFF3A1513),
  );

  static const card = CupertinoDynamicColor.withBrightness(
    color: Color(0xFFFFFFFF),
    darkColor: Color(0xFF1C1C1E),
  );
  static const cardBorder = CupertinoDynamicColor.withBrightness(
    color: Color(0xFFE2E2E7),
    darkColor: Color(0xFF38383A),
  );
  static const cardLip = CupertinoDynamicColor.withBrightness(
    color: Color(0xFFD1D1D6),
    darkColor: Color(0xFF2C2C2E),
  );
  static const incomingBubble = CupertinoDynamicColor.withBrightness(
    color: Color(0xFFE9E9EB),
    darkColor: Color(0xFF26252A),
  );
}
