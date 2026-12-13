import 'dart:async';

import 'package:PiliPlus/utils/app_scheme.dart';
import 'package:PiliPlus/utils/bili_link.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

// Keep observing even when the home page is covered by a video route.
class IosBiliInbox with WidgetsBindingObserver {
  static const _channel = MethodChannel('accessibilibili/accessibility');
  Timer? _timer;
  bool _active = false;
  bool _busy = false;
  bool _backgrounded = false;
  Map<String, dynamic>? _pending;
  bool _retryOnResume = false;
  int _retries = 0;

  void start() {
    _active = true;
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _schedule());
  }

  void stop() {
    _active = false;
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _backgrounded = true;
      _timer?.cancel();
    } else if (state == AppLifecycleState.resumed &&
        (_backgrounded || _retryOnResume || _pending != null)) {
      _retries = 0;
      _backgrounded = false;
      _schedule();
    }
  }

  void _schedule() {
    if (!_active) return;
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 450), _check);
  }

  bool _ready() {
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      _retryOnResume = true;
      return false;
    }
    _retryOnResume = false;
    if (Get.key.currentState?.overlay?.mounted != true) {
      if (_retries++ < 6) _schedule();
      return false;
    }
    return true;
  }

  Future<void> _check() async {
    if (!_active || _busy || _backgrounded) return;
    if (!_ready()) return;
    _busy = true;
    try {
      final data = _pending ??
          await _channel.invokeMapMethod<String, dynamic>('pendingBiliLink');
      if (!_active || data == null) return;
      if (data['retry'] == true) {
        if (_retries++ < 6) _schedule();
        return;
      }
      // iOS can return the value before its paste permission sheet disappears.
      _pending = data;
      await Future<void>.delayed(const Duration(milliseconds: 250));
      if (!_active || !_ready()) return;
      _pending = null;
      final link = data['link'];
      if (link is! String) return;
      final uri = Uri.tryParse(link);
      if (uri == null || !BiliLink.allowed(uri)) return;
      if (data['shared'] != true && data['confirmed'] != true) return;
      await PiliScheme.routePush(uri.replace(scheme: 'https'));
    } on PlatformException {
      // Clipboard access may be restricted.
    } finally {
      _busy = false;
    }
  }
}

class BiliPasteButton extends StatelessWidget {
  const BiliPasteButton({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: '貼上 B 站連結',
    icon: const Icon(Icons.content_paste),
    onPressed: () async {
      final uri = await showDialog<Uri>(
        context: context,
        builder: (_) => const _PasteLinkDialog(),
      );
      if (uri != null) await PiliScheme.routePush(uri);
    },
  );
}

class _PasteLinkDialog extends StatefulWidget {
  const _PasteLinkDialog();

  @override
  State<_PasteLinkDialog> createState() => _PasteLinkDialogState();
}

class _PasteLinkDialogState extends State<_PasteLinkDialog> {
  final _text = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _open() {
    final uri = BiliLink.fromText(_text.text);
    if (uri != null) {
      Navigator.pop(context, uri);
      return;
    }
    setState(() {
      _error = '找不到 B 站網址，請在微信選「複製連結」再貼上。';
    });
  }

  Future<void> _paste() async {
    String? value;
    try {
      value = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    } on PlatformException {
      value = null;
    }
    if (!mounted) return;
    if (value == null || value.trim().isEmpty) {
      setState(() => _error = '未讀到文字，請檢查貼上權限，或在輸入框手動貼上。');
      return;
    }
    _text.text = value;
    _open();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('貼上 B 站連結'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          controller: _text,
          decoration: const InputDecoration(labelText: '網址或含連結的分享文字'),
          autocorrect: false,
          enableSuggestions: false,
          onSubmitted: (_) => _open(),
        ),
        if (_error != null)
          Semantics(liveRegion: true, child: Text(_error!)),
      ],
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('取消')),
      TextButton(onPressed: _paste, child: const Text('從剪貼簿貼上並開啟')),
      TextButton(onPressed: _open, child: const Text('開啟輸入的網址')),
    ],
  );
}
