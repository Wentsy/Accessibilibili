import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

/// A bounded per-video buffer. No images, request URLs or decoder objects.
final class CaptionLog {
  CaptionLog({this.limit = 18000}) : assert(limit > 0);
  final int limit;
  final _events = Queue<String>();
  bool get isEmpty => _events.isEmpty;
  int _removed = 0;

  static String clip(String value) {
    if (value.length <= 240) return value;
    final last = value.codeUnitAt(239);
    return '${value.substring(0, last >= 0xd800 && last <= 0xdbff ? 239 : 240)}…';
  }

  void add(int ms, String event, Map<String, Object?> fields) {
    if (_events.length >= limit) {
      _events.removeFirst();
      _removed++;
    }
    _events.add(jsonEncode({'ms': ms, 'event': event, ...fields}));
  }

  Future<File?> export(Directory folder, int? cid, int rate) async {
    if (_events.isEmpty) return null;
    final header = jsonEncode({
      'schema': 'caption-log-v1',
      'ocrRules': 4,
      'cid': cid,
      'rate': rate,
      'events': _events.length,
      'dropped': _removed,
      'timeUnit': 'ms',
    });
    final snapshot = [header, ..._events];
    final path =
        '${folder.path}/CaptionLog-${DateTime.now().millisecondsSinceEpoch}.txt';
    await Isolate.run(() => _write(path, snapshot));
    return File(path);
  }

  static Future<void> _write(String path, List<String> rows) async {
    final out = File(path).openWrite(encoding: utf8);
    try {
      for (final row in rows) {
        out.writeln(row);
      }
      await out.flush();
    } finally {
      await out.close();
    }
  }
}
