import 'package:PiliPlus/utils/bili_link.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('WeChat text, titles, escaped query separators and card without URL', () {
    const url = 'https://m.bilibili.com/video/BV1nZGA65EYA?p=2&t=73';
    expect(BiliLink.fromText('【分享】影片\n$url，快看看'), Uri.parse(url));
    expect(BiliLink.fromText(url.replaceAll('&', r'\&')), Uri.parse(url));
    expect(BiliLink.fromText('【影片】https://b23.tv/AbC'), Uri.parse('https://b23.tv/AbC'));
    expect(BiliLink.fromText('微信分享卡片'), isNull);
    expect(BiliLink.fromText('https://b23.tv.example.org/test'), isNull);
  });

  Uri? open(String text) => BiliLink.unwrap(Uri(
    scheme: 'accessibilibili',
    host: 'open',
    queryParameters: {'url': text},
  ));

  test('Sharing preserves parts, timestamps, fragments and encoded parameters', () {
    for (final url in [
      'https://www.bilibili.com/video/BV1xx411c7mD/?p=2&t=73#reply123',
      'https://m.bilibili.com/video/av123?share_source=copy%26link',
      'https://m.bilibili.com/video/BV1nZGA65EYA?_unique_id_=test&code=example&state=&site=OVERSEAS&lang=zh-Hant',
      'https://live.bilibili.com/123',
      'https://space.bilibili.com/123',
      'https://t.bilibili.com/123',
      'https://www.bilibili.com/bangumi/play/ep123',
      'https://bili2233.cn/aBc',
    ]) {
      expect(open(url), Uri.parse(url));
    }
  });

  test('accepts a mobile share message and upgrades HTTP', () {
    expect(open('【影片】哔哩哔哩 http://b23.tv/AbC，快來看'),
        Uri.parse('https://b23.tv/AbC'));
  });

  test('rejects unrelated hosts, credentials and other schemes', () {
    for (final url in [
      'https://b23.tv.example.org/x',
      'https://fakebilibili.com/video/av123',
      'https://example.org@www.bilibili.com/video/av123',
      'javascript:alert(1)',
      'file:///private/test',
    ]) {
      expect(open(url), isNull);
    }
  });
}
