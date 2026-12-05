import 'dart:async';
import 'dart:io';

import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/utils/extension/string_ext.dart';
import 'package:dio/dio.dart';

class _FatalDownloadException implements Exception {
  final String message;
  const _FatalDownloadException(this.message);
  @override
  String toString() => message;
}

class DownloadManager {
  static const int defaultChunkSize = 8 * 1024 * 1024;

  final String url;
  final List<String> backupUrls;
  final String path;
  final Map<String, String> headers;
  final void Function(int, int)? onReceiveProgress;
  final void Function([Object? error]) onDone;
  final Dio? client;
  final int chunkSize;

  DownloadStatus _status = DownloadStatus.downloading;
  DownloadStatus get status => _status;
  final _cancelToken = CancelToken();
  late Future<void> task;

  DownloadManager({
    required this.url,
    this.backupUrls = const [],
    required this.path,
    this.headers = const {},
    this.client,
    this.chunkSize = defaultChunkSize,
    this.onReceiveProgress,
    required this.onDone,
  }) {
    task = _start();
  }

  List<String> _candidateUrls() {
    final seen = <String>{};
    final result = <String>[];
    for (final raw in [url, ...backupUrls]) {
      if (raw.isEmpty) continue;
      final normalized = raw.http2https;
      if (seen.add(normalized)) {
        result.add(normalized);
      }
    }
    return result;
  }

  static bool _requiresBoundedRange(String targetUrl) {
    final host = Uri.tryParse(targetUrl)?.host;
    return host != null &&
        (host == 'akamaized.net' || host.endsWith('.akamaized.net'));
  }

  Future<void> _start() async {
    try {
      final urls = _candidateUrls();
      if (urls.isEmpty) {
        throw StateError('沒有可用的下載網址');
      }
      final file = File(path);
      int? knownTotal;
      Object? lastError;
      for (final targetUrl in urls) {
        if (_cancelToken.isCancelled) {
          throw StateError('下載已暫停');
        }
        try {
          knownTotal = await _downloadFromUrl(file, targetUrl, knownTotal);
          if (_cancelToken.isCancelled) {
            throw StateError('下載已暫停');
          }
          _status = DownloadStatus.completed;
          onDone();
          return;
        } on _FatalDownloadException {
          rethrow;
        } catch (e) {
          if (_cancelToken.isCancelled) {
            rethrow;
          }
          lastError = e;
        }
      }
      throw lastError ?? StateError('下載失敗');
    } catch (e) {
      if (_status == DownloadStatus.downloading) {
        _status = DownloadStatus.failDownload;
      }
      onDone(e);
    }
  }

  Future<int?> _downloadFromUrl(
    File file,
    String targetUrl,
    int? knownTotal,
  ) async {
    int received = file.existsSync() ? await file.length() : 0;
    bool bounded = _requiresBoundedRange(targetUrl);
    bool notifiedStart = false;
    IOSink? sink;
    try {
      while (true) {
        if (_cancelToken.isCancelled) {
          throw StateError('下載已暫停');
        }
        final String rangeHeader;
        if (bounded) {
          final end = knownTotal != null
              ? (received + chunkSize < knownTotal
                    ? received + chunkSize - 1
                    : knownTotal - 1)
              : received + chunkSize - 1;
          rangeHeader = 'bytes=$received-$end';
        } else {
          rangeHeader = 'bytes=$received-';
        }

        final response = await (client ?? Request.downloadDio)
            .get<ResponseBody>(
              targetUrl,
              options: Options(
                headers: {...headers, 'range': rangeHeader},
                responseType: ResponseType.stream,
                validateStatus: (status) =>
                    status == 200 ||
                    status == 206 ||
                    status == 403 ||
                    status == 416,
              ),
              cancelToken: _cancelToken,
            );
        final body = response.data!;
        final statusCode = response.statusCode;

        if (statusCode == 403) {
          await body.stream.listen(null).cancel();
          if (!bounded) {
            bounded = true;
            continue;
          }
          throw DioException.badResponse(
            statusCode: 403,
            requestOptions: response.requestOptions,
            response: response,
          );
        }

        final contentRange = response.headers.value('content-range');
        if (statusCode == 416) {
          await body.stream.listen(null).cancel();
          final match = RegExp(
            r'^bytes \*/(\d+)$',
          ).firstMatch(contentRange ?? '');
          if (received > 0 &&
              match != null &&
              int.parse(match[1]!) == received) {
            if (_cancelToken.isCancelled) throw StateError('下載已暫停');
            onReceiveProgress?.call(received, received);
            return received;
          }
          // A stale, oversized cache is not a completed file. Start clean on retry.
          if (file.existsSync()) await file.delete();
          throw const _FatalDownloadException('下載範圍失效，請重試');
        }

        int expectedEnd = -1;
        int total;
        if (statusCode == 206) {
          final match = RegExp(
            r'^bytes (\d+)-(\d+)/(\d+)$',
          ).firstMatch(contentRange ?? '');
          if (match == null) {
            await body.stream.listen(null).cancel();
            throw const _FatalDownloadException('伺服器回傳的續傳範圍格式不正確');
          }
          final start = int.parse(match[1]!);
          final end = int.parse(match[2]!);
          total = int.parse(match[3]!);
          if (start != received || end < start || end >= total) {
            await body.stream.listen(null).cancel();
            throw const _FatalDownloadException('伺服器回傳的續傳範圍不完整');
          }
          if (knownTotal != null && total != knownTotal) {
            await body.stream.listen(null).cancel();
            throw StateError('檔案大小不一致');
          }
          knownTotal = total;
          expectedEnd = end;
        } else {
          // Some CDNs ignore Range and send the whole file. Never append that to
          // the partial file, which creates corruption and false completion.
          if (sink != null) {
            await sink.close();
            sink = null;
          }
          received = 0;
          total = body.contentLength;
          if (total > 0) {
            knownTotal = total;
          }
        }

        if (_cancelToken.isCancelled) {
          await body.stream.listen(null).cancel();
          throw StateError('下載已暫停');
        }

        if (sink == null) {
          await file.parent.create(recursive: true);
          sink = file.openWrite(
            mode: received == 0 ? FileMode.writeOnly : FileMode.writeOnlyAppend,
          );
        }

        if (!notifiedStart || statusCode == 200) {
          notifiedStart = true;
          onReceiveProgress?.call(received, total > 0 ? total : 0);
        }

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

        if (_cancelToken.isCancelled) throw StateError('下載已暫停');

        if (statusCode == 206) {
          if (received != expectedEnd + 1) {
            throw StateError('下載分塊不完整，請重試續傳');
          }
          if (received == total) {
            break;
          }
          await sink.flush();
          continue;
        } else {
          if (received == 0 || (total > 0 && received != total)) {
            throw StateError('下載檔案不完整，請重試續傳');
          }
          break;
        }
      }
      await sink.flush();
      await sink.close();
      sink = null;
      onReceiveProgress?.call(received, received);
      return knownTotal ?? received;
    } finally {
      if (sink != null) {
        try {
          await sink.close();
        } catch (_) {}
      }
    }
  }

  Future<void> cancel({required bool isDelete}) {
    if (_status == DownloadStatus.downloading) _status = DownloadStatus.pause;
    if (!_cancelToken.isCancelled) _cancelToken.cancel();
    return task;
  }
}
