import 'package:yuri/common/widgets/button/desktop_back_button.dart';
import 'package:yuri/common/widgets/glass_routes.dart';
import 'package:yuri/common/widgets/dialog/dialog.dart';
import 'package:yuri/common/widgets/image/network_img_layer.dart';
import 'package:yuri/models/common/dynamic/dynamic_banned_up.dart';
import 'package:yuri/models/common/image_type.dart';
import 'package:yuri/pages/dynamics/controller.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/storage_pref.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class DynamicBannedUpListPage extends StatefulWidget {
  const DynamicBannedUpListPage({super.key});

  @override
  State<DynamicBannedUpListPage> createState() =>
      _DynamicBannedUpListPageState();
}

class _DynamicBannedUpListPageState extends State<DynamicBannedUpListPage> {
  late List<DynamicBannedUp> _items;

  @override
  void initState() {
    super.initState();
    _loadItems();
  }

  void _loadItems() {
    _items = Pref.dynamicBannedUps.toList()
      ..sort((a, b) {
        final aName = a.name.isEmpty ? a.mid.toString() : a.name;
        final bName = b.name.isEmpty ? b.mid.toString() : b.name;
        return aName.compareTo(bName);
      });
  }

  Future<void> _add() async {
    final mid = await showGlassDialog<int>(
      context: context,
      builder: (_) => const _AddDynamicBannedUpDialog(),
    );
    if (mid == null || !mounted) return;
    if (Pref.dynamicBannedUps.any((item) => item.mid == mid)) {
      SmartDialog.showToast(context.l10n.dynamicBlockedUpAlreadyAdded);
      return;
    }

    await Pref.setDynamicAuthorPermanentlyBlocked(mid, true);
    if (Get.isRegistered<DynamicsController>()) {
      Get.find<DynamicsController>().reloadDynamicTabs();
    }
    if (mounted) {
      setState(_loadItems);
    }
  }

  Future<void> _remove(DynamicBannedUp item) async {
    final l10n = context.l10n;
    final name = item.name.isEmpty
        ? l10n.dynamicBlockedUpUnknownName(item.mid.toString())
        : item.name;
    final confirmed = await showConfirmDialog(
      context: context,
      title: Text(l10n.dynamicBlockedUpRemoveConfirm(name)),
    );
    if (!confirmed) return;

    await Pref.setDynamicAuthorPermanentlyBlocked(item.mid, false);
    if (Get.isRegistered<DynamicsController>()) {
      Get.find<DynamicsController>().reloadDynamicTabs();
    }
    if (mounted) {
      setState(_loadItems);
    }
    SmartDialog.showToast(l10n.dynamicBlockedUpRemoved);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        leading: DesktopBackButton.leading(context),
        title: Text(
          l10n.dynamicBlockedUpListTitle(_items.length),
        ),
        actions: [
          IconButton(
            onPressed: _add,
            tooltip: l10n.dynamicBlockedUpAdd,
            icon: const Icon(Icons.person_add_alt_1),
          ),
        ],
      ),
      body: _items.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.visibility_off_outlined,
                      size: 48,
                      color: theme.colorScheme.outline,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      l10n.dynamicBlockedUpListEmpty,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: theme.colorScheme.outline),
                    ),
                  ],
                ),
              ),
            )
          : ListView.separated(
              padding: EdgeInsets.only(
                bottom: MediaQuery.viewPaddingOf(context).bottom + 32,
              ),
              itemCount: _items.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final item = _items[index];
                return ListTile(
                  onTap: () => Get.toNamed('/member?mid=${item.mid}'),
                  leading: NetworkImgLayer(
                    src: item.face,
                    width: 44,
                    height: 44,
                    type: ImageType.avatar,
                  ),
                  title: Text(
                    item.name.isEmpty
                        ? l10n.dynamicBlockedUpUnknownName(item.mid.toString())
                        : item.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    l10n.dynamicBlockedUpUid(item.mid.toString()),
                  ),
                  trailing: TextButton(
                    onPressed: () => _remove(item),
                    child: Text(l10n.commonRemove),
                  ),
                );
              },
            ),
    );
  }
}

class _AddDynamicBannedUpDialog extends StatefulWidget {
  const _AddDynamicBannedUpDialog();

  @override
  State<_AddDynamicBannedUpDialog> createState() =>
      _AddDynamicBannedUpDialogState();
}

class _AddDynamicBannedUpDialogState extends State<_AddDynamicBannedUpDialog> {
  final _controller = TextEditingController();
  bool _invalid = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _confirm() {
    final mid = int.tryParse(_controller.text);
    if (mid == null || mid <= 0) {
      setState(() => _invalid = true);
      return;
    }
    Navigator.of(context).pop(mid);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(l10n.dynamicBlockedUpAdd),
      content: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: InputDecoration(
          labelText: l10n.commentPlusOneUploaderUid,
          hintText: l10n.dynamicBlockedUpEnterUid,
          errorText: _invalid ? l10n.commentPlusOneInvalidUid : null,
        ),
        onChanged: (_) {
          if (_invalid) setState(() => _invalid = false);
        },
        onSubmitted: (_) => _confirm(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          onPressed: _confirm,
          child: Text(l10n.commonConfirm),
        ),
      ],
    );
  }
}
