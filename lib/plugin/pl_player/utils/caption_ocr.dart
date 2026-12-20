import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show WidgetsBinding;

import 'caption_band.dart';
import 'caption_context.dart';
import 'caption_decision.dart';
import 'caption_overlay.dart';
import 'caption_notice.dart';
import 'caption_log.dart';
import 'caption_preview.dart';
import 'caption_proof.dart';
import 'caption_scan.dart';
import 'chinese_caption.dart';

/// Driven by playback ticks. Never queue frames or keep an image after reading.
final class CaptionOcr {
  CaptionOcr(this.speak, this.stop);
  CaptionLog log = CaptionLog();

  final Future<String> Function(String, bool) speak;
  CaptionRecovery _recovery = CaptionRecovery();
  int _speechId = 0;
  final void Function() stop;
  static const _channel = MethodChannel('accessibilibili/cc_speech');
  final _clock = Stopwatch()..start();
  bool enabled = false;
  CaptionOverlay _overlay = CaptionOverlay(null);

  void start(String? uploader) {
    registerCaptionLicense();
    _disabled = false;
    _usedPreview = false;
    _band = CaptionBand();
    _overlay = CaptionOverlay(uploader);
    _marks = CaptionMarks();
    _english = EnglishFallback();
    enabled = true;
  }

  final _ink = CaptionInk();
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
  bool _extraSurvey = false;
  Uint8List? _probe;
  final _history = CaptionHistory(ocr: true, englishFallback: true);
  final _echo = CaptionEcho();
  CaptionMarks _marks = CaptionMarks();
  EnglishFallback _english = EnglishFallback();
  bool _speaking = false;

  CaptionPreviewClock _media = CaptionPreviewClock();
  bool _preparing = false;
  bool _preview = false;
  bool _disabled = false;
  int _prepareAt = 0;
  bool _usedPreview = false;
  bool get previewActive => enabled && _preview && _usedPreview;

  void onBuffering() {
    if (_preview) _disabled = true;
  }

  void _endPreview() {
    if (!_preview) return;
    _preview = false;
    _usedPreview = false;
    unawaited(_channel.invokeMethod<void>('stopPreview').catchError((_) {}));
  }

  Future<void> _prepare(
    String source,
    String agent,
    int ms,
    int generation,
  ) async {
    _preparing = true;
    _preview = true;
    var ok = false;
    try {
      ok =
          await _channel.invokeMethod<bool>('preparePreview', {
            'source': source,
            'agent': agent,
            'ms': ms,
          }) ==
          true;
    } catch (_) {
      // An unsupported decoder must leave live OCR operational.
    } finally {
      _preparing = false;
      if (generation == _generation && !ok) {
        _disabled = true;
        _endPreview();
      }
    }
  }

  void silence() {
    _endPreview();
    _media = CaptionPreviewClock();
    _prepareAt = 0;
    _generation++;
    _speechId++;
    _recovery = CaptionRecovery();
    _deadline?.cancel();
    _deadline = null;
    _decision.reset();
    _block.reset();
    _history.reset();
    _echo.reset();
    _english.resetSamples();
    _overlay.resetPosition();
    _ink.reset();
    _previous = null;
    if (!enabled) _band = CaptionBand();
    _probe = null;
    _extraSurvey = false;
    _scan = CaptionScan();
    _next = 0;
    if (_speaking) stop();
    _speaking = false;
  }

  void tick(
    int textureId,
    int ms, {
    required String? source,
    required String agent,
    required bool local,
    required int bufferMs,
    required double rate,
  }) {
    if (!enabled ||
        WidgetsBinding.instance.lifecycleState != ui.AppLifecycleState.resumed)
      return;
    if (ms < _media.position - 250 ||
        ms > _media.position + 1500 && _media.position > 0) {
      silence();
    }
    _media.position = ms;
    _media.drain(_send);
    if (source == null || rate != 1 || (!local && bufferMs < 5000)) {
      if (_preview && !local && bufferMs < 5000) _disabled = true;
      _endPreview();
    } else if (!_disabled &&
        !_preparing &&
        ms >= _prepareAt &&
        (local || _preview || bufferMs >= 10000)) {
      _prepareAt = ms + 140;
      unawaited(_prepare(source, agent, ms, _generation));
    }
    if (_busy || _clock.elapsedMilliseconds < _next) {
      return;
    }
    _busy = true;
    final now = _clock.elapsedMilliseconds;
    final probe = now + 90 < _surveyDue && _band.retry(now) != null
        ? _probe
        : null;
    _probe = null;
    final extra = _extraSurvey && now + 90 < _surveyDue;
    _extraSurvey = false;
    _next = probe == null && !extra ? now + 500 : _surveyDue;
    unawaited(_read(textureId, _generation, probe, extra));
  }

