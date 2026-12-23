import 'package:ex_piliplus/models/common/video/source_type.dart';
import 'package:ex_piliplus/models_new/later/data.dart';
import 'package:ex_piliplus/models_new/later/list.dart';
import 'package:ex_piliplus/pages/common/search/common_search_page.dart';
import 'package:ex_piliplus/pages/later/widgets/video_card_h_later.dart';
import 'package:ex_piliplus/pages/later_search/controller.dart';
import 'package:ex_piliplus/utils/grid.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/page_utils.dart';
import 'package:ex_piliplus/utils/request_utils.dart';
import 'package:ex_piliplus/utils/utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';

class LaterSearchPage extends StatefulWidget {
  const LaterSearchPage({super.key, this.query});
  final ({int mid, int count})? query;

  @override
  State<LaterSearchPage> createState() => _LaterSearchPageState();
}

class _LaterSearchPageState
    extends CommonSearchPageState<LaterSearchPage, LaterData, LaterItemModel>
    with GridMixin {
  late final enablePlayAll = Pref.enablePlayAll;

  @override
  late final LaterSearchController controller = ownSearch(
    LaterSearchController(query: widget.query),
    tag: Utils.generateRandomString(8),
  );

  @override
  List<Widget>? get multiSelectActions {
    final btnStyle = TextButton.styleFrom(visualDensity: .compact);
    final textStyle = TextStyle(
      color: ColorScheme.of(context).onSurfaceVariant,
    );
    return [
      TextButton(
        style: btnStyle,
        onPressed: () => RequestUtils.onCopyOrMove<LaterItemModel>(
          context: context,
          isCopy: true,
          ctr: controller,
          mediaId: null,
          mid: controller.mid,
        ),
        child: Text(context.l10n.commonCopy, style: textStyle),
      ),
      TextButton(
        style: btnStyle,
        onPressed: () => RequestUtils.onCopyOrMove<LaterItemModel>(
          context: context,
          isCopy: false,
          ctr: controller,
          mediaId: null,
          mid: controller.mid,
        ),
        child: Text(context.l10n.commonMove, style: textStyle),
      ),
    ];
  }

  @override
  Widget buildList(List<LaterItemModel> list) {
    return SliverGrid.builder(
      gridDelegate: gridDelegate,
      itemBuilder: (context, index) {
        if (index == list.length - 1) {
          controller.onLoadMore();
        }
        final item = list[index];
        return VideoCardHLater(
          index: index,
          videoItem: item,
          ctr: controller,
          onViewLater: (cid) {
            PageUtils.toVideoPage(
              bvid: item.bvid,
              cid: cid,
              cover: item.pic,
              title: item.title,
              dimension: item.dimension,
              extraArguments: enablePlayAll
                  ? {
                      'oid': item.aid,
                      'sourceType': SourceType.watchLater,
                      'count': controller.count,
                      'favTitle': context.l10n.mineWatchLater,
                      'mediaId': controller.mid,
                      'desc': false,
                      'isContinuePlaying': index != 0,
                    }
                  : const {'viewLater': true},
            );
          },
        );
      },
      itemCount: list.length,
    );
  }
}
