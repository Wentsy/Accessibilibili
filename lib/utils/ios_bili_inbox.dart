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
    } else if (state == AppLifecycleState.resumed && _backgrounded) {
      _backgrounded = false;
      _schedule();
    }
  }

  void _schedule() {
    if (!_active) return;
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 450), _check);
  }

  Future<void> _check() async {
    if (!_active || _busy || _backgrounded || Get.overlayContext == null) return;
    _busy = true;
    try {
      final data = await _channel.invokeMapMethod<String, dynamic>('pendingBiliLink');
      final link = data?['link'];
      if (!_active || link is! String) return;
      final uri = Uri.tryParse(link);
      if (uri == null || !BiliLink.allowed(uri)) return;
      final context = Get.overlayContext;
      if (context == null || !context.mounted) return;
      if (data?['shared'] != true) {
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
