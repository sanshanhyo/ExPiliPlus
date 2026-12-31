import 'package:yuri/models_new/space/space_archive/episodic_button.dart';
import 'package:yuri/models_new/space/space_archive/item.dart';

class SpaceArchiveData {
  EpisodicButton? episodicButton;
  int? count;
  List<SpaceArchiveItem>? item;
  // Local ranking and masking must never become the server's pagination cursor.
  bool get filteredEmpty => item?.isEmpty == true && _rawLast != null;
  String? _rawFirst;
  String? _rawLast;
  String? get firstCursor => _rawFirst ?? item?.firstOrNull?.param;
  String? get lastCursor => _rawLast ?? item?.lastOrNull?.param;

  void replaceVisible(List<SpaceArchiveItem> visible) {
    _rawFirst ??= item?.firstOrNull?.param;
    _rawLast ??= item?.lastOrNull?.param;
    item = visible;
  }

  bool? hasNext;
  bool? hasPrev;
  int? next;

  SpaceArchiveData({
    this.episodicButton,
    this.count,
    this.item,
    this.hasNext,
    this.hasPrev,
    this.next,
  });

  factory SpaceArchiveData.fromJson(Map<String, dynamic> json) =>
      SpaceArchiveData(
        episodicButton: json['episodic_button'] == null
            ? null
            : EpisodicButton.fromJson(
                json['episodic_button'] as Map<String, dynamic>,
              ),
        count: json['count'] as int?,
        item: (json['item'] as List<dynamic>?)
            ?.map((e) => SpaceArchiveItem.fromJson(e as Map<String, dynamic>))
            .toList(),
        hasNext: json['has_next'] as bool?,
        hasPrev: json['has_prev'] as bool?,
        next: json['next'],
      );
}
