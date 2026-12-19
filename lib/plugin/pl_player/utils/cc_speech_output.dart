import 'package:flutter/services.dart';

/// Native speech uses the existing iOS audio session, not VoiceOver announcements.
abstract final class CcSpeechOutput {
  static const _channel = MethodChannel('accessibilibili/cc_speech');

  static Future<void> speak(String text, int ratePercent, bool append) =>
      _invoke('speak', {
        'text': text,
        'append': append,
        'ratePercent': ratePercent,
      });

  static Future<String> speakOcr(
    String text,
    int ratePercent,
    bool append,
    String speechId,
  ) async {
    try {
      return await _channel.invokeMethod<String>('speak', {
            'text': text,
            'append': append,
            'ocr': true,
            'speechId': speechId,
            'ratePercent': ratePercent,
          }) ??
          'unknown';
    } on PlatformException {
      return 'error';
    } on MissingPluginException {
      return 'unavailable';
    }
  }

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
