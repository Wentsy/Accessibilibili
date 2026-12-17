/// A shared rate scale for the menu, slider, and native speech bridge.
abstract final class CcSpeechRate {
  static const minPercent = 50;
  static const maxPercent = 200;
  static const step = 10;
  static const defaultPercent = 150;

  static int normalize(Object? value) {
    if (value is! int) return defaultPercent;
    final clamped = value.clamp(minPercent, maxPercent);
    return (clamped / step).round() * step;
  }
}
