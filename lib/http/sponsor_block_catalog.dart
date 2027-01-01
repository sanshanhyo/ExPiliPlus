import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Shared by the scheduled job and the app. An upstream catalog change alone
/// cannot make clients send video IDs to a newly supplied arbitrary address.
abstract final class SponsorBlockCatalog {
  static const upstream =
      'https://raw.githubusercontent.com/BilibiliSponsorBlock/server_list/main/data/servers.json';
  // The numeric GitHub repository ID survives ExPiliPlus → Yuri.
  static const published =
      'https://api.github.com/repositories/1296049321/contents/mirrors.json?ref=sponsorblock-mirrors';
  static const primaries = {
    'https://bsb.prts.cc',
    'https://bsb.mugendaimewtype.com',
  };

  // Reviewed HTTPS origins from BilibiliSponsorBlock/server_list (schema v4).
  // No dynamic/IP aliases. Both the upstream role and parent must still match.
  static const approved = {
    ...primaries,
    'https://bsb.958008.xyz',
    'https://bsb.nekoha149.dpdns.org',
    'https://bsb.9612306.xyz',
    'https://eo.bsb.9612306.xyz',
    'https://bili.vps-hz2-ali.wzjer.com',
    'https://bsb.0doo.dev',
    'https://bsbvc.nekoha149.dpdns.org',
    'https://bsb.konfan.cn',
    'https://bsb.zengjt.com',
    'https://bsb.wufeng.site',
    'https://bsb.cerha.cc.cd',
    'https://mirror.yqu.moe',
  };

  static List<String> select(Object? input) {
    if (input case {'schemaVersion': 4, 'servers': final List rows}
        when rows.length <= 256) {
      final roots = <String>{
        for (final row in rows)
          if (row
              case {
                'role': 'primary',
                'owner': 'BilibiliSponsorBlock',
                'upstreamUrl': '',
                'url': final String url,
              }
              when primaries.contains(url))
            url,
      };
      if (roots.isNotEmpty) {
        return {
          ...roots,
          for (final row in rows)
            if (row
                case {
                  'role': 'mirror',
                  'upstreamUrl': final String parent,
                  'url': final String url,
                  'mode': 'read-write' || 'upstream-first' || 'read-only',
                }
                when roots.contains(parent) &&
                    !primaries.contains(url) &&
                    approved.contains(url))
              url,
        }.toList();
      }
    }
    throw const FormatException('Invalid upstream SponsorBlock directory');
  }

  static List<String> parse(Object? input, DateTime now) {
    if (input
        case {
          'schemaVersion': 1,
          'checkedAt': final int seconds,
          'servers': final List rows,
        }
        when rows.isNotEmpty &&
            rows.length <= 64 &&
            seconds >=
                now.subtract(const Duration(days: 7)).millisecondsSinceEpoch ~/
                    1000 &&
            seconds <=
                now.add(const Duration(minutes: 10)).millisecondsSinceEpoch ~/
                    1000) {
      final valid = rows.whereType<String>().where(approved.contains).toSet();
      if (valid.isNotEmpty && valid.length == rows.toSet().length) {
        return valid.toList();
      }
    }
    throw const FormatException('Invalid or stale SponsorBlock directory');
  }

  /// Explicitly separate from the app's cookies, account and proxy interceptors.
  static Future<String> read(String address, int limit) async {
    const timeout = Duration(seconds: 4);
    final client = HttpClient()
      ..userAgent = 'Yuri-SponsorBlock'
      ..connectionTimeout = timeout;
    Future<String> fetch() async {
      final request = await client.getUrl(Uri.parse(address));
      request.followRedirects = false;
      if (address == published) {
        request.headers.set('Accept', 'application/vnd.github.raw+json');
      }
      final response = await request.close();
      if (response.statusCode != 200 || response.contentLength > limit) {
        throw const HttpException('Unexpected directory response');
      }
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response) {
        if (bytes.length + chunk.length > limit) {
          throw const FormatException('Oversize response');
        }
        bytes.add(chunk);
      }
      return utf8.decode(bytes.takeBytes());
    }

    try {
      return await fetch().timeout(timeout);
    } finally {
      client.close(force: true);
    }
  }
}
