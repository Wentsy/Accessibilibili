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
      final context = Get.key.currentState!.overlay!.context;
      _pending = null;
      final link = data['link'];
      if (link is! String) return;
      final uri = Uri.tryParse(link);
      if (uri == null || !BiliLink.allowed(uri)) return;
      if (data['shared'] != true) {
        final open = await showDialog<bool>(
          context: context,
          builder: (dialog) => AlertDialog(
            title: const Text('開啟剪貼簿中的 B 站連結？'),
            content: Text('${uri.host}${uri.path}', maxLines: 3, overflow: TextOverflow.ellipsis),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog, false),
                child: const Text('取消'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(dialog, true),
                child: const Text('開啟'),
              ),
            ],
          ),
        );
        if (data['revision'] is int) {
          await _channel.invokeMethod<void>('handledBiliLink', data['revision']);
        }
        if (open != true || !_active) return;
      }
      await PiliScheme.routePush(uri.replace(scheme: 'https'));
    } on PlatformException {
      // Clipboard access may be restricted.
    } finally {
      _busy = false;
    }
  }
}
