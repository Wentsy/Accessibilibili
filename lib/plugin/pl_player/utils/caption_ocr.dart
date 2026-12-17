import 'dart:async';
import 'dart:math' show min;
import 'dart:typed_data' show ByteData;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show WidgetsBinding;

import 'chinese_caption.dart';

/// Driven by playback ticks. Never queue frames or keep an image after reading.
final class CaptionOcr {
  CaptionOcr(this.speak, this.stop);

  final void Function(String) speak;
  final void Function() stop;
  static const _channel = MethodChannel('accessibilibili/cc_speech');
  final _clock = Stopwatch()..start();
  bool enabled = false;
  bool _busy = false;
  int _generation = 0;
  int _next = 0;
  final _history = CaptionHistory();
  bool _speaking = false;

  void silence() {
    _generation++;
    _history.reset();
    _next = 0;
    if (_speaking) stop();
    _speaking = false;
  }

  void tick(Future<ui.Image?> Function() capture) {
    if (!enabled ||
        _busy ||
        _clock.elapsedMilliseconds < _next ||
        WidgetsBinding.instance.lifecycleState !=
            ui.AppLifecycleState.resumed) {
      return;
    }
    _busy = true;
    _next = _clock.elapsedMilliseconds + 550;
    unawaited(_read(capture, _generation));
  }

  Future<void> _read(
    Future<ui.Image?> Function() capture,
    int generation,
  ) async {
    bool current() =>
        enabled &&
        generation == _generation &&
        WidgetsBinding.instance.lifecycleState == ui.AppLifecycleState.resumed;
    final started = _clock.elapsedMilliseconds;
    try {
      final frame = await capture();
      if (frame == null) {
        _next = _clock.elapsedMilliseconds + 2000;
        return;
      }
      late final ui.Image strip;
      try {
        if (!current()) return;
        final width = min(960, frame.width);
        final height = (frame.height * 0.32 * width / frame.width).ceil();
        final recorder = ui.PictureRecorder();
        ui.Canvas(recorder).drawImageRect(
          frame,
          ui.Rect.fromLTWH(
            0,
            frame.height * 0.68,
            frame.width.toDouble(),
            frame.height * 0.32,
          ),
          ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
          ui.Paint()..filterQuality = ui.FilterQuality.low,
        );
        final picture = recorder.endRecording();
        try {
          strip = await picture.toImage(width, height);
        } finally {
          picture.dispose();
        }
      } finally {
        frame.dispose();
      }
      final width = strip.width;
      final height = strip.height;
      late final ByteData? bytes;
      try {
        bytes = await strip.toByteData(format: ui.ImageByteFormat.rawRgba);
      } finally {
        strip.dispose();
      }
      if (!current() || bytes == null) return;
      final lines = await _channel.invokeListMethod<String>('recognize', {
        'width': width,
        'height': height,
        'pixels': bytes.buffer.asUint8List(
          bytes.offsetInBytes,
          bytes.lengthInBytes,
        ),
      });
      if (!current() ||
          lines == null ||
          _clock.elapsedMilliseconds - started > 1500)
        return;
      final text = _history.update(lines);
      if (text == null) return;
      _speaking = true;
      speak(text);
    } catch (_) {
      // Some decoder surfaces cannot be captured. Keep playback independent.
      _next = _clock.elapsedMilliseconds + 3000;
    } finally {
      _busy = false;
    }
  }
}
