import 'package:ex_piliplus/models/dynamics/result.dart';
import 'package:ex_piliplus/pages/dynamics/widgets/additional_panel.dart';
import 'package:ex_piliplus/pages/dynamics/widgets/blocked_item.dart';
import 'package:ex_piliplus/pages/dynamics/widgets/content_panel.dart';
import 'package:ex_piliplus/pages/dynamics/widgets/module_panel.dart';
import 'package:material_ui/material_ui.dart';

List<Widget> dynContent(
  BuildContext context, {
  required int floor,
  required ThemeData theme,
  required DynamicItemModel item,
  required bool isSave,
  required bool isDetail,
  bool desktopFeed = false,
  bool timeline = false,
}) {
  final moduleDynamic = item.modules.moduleDynamic;
  return [
    if (item.type != 'DYNAMIC_TYPE_NONE')
      content(
        context,
        theme: theme,
        timeline: timeline,
        isSave: isSave,
        isDetail: isDetail,
        item: item,
        floor: floor,
      ),
    module(
      context,
      theme: theme,
      isSave: isSave,
      isDetail: isDetail,
      item: item,
      floor: floor,
      desktopFeed: desktopFeed,
    ),
    if (moduleDynamic?.additional case final additional?)
      ?addWidget(
        theme: theme,
        context,
        idStr: item.idStr,
        additional: additional,
        timeline: timeline,
        floor: floor,
      ),
    if (moduleDynamic?.major?.blocked case final blocked?)
      blockedItem(context, theme: theme, blocked: blocked),
  ];
}
