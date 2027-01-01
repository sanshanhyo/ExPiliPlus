import 'package:yuri/http/constants.dart';
import 'package:yuri/http/sponsor_block_catalog.dart';

/// Built-in fallback based on the 2026-12-27 official directory snapshot.
/// https://github.com/BilibiliSponsorBlock/server_list/blob/main/data/servers.json
abstract final class SponsorBlockServers {
  static const primary = 'https://bsb.prts.cc';
  static const builtIn = [
    HttpString.sponsorBlockBaseUrl,
    primary,
    'https://mirror.yqu.moe',
    'https://bsb.958008.xyz',
  ];

  // These mirrors forward mutations to the same primary. Sending a submission
  // once per hostname would create separate transactions at that primary.
  // https://github.com/BilibiliSponsorBlock/server/blob/master/doc/Mirror.md
  static const _officialHosts = {
    'bsb.prts.cc',
    'bsb.mugendaimewtype.com',
    'bsb.958008.xyz',
    'bsb.nekoha149.dpdns.org',
    'bsbvc.nekoha149.dpdns.org',
    'bsb.yqu.moe',
    'bsb.moemc.eu.org',
    '120-25-171-215.sslip.io',
    'bsb.nkbe.top',
    'bsb.9612306.xyz',
    'eo.bsb.9612306.xyz',
    'bili.vps-hz2-ali.wzjer.com',
    'bsb.0doo.dev',
    'bsb.konfan.cn',
  };

  static String? normalize(String value) {
    final trimmed = value.trim();
    final uri = Uri.tryParse(trimmed);
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        trimmed.contains(RegExp(r'\s'))) {
      return null;
    }
    return uri.toString().replaceFirst(RegExp(r'/+$'), '');
  }

  static List<String> normalizeList(Iterable<Object?> values) => {
    for (final value in values)
      if (value is String)
        if (normalize(value) case final String server) server,
  }.toList();

  /// The explicit list is authoritative, including an intentionally empty list.
  /// Until saved, retain the exact source selection made by older versions.
  static List<String> resolveConfigured(
    Object? stored, {
    String? legacyServer,
    Iterable<String> legacyAdditional = const [],
  }) => stored is List
      ? normalizeList(stored)
      : queryServers(resolveLegacyServer(legacyServer), legacyAdditional);

  static String resolveLegacyServer(String? value) {
    final server = value?.trim() ?? '';
    if (server.isEmpty) return HttpString.sponsorBlockBaseUrl;
    final uri = Uri.tryParse(server);
    if (uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        (uri.host == 'www.bsbsb.top' || uri.host == 'bsbsb.top') &&
        !uri.hasPort &&
        uri.userInfo.isEmpty &&
        (uri.path.isEmpty || uri.path == '/') &&
        !uri.hasQuery &&
        !uri.hasFragment) {
      return HttpString.sponsorBlockBaseUrl;
    }
    return server;
  }

  static bool isOfficial(String server) {
    final uri = Uri.tryParse(server);
    return uri != null &&
        uri.scheme == 'https' &&
        !uri.hasPort &&
        uri.userInfo.isEmpty &&
        !uri.hasQuery &&
        !uri.hasFragment &&
        (uri.path.isEmpty || uri.path == '/') &&
        (_officialHosts.contains(uri.host) ||
            SponsorBlockCatalog.approved.contains(uri.origin));
  }

  static List<String> queryServers(
    String selected,
    Iterable<String> additional,
  ) {
    final primaryServer = normalize(selected);
    return {
      ?primaryServer,
      if (primaryServer != null && isOfficial(primaryServer)) ...builtIn,
      for (final value in additional)
        if (normalize(value) case final String server) server,
    }.toList();
  }

  static List<String> submissionServers(Iterable<String> servers) {
    final groups = <String>{};
    return [
      for (final value in servers)
        if (normalize(value) case final String server)
          if (groups.add(_submissionGroup(server))) server,
    ];
  }

  static String _submissionGroup(String server) {
    final secure = server.startsWith('http://')
        ? server.replaceFirst('http://', 'https://')
        : server;
    return isOfficial(secure) ? primary : server;
  }
}