  Future<void> _read(
    int textureId,
    int generation,
    Uint8List? probe,
    bool extra,
  ) async {
    bool current() =>
        enabled &&
        generation == _generation &&
        WidgetsBinding.instance.lifecycleState == ui.AppLifecycleState.resumed;
    final started = _clock.elapsedMilliseconds;
    final originalDue = _surveyDue;
    final position = _media.position;
    try {
      // Only metadata and strings cross the platform channel.
      final window = probe == null ? _band.window(started) : null;
      final retry = _band.retry(started);
      final response = await _channel.invokeMapMethod<String, Object?>(
        'recognize',
        {
          'id': textureId,
          if (_preview) 'previewMs': position,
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
        return;
      }
      if (_preview && elapsed > 450) {
        _disabled = true;
        _endPreview();
      }
      final ahead = response['frameMs'] as int?;
      if (ahead != null && _preview) _usedPreview = true;
      if (response['skip'] == true) return;
      if (!_media.sample(ahead ?? position)) {
        _next = _clock.elapsedMilliseconds + 80;
        return;
      }
      final frame = ahead ?? position;
      var weak = 0;
      final lines = response['lines'] as List;
      final rows = <CaptionRow>[];
      final scores = <double, double>{};
      final disputed = <double>{};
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
              agreed.add((y.toDouble(), CaptionProof.clean(value)));
            }
            if (CaptionProof.variant(value, other)) disputed.add(y.toDouble());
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
            if (line['isolated'] != true && line['alternateIsolated'] != true) {
              text = CaptionProof.choose(value, score, other, otherScore, text);
            }
            // For a one-frame caption the second crop can be the only
            // strong observation. Do not downgrade identical text.
            if (text == other && (text != value || otherScore > confidence)) {
              confidence = otherScore.toDouble();
            }
          }
          final chosen = text;
          text = CaptionProof.clean(text);
          if (rows.length < 6 && weak < 6) {
            log.add(frame, 'ocr', {
              'y': y.isFinite ? y.toDouble() : null,
              'raw': CaptionLog.clip(value),
              'score': line['confidence']?.toString(),
              if (line['alternate'] case String alt) ...{
                'alt': CaptionLog.clip(alt),
                'altScore': line['alternateConfidence']?.toString(),
                'isolated': line['isolated'] == true,
                'altIsolated': line['alternateIsolated'] == true,
              },
              'chosen': CaptionLog.clip(chosen),
              'clean': CaptionLog.clip(text),
            });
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
      log.add(frame, 'frame', {
        'playMs': position,
        'costMs': elapsed,
        'probe': probe != null,
        'extra': extra,
        'rows': lines.length,
        'weak': weak,
        'selected': [
          for (final row in selected.take(4)) CaptionLog.clip(row.text),
        ],
      });
      if (weak == 0 && chinese.isNotEmpty) _recovery.clearWeak();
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
          contested: disputed.contains(row.y),
        );
        if (instant &&
            !_media.active &&
            ready == null &&
            _decision.pending &&
            !_decision.waitingForQuestion) {
          ready = _decision.flush();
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
      final pending = _decision.pending || _block.pending;
      if (!pending || ready != null) {
        _deadline?.cancel();
        _deadline = null;
      }
      if (ready != null) _deliver([ready]);
      _media.finish(pending);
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
      // Ease into preview without jumping over a short opening line.
      final ramp = ahead != null && ahead - position < 420 && elapsed < 300;
      // Use spare time for the second vote without adding a Vision pass.
      // Keep the burst limiter, and never restart the deadline on a tie.
      final fast = pending && interval < 500 && now - started < 150;
      _surveyDue =
          started +
          (fast
              ? 215
              : ramp
              ? interval.clamp(300, 330)
              : interval);
      _next = _surveyDue;
      if (probe != null || extra) {
        // Preserve a full survey after a speculative hit as well.
        _next = _next < originalDue ? _next : originalDue;
      } else if (!ramp &&
          profile != null &&
          retry != null &&
          !pending &&
          (selected.single.y - (retry.low + retry.high) / 2).abs() < .04) {
        final delay = _scan.probeDelay(
          started,
          now - started,
          interval,
          fresh: ready != null,
        );
        if (delay != null) {
          _probe = profile;
          _next = started + delay;
        }
      }
      if (!extra && probe == null && !ramp && _probe == null) {
        _next =
            started +
            _scan.surveyDelay(
              now,
              _surveyDue - started,
              now - started,
              changed: ready != null,
              blank: selected.isEmpty,
              pending: pending,
            );
        _extraSurvey = _next < _surveyDue;
      }
    } catch (_) {
      if (!current()) return;
      // Some decoder surfaces cannot be captured. Keep playback independent.
      _next = probe == null ? _clock.elapsedMilliseconds + 3000 : originalDue;
    } finally {
      _busy = false;
    }
  }

  void _deliver(List<String> lines) {
    final at = _media.takeTime();
    final raw = _history.update(lines, confirmed: lines.length == 1);
    if (raw == null) {
      log.add(at, 'historySkip', {
        'lines': lines.take(4).map(CaptionLog.clip).toList(),
      });
      return;
    }
    final text = _echo.filter(
      raw,
      _clock.elapsedMilliseconds,
      continuation: _history.continuation,
      expanded: lines.length == 1 ? lines.single : null,
    );
    log.add(at, text == null ? 'echoSkip' : 'queued', {
      'raw': CaptionLog.clip(raw),
      'continuation': _history.continuation,
      if (text != null) 'text': CaptionLog.clip(text),
    });
    if (text == null) return;
    _media.enqueue(text, _history.continuation, at: at);
    _media.drain(_send);
  }

  void _send(String text, bool continuation) {
    _speaking = true;
    final follow = _scan.shouldAppend(_clock.elapsedMilliseconds, text);
    unawaited(_submit(text, follow || continuation));
  }

  Future<void> _submit(String text, bool append) async {
    final id = ++_speechId;
    _recovery.defer(null);
    final speech = CaptionProof.pronunciation(text);
    final trace = log;
    final ms = _media.position;
    trace.add(ms, 'send', {
      'id': id,
      'append': append,
      'text': CaptionLog.clip(text),
      'spoken': CaptionLog.clip(speech),
    });
    final status = await speak(speech, append);
    trace.add(ms, 'result', {'id': id, 'status': CaptionLog.clip(status)});
    if (id != _speechId) return;
    if (status == 'focus') _recovery.defer(text);
  }
}
