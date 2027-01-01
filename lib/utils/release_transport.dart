import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:yuri/http/api.dart';
import 'package:yuri/utils/release_catalog.dart';

/// No Bilibili headers, cookies or application interceptors.
abstract final class ReleaseTransport {
  static const _timeout = Duration(seconds: 15);
  static const _downloadHosts = {
    'github.com',
    'release-assets.githubusercontent.com',
    'objects.githubusercontent.com',
    'github-releases.githubusercontent.com',
  };

  static Future<void> _read(
    String url,
    int maxBytes,
    Future<void> Function(Stream<List<int>>) consume,
  ) async {
    final client = HttpClient()
      ..connectionTimeout = _timeout
      ..userAgent = 'Yuri-Update';
    try {
      var uri = Uri.parse(url);
      for (var hop = 0; hop <= 4; hop++) {
        final request = await client.getUrl(uri).timeout(_timeout);
        request.followRedirects = false;
        final response = await request.close().timeout(_timeout);
        if (response.isRedirect) {
          final next = response.headers.value(HttpHeaders.locationHeader);
          if (next == null) throw const FormatException('Missing redirect');
          uri = uri.resolve(next);
          if (uri.scheme != 'https' ||
              uri.userInfo.isNotEmpty ||
              uri.port != 443 ||
              !_downloadHosts.contains(uri.host)) {
            throw const FormatException('Unexpected GitHub redirect');
          }
          continue;
        }
        if (response.statusCode != 200 || response.contentLength > maxBytes) {
          throw HttpException(
            'Invalid update response: ${response.statusCode}',
          );
        }
        var count = 0;
        await consume(
          response.timeout(_timeout).map((chunk) {
            count += chunk.length;
            if (count > maxBytes) throw const FormatException('Oversize asset');
            return chunk;
          }),
        );
        return;
      }
      throw const HttpException('Too many update redirects');
    } finally {
      client.close(force: true);
    }
  }

  static Future<Uint8List> _bytes(String url, int limit) async {
    final result = BytesBuilder(copy: false);
    await _read(url, limit, (stream) => stream.forEach(result.add));
    return result.takeBytes();
  }

  static Future<Uint8List> bytes(ReleaseAsset asset, int limit) async {
    if (asset.size > limit) throw const FormatException('Oversize metadata');
    final bytes = await _bytes(asset.url, asset.size);
    if (bytes.length != asset.size ||
        (asset.sha256 != null &&
            sha256.convert(bytes).toString() != asset.sha256)) {
      throw const FormatException('Invalid release digest');
    }
    return bytes;
  }

  static Future<List<JsonRelease>> fetch() async {
    final data = await _bytes('${Api.latestApp}?per_page=100', 8 << 20);
    final parsed = ReleaseCatalog.stable(jsonDecode(utf8.decode(data)));
    if (parsed.isEmpty) throw const FormatException('No stable releases');
    return parsed;
  }

  static Future<void> save(ReleaseAsset asset, File temp) async {
    final sink = temp.openWrite();
    try {
      await _read(asset.url, asset.size, sink.addStream);
    } finally {
      await sink.close();
    }
    if (await temp.length() != asset.size ||
        (await sha256.bind(temp.openRead()).single).toString() !=
            asset.sha256) {
      throw const FormatException('Invalid installer digest');
    }
  }
}
