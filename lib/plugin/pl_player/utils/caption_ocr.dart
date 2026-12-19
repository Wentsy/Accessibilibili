import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show WidgetsBinding;

import 'caption_band.dart';
import 'caption_context.dart';
import 'caption_decision.dart';
import 'caption_overlay.dart';
import 'caption_scan.dart';
import 'chinese_caption.dart';

/// Driven by playback ticks. Never queue frames or keep an image after reading.
final class CaptionOcr {
  CaptionOcr(this.speak, this.stop);

  final Future<String> Function(String, bool, String) speak;
  CaptionRecovery _recovery = CaptionRecovery();
  int _speechId = 0;
  static int _sequence = 0;
  final _events = <({String line, String? id})>[];
  int _position = 0;

  Future<String> get report async {
    final snapshot = _events.toList();
    final states = <String, List<String>>{};
    try {
      final events = await _channel.invokeListMethod<Object?>('speechEvents');
      for (final event in events ?? const []) {
        if (event case {'id': String id, 'event': String state}) {
          (states[id] ??= []).add(state);
        }
      }
    } on PlatformException {
      // Keep the local record if iOS cannot supply delegate events.
    } on MissingPluginException {
      // An older host may not expose the speech callbacks.
    }
    return snapshot
        .map((e) {
          final status = states[e.id];
          return status == null ? e.line : "${e.line} [${status.join(' > ')}]";
        })
        .join('\n');
  }

  // In memory only. Bound each line and clear it with the playback session.
  static String _preview(String text) => String.fromCharCodes(
    text.replaceAll(RegExp(r'\s+'), ' ').runes.take(240),
  );

  void _record(String event, {String? id}) {
    if (_events.length >= 320) _events.removeAt(0);
    _events.add((line: '$_position $event', id: id));
  }

  final void Function() stop;
  static const _channel = MethodChannel('accessibilibili/cc_speech');
  final _clock = Stopwatch()..start();
  bool enabled = false;
  CaptionOverlay _overlay = CaptionOverlay(null);

  void start(String? uploader) {
    _events.clear();
    _side.reset();
    _band = CaptionBand();
    _overlay = CaptionOverlay(uploader);
    _marks = CaptionMarks();
    _english = EnglishFallback();
    enabled = true;
  }

  final _ink = CaptionInk();
  final _side = CaptionSideMessage();
  final _decision = CaptionDecision();
  final _block = CaptionBlock();
  Timer? _deadline;
  String? _previous;
  CaptionBand _band = CaptionBand();
  CaptionScan _scan = CaptionScan();
  bool _busy = false;
  int _generation = 0;
  int _next = 0;
  int _surveyDue = 0;
  Uint8List? _probe;
  final _history = CaptionHistory(ocr: true, englishFallback: true);
  final _echo = CaptionEcho();
  CaptionMarks _marks = CaptionMarks();
  EnglishFallback _english = EnglishFallback();
  bool _speaking = false;

  void silence() {
    _generation++;
    _speechId++;
    _recovery = CaptionRecovery();
    if (!enabled) _events.clear();
    _deadline?.cancel();
    _deadline = null;
    _decision.reset();
    _block.reset();
    _history.reset();
    _echo.reset();
    _english.resetSamples();
    _overlay.resetPosition();
    _ink.reset();
    _side.reset();
    _previous = null;
    if (!enabled) _band = CaptionBand();
    _probe = null;
    _scan = CaptionScan();
    _next = 0;
    if (_speaking) stop();
    _speaking = false;
  }

  void tick(int textureId, Duration position) {
    if (!enabled ||
        _busy ||
        _clock.elapsedMilliseconds < _next ||
        WidgetsBinding.instance.lifecycleState !=
            ui.AppLifecycleState.resumed) {
      return;
    }
    _position = position.inMilliseconds;
    _busy = true;
    final now = _clock.elapsedMilliseconds;
    final probe = now + 90 < _surveyDue && _band.retry(now) != null
        ? _probe
        : null;
    _probe = null;
    _next = probe == null ? now + 500 : _surveyDue;
    unawaited(_read(textureId, _generation, probe));
  }

