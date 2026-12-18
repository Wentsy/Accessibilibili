import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show WidgetsBinding;

import 'caption_overlay.dart';
import 'chinese_caption.dart';

/// Driven by playback ticks. Never queue frames or keep an image after reading.
final class CaptionOcr {
  CaptionOcr(this.speak, this.stop);

  final void Function(String, bool) speak;
  final void Function() stop;
  static const _channel = MethodChannel('accessibilibili/cc_speech');
  final _clock = Stopwatch()..start();
  bool enabled = false;
  CaptionOverlay _overlay = CaptionOverlay(null);

  void start(String? uploader) {
    _overlay = CaptionOverlay(uploader);
    enabled = true;
  }

  bool _busy = false;
  int _generation = 0;
  int _next = 0;
  final _history = CaptionHistory(ocr: true);
  bool _speaking = false;

  void silence() {
    _generation++;
    _history.reset();
    _next = 0;
    if (_speaking) stop();
    _speaking = false;
  }

  void tick(int textureId) {
    if (!enabled ||
        _busy ||
        _clock.elapsedMilliseconds < _next ||
        WidgetsBinding.instance.lifecycleState !=
            ui.AppLifecycleState.resumed) {
      return;
    }
    _busy = true;
    _next = _clock.elapsedMilliseconds + 550;
    unawaited(_read(textureId, _generation));
  }

  Future<void> _read(int textureId, int generation) async {
    bool current() =>
        enabled &&
        generation == _generation &&
        WidgetsBinding.instance.lifecycleState == ui.AppLifecycleState.resumed;
    final started = _clock.elapsedMilliseconds;
    try {
      // Only the texture ID and recognized strings cross the platform channel.
      final lines = await _channel.invokeListMethod<Object?>(
        'recognize',
        textureId,
      );
      if (!current() ||
          lines == null ||
          _clock.elapsedMilliseconds - started > 1500) {
        return;
      }
      final rows = <CaptionRow>[
        for (final line in lines)
          if (line case {'text': String value, 'y': num y, 'height': num h})
            (text: value, y: y.toDouble(), height: h.toDouble()),
      ];
      final text = _history.update(_overlay.filter(rows));
      if (text == null) return;
      _speaking = true;
      speak(text, _history.continuation);
    } catch (_) {
      // Some decoder surfaces cannot be captured. Keep playback independent.
      _next = _clock.elapsedMilliseconds + 3000;
    } finally {
      _busy = false;
    }
  }
}
