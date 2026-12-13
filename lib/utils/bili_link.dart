abstract final class BiliLink {
  static bool isLong(String host) =>
      host == 'bilibili.com' || host.endsWith('.bilibili.com');

  static bool isShort(String host) => const {
    'b23.tv', 'www.b23.tv', 'bili2233.cn', 'www.bili2233.cn',
  }.contains(host);

  static bool allowed(Uri uri) =>
      (uri.scheme == 'http' || uri.scheme == 'https') &&
      uri.userInfo.isEmpty &&
      !uri.hasPort &&
      (isLong(uri.host) || isShort(uri.host));

  static final _url = RegExp(
    r'''https?://[^\s<>"'，。！？、【】（）「」\[\]()]+''',
    caseSensitive: false,
  );

  static Uri? unwrap(Uri wrapper) {
    if (wrapper.scheme != 'accessibilibili' ||
        wrapper.host != 'open' ||
        wrapper.userInfo.isNotEmpty ||
        wrapper.hasPort) {
      return null;
    }
    try {
      return fromText(wrapper.queryParameters['url']);
    } on FormatException {
      return null;
    }
  }

  static Uri? fromText(String? input) {
    try {
      final text = input?.trim().replaceAll(r'\&', '&').replaceAll(r'\_', '_');
      if (text == null || text.length > 16384) return null;
      if (!text.contains(RegExp(r'[\s【】「」，。]'))) {
        final exact = Uri.tryParse(text);
        if (exact != null && allowed(exact)) return exact.replace(scheme: 'https');
      }
      for (final match in _url.allMatches(text)) {
        final link = Uri.tryParse(match[0]!);
        if (link != null && allowed(link)) return link.replace(scheme: 'https');
      }
    } on FormatException {
      return null;
    }
    return null;
  }
}
