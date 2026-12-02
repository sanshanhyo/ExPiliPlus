import 'dart:async';
import 'dart:io';

import 'package:ex_piliplus/http/init.dart';
import 'package:ex_piliplus/models_new/download/bili_download_entry_info.dart';
import 'package:ex_piliplus/utils/extension/string_ext.dart';
import 'package:dio/dio.dart';

class DownloadManager {
  final String url;
  final String path;
  final void Function(int, int)? onReceiveProgress;
  final void Function([Object? error]) onDone;

  DownloadStatus _status = DownloadStatus.downloading;

  DownloadStatus get status => _status;
  final _cancelToken = CancelToken();
  late Future<void> task;

  DownloadManager({
    required this.url,
    required this.path,
    required this.onReceiveProgress,
    required this.onDone,
  }) {
    task = _start();
  }

  Future<void> _start() async {
    IOSink? sink;
    try {
      final file = File(path);
      int received = file.existsSync() ? await file.length() : 0;
      final response = await Request.http11Dio.get<ResponseBody>(
        url.http2https,
        options: Options(
          headers: {'range': 'bytes=$received-'},
          responseType: ResponseType.stream,
          validateStatus: (status) =>
              status == 200 || status == 206 || status == 416,
        ),
        cancelToken: _cancelToken,
      );
      final data = response.data!;
      // Do not open/truncate the local file until the response is validated.
      final stream = StreamIterator(data.stream);
      bool consumed = false;
      try {
        if (_cancelToken.isCancelled) throw _cancelToken.cancelError!;
        final range = response.headers.value('content-range');
        int? total;
        int? expectedBodyLength;
        if (response.statusCode == 416) {
          final match = RegExp(r'^bytes \*/(\d+)$').firstMatch(range ?? '');
          if (match == null ||
              received == 0 ||
              int.parse(match[1]!) != received) {
            throw const HttpException('Invalid range response');
          }
          onReceiveProgress?.call(received, received);
        } else {
          if (response.statusCode == 206) {
            final match = RegExp(r'^bytes (\d+)-(\d+)/(\d+)$')
                .firstMatch(range ?? '');
            if (match == null) {
              throw const HttpException('Missing content range');
            }
            final start = int.parse(match[1]!);
            final end = int.parse(match[2]!);
            total = int.parse(match[3]!);
            if (start != received || end < start || end >= total) {
              throw const HttpException('Unexpected content range');
            }
            expectedBodyLength = end - start + 1;
            if (data.contentLength >= 0 &&
                data.contentLength != expectedBodyLength) {
              throw const HttpException('Inconsistent content length');
            }
          } else {
            // A server may ignore Range and send the whole object instead.
            received = 0;
            if (data.contentLength >= 0) total = data.contentLength;
            expectedBodyLength = total;
          }
          await file.parent.create(recursive: true);
          sink = file.openWrite(
            mode: received == 0 ? FileMode.write : FileMode.append,
          );
          onReceiveProgress?.call(received, total ?? -1);
          int bodyReceived = 0;
          int? last;
          while (await stream.moveNext()) {
            if (_cancelToken.isCancelled) throw _cancelToken.cancelError!;
            final chunk = stream.current;
            bodyReceived += chunk.length;
            if (expectedBodyLength != null &&
                bodyReceived > expectedBodyLength) {
              throw const HttpException('Response exceeds expected length');
            }
            sink.add(chunk);
            received += chunk.length;
            final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
            if (last != now) {
              last = now;
              onReceiveProgress?.call(received, total ?? -1);
            }
          }
          consumed = true;
          if (expectedBodyLength != null &&
              bodyReceived != expectedBodyLength) {
            throw const HttpException('Incomplete download response');
          }
          await sink.flush();
          await sink.close();
          sink = null;
          if (total != null && received != total) {
            throw const HttpException('Download has remaining ranges');
          }
        }
        if (_cancelToken.isCancelled) throw _cancelToken.cancelError!;
        _status = DownloadStatus.completed;
      } finally {
        if (!consumed) await stream.cancel();
      }
    } catch (error) {
      if (sink != null) {
        try {
          await sink.close();
        } catch (_) {}
      }
      if (_status == DownloadStatus.downloading) {
        _status = DownloadStatus.failDownload;
      }
      onDone(error);
      return;
    }
    onDone();
  }

  Future<void> cancel({required bool isDelete}) {
    if (!isDelete && _status == DownloadStatus.downloading) {
      _status = DownloadStatus.pause;
    }
    if (!_cancelToken.isCancelled) {
      _cancelToken.cancel();
    }
    return task;
  }
}
