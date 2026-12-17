import 'package:flutter/services.dart';

/// Native speech uses the existing iOS audio session, not VoiceOver announcements.
abstract final class CcSpeechOutput {
  static const _channel = MethodChannel('accessibilibili/cc_speech');

  static Future<void> speak(String text, String language, int ratePercent) =>
      _invoke('speak', {
        'text': text,
        'language': language,
        'ratePercent': ratePercent,
      });

  static Future<void> stop() => _invoke('stop', null);

  static Future<void> _invoke(String method, Object? arguments) async {
    try {
      await _channel.invokeMethod<void>(method, arguments);
    } on PlatformException {
      // Subtitle reading must not prevent the video from playing.
    } on MissingPluginException {
      // Non-iOS builds and Flutter unit tests have no native speech bridge.
    }
  }
}