  Future<void> _read(int textureId, int generation, Uint8List? probe) async {
    bool current() =>
        enabled &&
        generation == _generation &&
        WidgetsBinding.instance.lifecycleState == ui.AppLifecycleState.resumed;
    final started = _clock.elapsedMilliseconds;
    final originalDue = _surveyDue;
    try {
      // Only metadata and strings cross the platform channel.
      final window = probe == null ? _band.window(started) : null;
      final retry = _band.retry(started);
      final response = await _channel.invokeMapMethod<String, Object?>(
        'recognize',
        {
          'id': textureId,
          'previous': _previous,
          'learned': retry != null,
          if (probe != null) 'probe': probe,
          'focusWidth': probe != null ? .58 : _scan.focusWidth,
          'bottom': window?.bottom ?? _scan.bottom,
          'top': window?.top ?? _scan.top,
          if (retry == null)
            ..._scan.retryBand(started)
          else ...{
            'retryLow': retry.low,
            'retryHigh': retry.high,
          },
          if (probe == null)
            ..._scan.plan(started)
          else ...{
            'first': 'normal',
            'second': 'white',
          },
        },
      );
      if (!current()) return;
      final elapsed = _clock.elapsedMilliseconds - started;
      if (response == null || elapsed > 1500) {
        _record(response == null ? 'no-frame' : 'late $elapsed');
        return;
      }
      if (response['skip'] == true) return;
      var weak = 0;
      final lines = response['lines'] as List;
      final separated = lines.any(
        (r) =>
            r is Map &&
            (r['isolated'] == true || r['alternateIsolated'] == true),
      );
      final native =
          "seen=${response['seen']} low=${response['rejected']} crop=${response['center']} width=${response['width']}% auto=${response['adaptive']} layer=$separated contrast=${response['contrast']} error=${response['failed']}";
      final rows = <CaptionRow>[];
      final scores = <double, double>{};
      final agreed = <(double, String)>{};
      _previous = null;
      for (final line in lines) {
        if (line case {'text': String value, 'y': num y, 'height': num h}) {
          var text = value;
          var confidence = 0.0;
          if (line case {'confidence': num score})
            confidence = score.toDouble();
          if (line case {'ink': Uint8List _}) _previous = value;
          if (line case {
            'alternate': String other,
            'confidence': num score,
            'alternateConfidence': num otherScore,
          }) {
            if (CaptionInk.agreed(value, score, other, otherScore)) {
              agreed.add((y.toDouble(), value));
            }
            text = CaptionInk.choose(
              value,
              score,
              other,
              otherScore,
              choices:
                  (line['choices'] as List?)?.whereType<String>() ?? const [],
              alternateChoices:
                  (line['alternateChoices'] as List?)?.whereType<String>() ??
                  const [],
              isolated: line['isolated'] == true,
              alternateIsolated: line['alternateIsolated'] == true,
            );
            if (text == other) confidence = otherScore.toDouble();
          }
          if (line case {'left': num l, 'right': num r}) {
            final cleaned = _side.clean(
              text,
              y.toDouble(),
              l.toDouble(),
              r.toDouble(),
              _clock.elapsedMilliseconds,
            );
            if (cleaned != text) {
              _record('side-message');
              text = cleaned;
            }
          }
          if (line case {'centered': true}) {
            if (confidence < .45) {
              weak++;
              if (!_recovery.confirm(
                text,
                y.toDouble(),
                _clock.elapsedMilliseconds,
              ))
                continue;
            }
          }
          scores[y.toDouble()] = confidence;
          rows.add((text: text, y: y.toDouble(), height: h.toDouble()));
        }
      }
      if (probe != null && rows.isEmpty) return;
      final sample = _clock.elapsedMilliseconds;
      final rawZh = rows
          .where((r) => ChineseCaption.isChineseRow(r.text))
          .length;
      final clean = _marks.filter(rows, sample);
      final chinese = _overlay.select(clean);
      final selected = _band.select(
        _english.select(
          clean.where(_overlay.canReadEnglish).toList(),
          chinese,
          sample,
        ),
        sample,
      );
      if (weak == 0 && chinese.isNotEmpty) _recovery.clearWeak();
      _record(
        'ms=$elapsed rows=${lines.length} $native weak=$weak '
        'probe=${probe != null} focus=${probe == null ? _scan.focusWidth : .58} rawZh=$rawZh clean=${clean.length} zh=${chinese.length} selected=${selected.length} '
        'ocr=${_preview(selected.map((r) => r.text).join(" / "))}',
      );
      if (probe != null && selected.isEmpty) return;
      final deferred = _recovery.take(selected);
      if (deferred != null) unawaited(_submit(deferred, false));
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
      if (selected.length != 1) {
        _side.reset();
      } else if (profile != null) {
        _side.remember(selected.single, left, right, sample);
      }
      _ink.stabilize(selected, profile, left: left, right: right);
      if (_block.pending && !_block.accepts(selected)) {
        _deadline?.cancel();
        _deadline = null;
        _deliver(_block.flush());
      }
      String? ready;
      if (selected.isEmpty) {
        ready = _decision.blank();
        if (ready == null) _history.update([]);
      } else if (selected.length == 1) {
        final row = selected.single;
        final stableDialogue =
            _ink.sameStrokes && _decision.matchesVisibleDialogue(row.text);
        if (stableDialogue) _record('stable-dialogue');
        if (_english.newChineseTurn &&
            !stableDialogue &&
            !_decision.sameReading(
              row.text,
              sameStrokes: _ink.sameStrokes,
              changedTranslation: true,
            )) {
          final prior = _decision.flush();
          if (prior != null) _deliver([prior]);
          _deadline?.cancel();
          _deadline = null;
          _decision.reset();
          _echo.newTurn(_clock.elapsedMilliseconds);
        }
        // Do not lock the first OCR guess while still collecting evidence.
        final instant =
            !_decision.pending && agreed.contains((row.y, row.text));
        ready = _decision.observe(
          row.text,
          scores[row.y] ?? 0,
          sameStrokes: _ink.sameStrokes,
          rowY: row.y,
        );
        if (instant &&
            ready == null &&
            _decision.pending &&
            !_decision.waitingForQuestion) {
          ready = _decision.flush();
          if (ready != null) _record('same-frame');
        }
      } else {
        final prior = _decision.flush();
        if (prior != null) {
          _deliver([prior]);
          _deadline?.cancel();
          _deadline = null;
        }
        _decision.reset();
        final block = _block.observe(selected, scores);
        if (block != null) _deliver(block);
      }
      final confirm = _decision.needsTieBreak || _block.needsTieBreak;
      final pending = _decision.pending || _block.pending;
      if (confirm) _record('confirm-glyph');
      if (!pending || ready != null || confirm) {
        _deadline?.cancel();
        _deadline = null;
      }
      if (ready != null) _deliver([ready]);
      if (pending) {
        _deadline ??= Timer(
          Duration(
            milliseconds: _decision.waitingForQuestion
                ? 800
                : CaptionDecision.maxWaitMs,
          ),
          () {
            _deadline = null;
            if (!current()) {
              _decision.reset();
              _block.reset();
              return;
            }
            if (_block.pending) _deliver(_block.flush());
            final best = _decision.flush();
            if (best != null) _deliver([best]);
          },
        );
      }
      final now = _clock.elapsedMilliseconds;
      final mode = lines.isEmpty ? null : (lines.first as Map)['pass'];
      final pass = CaptionPass.values.firstWhere(
        (p) => p.name == mode,
        orElse: () => CaptionPass.normal,
      );
      final interval = _scan.observe(
        selected,
        now,
        changed: ready != null,
        weak: weak > 0,
        elapsed: now - started,
        pending: pending,
        pass: pass,
      );
      // Start-to-start cadence. The busy flag prevents overlapping captures.
      _surveyDue = started + interval;
      _next = _surveyDue;
      if (probe != null) {
        // Preserve a full survey after a speculative hit as well.
        _next = _next < originalDue ? _next : originalDue;
      } else if (profile != null &&
          retry != null &&
          !pending &&
          (selected.single.y - (retry.low + retry.high) / 2).abs() < .04) {
        final delay = _scan.probeDelay(started, now - started, interval);
        if (delay != null) {
          _probe = profile;
          _next = started + delay;
        }
      }
    } catch (error) {
      if (!current()) return;
      _record('exception ${error.runtimeType}');
      // Some decoder surfaces cannot be captured. Keep playback independent.
      _next = probe == null ? _clock.elapsedMilliseconds + 3000 : originalDue;
    } finally {
      _busy = false;
    }
  }

  void _deliver(List<String> lines) {
    final raw = _history.update(lines, confirmed: lines.length == 1);
    if (raw == null) {
      _record('history');
      return;
    }
    final text = _echo.filter(
      raw,
      _clock.elapsedMilliseconds,
      continuation: _history.continuation,
      expanded: lines.length == 1 ? lines.single : null,
    );
    if (text == null) {
      _record('echo');
      return;
    }
    _speaking = true;
    final follow = _scan.shouldAppend(_clock.elapsedMilliseconds, text);
    unawaited(_submit(text, follow || _history.continuation));
  }

  Future<void> _submit(String text, bool append) async {
    final id = ++_speechId;
    _recovery.defer(null);
    final token = (++_sequence).toString();
    _record('send#$token append=$append text=${_preview(text)}', id: token);
    final status = await speak(text, append, token);
    if (id != _speechId) return;
    _record('speech#$token=$status');
    if (status == 'focus') _recovery.defer(text);
  }
}
