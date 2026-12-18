import 'dart:async';
import 'dart:io';

import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/utils/extension/string_ext.dart';
import 'package:dio/dio.dart';

class DownloadManager {
  static const _chunkSize = 4 * 1024 * 1024;
  final String url;
  final String path;
  final List<String> backupUrls;
  final Map<String, String> headers;
  final void Function(int, int)? onReceiveProgress;
  final void Function([Object? error]) onDone;
  final Dio? client;

  DownloadStatus _status = DownloadStatus.downloading;
  DownloadStatus get status => _status;
  final _cancelToken = CancelToken();
  late Future<void> task;

  DownloadManager({
    required this.url,
    required this.path,
    this.backupUrls = const [],
    this.headers = const {},
    this.client,
    this.onReceiveProgress,
    required this.onDone,
  }) {
    task = _start();
  }

  Future<void> _start() async {
    Object? failure;
    // Only try mirrors for this exact stream. Re-open the file on each
    // attempt so the Range starts after the last successfully flushed byte.
    final mirrors = {
      url.http2https,
      for (final u in backupUrls)
        if (u.isNotEmpty) u.http2https,
    };
    for (final mirror in mirrors.take(4)) {
      if (_cancelToken.isCancelled) break;
      try {
        while (!await _transfer(mirror)) {
          if (_cancelToken.isCancelled) throw StateError('下載已暫停');
        }
        failure = null;
        break;
      } catch (error) {
        failure = error;
        if (error is FileSystemException) break;
      }
    }
    if (_cancelToken.isCancelled) {
      onDone(StateError('下載已暫停'));
    } else if (failure != null) {
      _status = DownloadStatus.failDownload;
      onDone(failure);
    } else {
      _status = DownloadStatus.completed;
      onDone();
    }
  }

  Future<bool> _transfer(String mirror) async {
    IOSink? sink;
    try {
      final file = File(path);
      int received = file.existsSync() ? await file.length() : 0;
      final response = await (client ?? Request.http11Dio).get<ResponseBody>(
        mirror,
        options: Options(
          // Some media CDNs reject both whole-file and open-ended requests.
          // Use bounded ranges even on the first audio/video request.
          headers: {
            ...headers,
            'range': 'bytes=$received-${received + _chunkSize - 1}',
          },
          responseType: ResponseType.stream,
          receiveTimeout: const Duration(seconds: 15),
          validateStatus: (status) =>
              status == 200 || status == 206 || status == 416,
        ),
        cancelToken: _cancelToken,
      );
      final body = response.data!;
      final range = response.headers.value('content-range');
      if (response.statusCode == 416) {
        await body.stream.listen(null).cancel();
        final match = RegExp(r'^bytes \*/(\d+)$').firstMatch(range ?? '');
        if (received > 0 && match != null && int.parse(match[1]!) == received) {
          if (_cancelToken.isCancelled) throw StateError('下載已暫停');
          onReceiveProgress?.call(received, received);
          return true;
        }
        // A stale, oversized cache is not a completed file. Start clean on retry.
        if (file.existsSync()) await file.delete();
        throw StateError('下載範圍失效，請重試');
      }
      final mime = response.headers.value('content-type')?.toLowerCase() ?? '';
      if (mime.startsWith('text/html') || mime.startsWith('application/json')) {
        await body.stream.listen(null).cancel();
        throw StateError('下載網址未回傳影音');
      }
      int total;
      int? rangeEnd;
      if (response.statusCode == 206) {
        final match = RegExp(r'^bytes (\d+)-(\d+)/(\d+)$')
            .firstMatch(range ?? '');
        if (match == null ||
            int.parse(match[1]!) != received ||
            int.parse(match[2]!) < received ||
            int.parse(match[2]!) >= int.parse(match[3]!)) {
          await body.stream.listen(null).cancel();
          throw StateError('伺服器回傳的續傳範圍不完整');
        }
        total = int.parse(match[3]!);
        rangeEnd = int.parse(match[2]!) + 1;
      } else {
        // Some CDNs ignore Range and send the whole file. Never append that to
        // the partial file, which creates corruption and false completion.
        received = 0;
        total = body.contentLength;
      }
      if (_cancelToken.isCancelled) {
        await body.stream.listen(null).cancel();
        throw StateError('下載已暫停');
      }
      await file.parent.create(recursive: true);
      sink = file.openWrite(
        mode: received == 0 ? FileMode.writeOnly : FileMode.writeOnlyAppend,
      );
      onReceiveProgress?.call(received, total > 0 ? total : 0);
      int? last;
      await for (final chunk in body.stream) {
        if (_cancelToken.isCancelled) throw StateError('下載已暫停');
        sink.add(chunk);
        received += chunk.length;
        final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
        if (last != now) {
          last = now;
          onReceiveProgress?.call(received, total > 0 ? total : received);
        }
      }
      await sink.flush();
      await sink.close();
      sink = null;
      if (_cancelToken.isCancelled) throw StateError('下載已暫停');
      if (rangeEnd != null && received == rangeEnd && received < total)
        return false;
      if (received == 0 || (total > 0 && received != total)) {
        throw StateError('下載檔案不完整，請重試續傳');
      }
      onReceiveProgress?.call(received, received);
      return true;
    } catch (e) {
      if (sink != null) {
        try {
          await sink.close();
        } catch (_) {}
      }
      rethrow;
    }
  }

  Future<void> cancel({required bool isDelete}) {
    if (_status == DownloadStatus.downloading) _status = DownloadStatus.pause;
    if (!_cancelToken.isCancelled) _cancelToken.cancel();
    return task;
  }
}
