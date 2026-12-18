import 'package:ex_piliplus/utils/storage.dart';

class DesktopDynamicsAnchor {
  const DesktopDynamicsAnchor(this.id, this.offsetInCard, this.scrollOffset);

  final String id;
  final double offsetInCard;
  final double scrollOffset;

  static DesktopDynamicsAnchor? fromMap(Object? data) {
    if (data
        case {
          'id': final String id,
          'offsetInCard': final num offsetInCard,
          'scrollOffset': final num scrollOffset,
        }
        when id.isNotEmpty &&
            offsetInCard.isFinite &&
            scrollOffset.isFinite &&
            scrollOffset >= 0) {
      return DesktopDynamicsAnchor(
        id,
        offsetInCard.toDouble(),
        scrollOffset.toDouble(),
      );
    }
    return null;
  }

  Map<String, Object> toMap() => {
    'id': id,
    'offsetInCard': offsetInCard,
    'scrollOffset': scrollOffset,
  };
}

class DesktopDynamicsReading {
  const DesktopDynamicsReading({required this.headId, this.anchor});

  final String headId;
  final DesktopDynamicsAnchor? anchor;

  static DesktopDynamicsReading? fromMap(Object? data) {
    if (data case {'headId': final String headId} when headId.isNotEmpty) {
      return DesktopDynamicsReading(
        headId: headId,
        anchor: DesktopDynamicsAnchor.fromMap((data as Map)['anchor']),
      );
    }
    return null;
  }

  Map<String, Object> toMap() => {
    'headId': headId,
    if (anchor != null) 'anchor': anchor!.toMap(),
  };
}

class DesktopDynamicsReadingStore {
  const DesktopDynamicsReadingStore();

  String _key(int account, int author) =>
      'desktopDynamicsReading:$account:$author';

  DesktopDynamicsReading? read(int account, int author) =>
      DesktopDynamicsReading.fromMap(
        GStorage.localCache.get(_key(account, author)),
      );

  Future<void> write(int account, int author, DesktopDynamicsReading reading) =>
      GStorage.localCache.put(_key(account, author), reading.toMap());
}

class DesktopDynamicsUpdate {
  const DesktopDynamicsUpdate(this.headId, {this.count});

  final String headId;

  /// Null means the old head fell outside the checked page.
  final int? count;
}
