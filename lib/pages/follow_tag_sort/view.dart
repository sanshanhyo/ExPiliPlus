import 'package:ex_piliplus/common/widgets/desktop_side_panel.dart';
import 'package:ex_piliplus/common/widgets/reorder_mixin.dart';
import 'package:ex_piliplus/http/follow.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models/member/tags.dart';
import 'package:ex_piliplus/pages/follow/controller.dart';
import 'package:ex_piliplus/utils/bili_utils.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

class FollowTagSortPage extends StatefulWidget {
  const FollowTagSortPage({super.key, required this.controller});

  final FollowController controller;

  @override
  State<FollowTagSortPage> createState() => _FollowTagSortPageState();
}

class _FollowTagSortPageState extends State<FollowTagSortPage>
    with ReorderMixin {
  final List<MemberTagItemModel> _defTags = <MemberTagItemModel>[];
  final List<MemberTagItemModel> _customTags = <MemberTagItemModel>[];

  @override
  void initState() {
    super.initState();
    for (final e in widget.controller.tabs) {
      if (BiliUtils.isCustomFollowTag(e.tagid)) {
        _customTags.add(e);
      } else {
        _defTags.add(e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final panel = DesktopSidePanelScope.maybeOf(context);
    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        leading: panel?.leading(context),
        title: Text(context.l10n.followGroupSortTitle),
        actions: _customTags.isNotEmpty
            ? [
                TextButton(
                  onPressed: () async {
                    final completedMessage = context.l10n.followSortCompleted;
                    final res = await FollowHttp.sortFollowTag(
                      tagids: _customTags.map((e) => e.tagid).join(','),
                    );
                    if (widget.controller.isClosed) return;
                    if (res.isSuccess) {
                      SmartDialog.showToast(completedMessage);
                      final tabs = _defTags + _customTags;
                      widget.controller
                        ..tabs.value = tabs
                        ..onInitTab()
                        ..followState.value = Success(tabs.hashCode);
                      if (mounted) {
                        if (panel == null) {
                          Get.back();
                        } else {
                          panel.back();
                        }
                      }
                    } else {
                      res.toast();
                    }
                  },
                  child: Text(context.l10n.commonConfirm),
                ),
                const SizedBox(width: 16),
              ]
            : null,
      ),
      body: _buildBody,
    );
  }

  void onReorderItem(int oldIndex, int newIndex) {
    _customTags.insert(newIndex, _customTags.removeAt(oldIndex));
    setState(() {});
  }

  Widget get _buildBody {
    final inPanel = DesktopSidePanelScope.maybeOf(context) != null;
    return ReorderableListView.builder(
      onReorderItem: onReorderItem,
      proxyDecorator: proxyDecorator,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewPaddingOf(context).bottom + (inPanel ? 12 : 100),
      ),
      header: Column(
        children: _defTags.map((e) => _buildItem(e, enabled: false)).toList(),
      ),
      itemCount: _customTags.length,
      itemBuilder: (context, index) {
        return _buildItem(_customTags[index]);
      },
    );
  }

  Widget _buildItem(
    MemberTagItemModel item, {
    bool enabled = true,
  }) {
    return ListTile(
      textColor: enabled ? null : scheme.outline,
      key: ValueKey(item.tagid),
      leading: enabled
          ? const Icon(Icons.group_outlined)
          : Icon(
              size: 23,
              Icons.lock_outline,
              color: scheme.outline,
            ),
      minLeadingWidth: 0,
      title: Text('${item.name} (${item.count})'),
      subtitle: item.tip?.isNotEmpty == true ? Text(item.tip!) : null,
    );
  }
}
