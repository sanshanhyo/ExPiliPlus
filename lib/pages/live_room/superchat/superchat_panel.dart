import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/glass_state.dart';
import 'package:ex_piliplus/common/widgets/scroll_physics.dart'
    show platformClampingPhysics;
import 'package:ex_piliplus/models/common/super_chat_type.dart';
import 'package:ex_piliplus/pages/live_room/controller.dart';
import 'package:ex_piliplus/pages/live_room/superchat/superchat_card.dart';
import 'package:ex_piliplus/pages/search/controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get_state_manager/src/rx_flutter/rx_obx_widget.dart';

class SuperChatPanel extends StatefulWidget {
  const SuperChatPanel({
    super.key,
    required this.controller,
  });

  final LiveRoomController controller;

  @override
  State<SuperChatPanel> createState() => _SuperChatPanelState();
}

class _SuperChatPanelState extends DebounceStreamState<SuperChatPanel, bool>
    with AutomaticKeepAliveClientMixin {
  @override
  Duration get duration => const Duration(milliseconds: 300);

  late final persistentSC =
      widget.controller.superChatType == SuperChatType.persist;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Obx(
      () => PlatformUtils.isMobile && widget.controller.superChatMsg.isEmpty
          ? Center(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 8,
                  children: [
                    const GlassStateArt(GlassScene.comment, size: 64),
                    Text(
                      context.l10n.liveNoSuperChat,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ],
                ),
              ),
            )
          : ListView.separated(
              key: const PageStorageKey(_SuperChatPanelState),
              padding: PlatformUtils.isMobile
                  ? const EdgeInsets.symmetric(horizontal: 16, vertical: 8)
                  : const EdgeInsets.symmetric(horizontal: 12),
              physics: platformClampingPhysics,
              itemCount: widget.controller.superChatMsg.length,
              findItemIndexCallback: (key) {
                final index = widget.controller.superChatMsg.indexWhere(
                  (i) => i.id == (key as ValueKey<int>).value,
                );
                // Return item index directly - no need to multiply by 2.
                return index == -1 ? null : index;
              },
              itemBuilder: (context, index) {
                final item = widget.controller.superChatMsg[index];
                return SuperChatCard(
                  key: ValueKey(item.id),
                  item: item,
                  onRemove: () => ctr?.add(true),
                  persistentSC: persistentSC,
                  onReport: () => widget.controller.reportSC(item),
                );
              },
              separatorBuilder: (_, _) => const SizedBox(height: 8),
            ),
    );
  }

  @override
  void onValueChanged(value) => widget.controller.clearSC();

  @override
  bool get wantKeepAlive => true;
}
