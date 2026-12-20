import 'dart:convert';
import 'dart:io';

import 'package:PiliPlus/plugin/pl_player/utils/caption_log.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'bounded export is immutable across new captions and preserves UTF-8',
    () async {
      final folder = await Directory.systemTemp.createTemp('caption-test-');
      try {
        final log = CaptionLog(limit: 2);
        expect(await log.export(folder, 7, 100), null);
        log.add(5, 'frame', {});
        log.add(10, 'ocr', {'raw': '第一行\n第二行'});
        log.add(25, 'send', {'text': '字幕🎧'});
        final file = log.export(folder, 7, 100);
        log.add(50, 'frame', {});
        final rows = (await (await file)!.readAsLines())
            .map(jsonDecode)
            .toList();
        expect(rows.length, 3);
        expect(rows[0]['dropped'], 1);
        expect(rows[1]['raw'], '第一行\n第二行');
        expect(rows[2]['text'], '字幕🎧');
        expect(rows[2]['ms'], 25);
        expect(CaptionLog.clip('${'字' * 239}🎧結尾'), '${'字' * 239}…');
      } finally {
        await folder.delete(recursive: true);
      }
    },
  );
}
