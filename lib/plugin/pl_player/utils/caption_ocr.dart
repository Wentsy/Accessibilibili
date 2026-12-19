import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show WidgetsBinding;

import 'caption_overlay.dart';
import 'caption_scan.dart';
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

  final _ink = CaptionInk();
  String? _previous;
  CaptionScan _scan = CaptionScan();
  bool _busy = false;
  int _generation = 0;
  int _next = 0;
  final _history = CaptionHistory(ocr: true);
  bool _speaking = false;

  void silence() {
    _generation++;
    _history.reset();
    _ink.reset();
    _previous = null;
    _scan = CaptionScan();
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
    _next = _clock.elapsedMilliseconds + 500;
    unawaited(_read(textureId, _generation));
  }

  Future<void> _read(int textureId, int generation) async {
    bool current() =>
        enabled &&
        generation == _generation &&
        WidgetsBinding.instance.lifecycleState == ui.AppLifecycleState.resumed;
    final started = _clock.elapsedMilliseconds;
    try {
      // Only metadata and strings cross the platform channel.
      final lines = await _channel.invokeListMethod<Object?>('recognize', {
        'id': textureId,
        'previous': _previous,
        'bottom': _scan.bottom,
        'top': _scan.top,
        ..._scan.retryBand(started),
        ..._scan.plan(started),
      });
      if (!current() ||
          lines == null ||
          _clock.elapsedMilliseconds - started > 1500) {
        return;
      }
      final rows = <CaptionRow>[];
      _previous = null;
      for (final line in lines) {
        if (line case {'text': String value, 'y': num y, 'height': num h}) {
          var text = value;
          if (line case {'ink': Uint8List _}) _previous = value;
          if (line case {
            'alternate': String other,
            'confidence': num score,
            'alternateConfidence': num otherScore,
          }) {
            text = CaptionInk.choose(value, score, other, otherScore);
          }
          rows.add((text: text, y: y.toDouble(), height: h.toDouble()));
        }
      }
      final selected = _overlay.select(rows);
      Uint8List? profile;
      double left = 0, right = 1;
      if (selected.length == 1) {
        for (final line in lines) {
          if (line
              case {
                'ink': Uint8List data,
                'y': num y,
                'left': num l,
                'right': num r,
              }
              when y == selected.single.y) {
            profile = data;
            left = l.toDouble();
            right = r.toDouble();
          }
        }
      }
      final text = _history.update(
        _ink.stabilize(selected, profile, left: left, right: right),
      );
      final now = _clock.elapsedMilliseconds;
      final mode = lines.isEmpty ? null : (lines.first as Map)['pass'];
      final pass = CaptionPass.values.firstWhere(
        (p) => p.name == mode,
        orElse: () => CaptionPass.normal,
      );
      final interval = _scan.observe(
        selected,
        now,
        changed: text != null,
        pass: pass,
      );
      // Deduct processing time, but give slower devices a breather.
      _next = (started + interval).clamp(now + 65, now + 500);
      if (text == null) return;
      _speaking = true;
      final follow = _scan.shouldAppend(now, text);
      speak(text, follow || _history.continuation);
    } catch (_) {
      // Some decoder surfaces cannot be captured. Keep playback independent.
      _next = _clock.elapsedMilliseconds + 3000;
    } finally {
      _busy = false;
    }
  }
}
