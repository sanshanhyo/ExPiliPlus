import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoDatePicker;
import 'package:ex_piliplus/common/widgets/glass_motion.dart';
import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/common/widgets/glass_surface.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/common/widgets/visual_effects.dart';
import 'package:ex_piliplus/models/dynamics/vote_model.dart';
import 'package:ex_piliplus/pages/dynamics_create_vote/controller.dart';
import 'package:ex_piliplus/pages/follow/mobile_relations.dart';
import 'package:ex_piliplus/utils/date_utils.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class MobileVoteEditor extends StatefulWidget {
  const MobileVoteEditor({
    super.key,
    required this.controller,
    required this.pickImage,
  });

  final CreateVoteController controller;
  final ValueChanged<Option> pickImage;

  @override
  State<MobileVoteEditor> createState() => _MobileVoteEditorState();
}

class _MobileVoteEditorState extends State<MobileVoteEditor>
    with SingleTickerProviderStateMixin {
  CreateVoteController get c => widget.controller;
  late final _tabs = TabController(
    length: 2,
    initialIndex: c.type.value,
    vsync: this,
  )..addListener(_switchType);
  late final Worker _typeChanges;
  final _nodes = <Option, FocusNode>{};

  @override
  void initState() {
    super.initState();
    _typeChanges = ever<int>(c.type, (value) {
      if (_tabs.index != value) _tabs.index = value;
    });
  }

  void _switchType() {
    if (_tabs.index == c.type.value) return;
    c.type.value = _tabs.index;
    c.updateCanCreate();
  }

  @override
  void dispose() {
    _typeChanges.dispose();
    _tabs.dispose();
    for (final node in _nodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  void _add() {
    if (c.options.length >= 20) return;
    final option = Option(optDesc: '', imgUrl: '');
    c.options.add(option);
    c.updateCanCreate();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _nodes[option]?.requestFocus();
    });
  }

  Future<void> _time() async {
    FocusScope.of(context).unfocus();
    final earliest = DateTime.now().add(const Duration(minutes: 6));
    if (!earliest.isBefore(c.end)) return;
    var next = c.endtime.value;
    if (next.isBefore(earliest)) next = earliest;
    if (next.isAfter(c.end)) next = c.end;
    final picked = await showGlassSheet<DateTime>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(ctx.l10n.commonCancel),
                ),
                Expanded(
                  child: Text(
                    ctx.l10n.voteEndTime,
                    textAlign: TextAlign.center,
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(ctx, next),
                  child: Text(ctx.l10n.commonDone),
                ),
              ],
            ),
            SizedBox(
              height: (MediaQuery.sizeOf(ctx).height * .36).clamp(120.0, 230.0),
              child: CupertinoDatePicker(
                initialDateTime: next,
                minimumDate: earliest.subtract(const Duration(minutes: 1)),
                maximumDate: c.end,
                use24hFormat: MediaQuery.alwaysUse24HourFormatOf(ctx),
                onDateTimeChanged: (date) => next = date,
              ),
            ),
          ],
        ),
      ),
    );
    if (mounted && picked != null) c.endtime.value = picked;
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final colors = ColorScheme.of(context);
    final theme = Theme.of(context).textTheme;
    final duration = VisualEffects.of(context).duration(180);
    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        backgroundColor: colors.surface,
        centerTitle: true,
        leading: Center(
          child: GlassSurface(
            radius: 24,
            child: IconButton(
              onPressed: () => Navigator.maybePop(context),
              icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 19),
              tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            ),
          ),
        ),
        title: Text(
          c.voteId == null ? l.voteCreateTitle : l.voteEditTitle,
          style: theme.titleMedium,
        ),
        actions: [
          Obx(
            () => FilledButton.tonal(
              onPressed: c.canCreate.value && !c.submitting.value
                  ? () {
                      FocusScope.of(context).unfocus();
                      c.onCreate(
                        onSaved: (vote) {
                          if (mounted &&
                              ModalRoute.of(context)?.isCurrent == true) {
                            Navigator.of(context).pop(vote);
                          }
                        },
                      );
                    }
                  : null,
              child: c.submitting.value
                  ? const GlassMotion.ring()
                  : Text(l.commonDone),
            ),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Obx(() {
          if (c.loading.value) return const Center(child: GlassMotion.dots());
          if (c.loadFailed.value) {
            return Center(
              child: TextButton(
                onPressed: c.queryData,
                child: Text(l.commonTapToRetry),
              ),
            );
          }
          final count = c.options.length;
          final picture = c.type.value == 1;
          final multiple = c.choiceCnt.value > 1;
          return AbsorbPointer(
            absorbing: c.submitting.value,
            child: Center(
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
                child: ListView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                  children: [
                    GlassSurface(
                      radius: 28,
                      level: GlassLevel.light,
                      child: MobileRelationTabs(
                        controller: _tabs,
                        firstLabel: l.voteTextType,
                        secondLabel: l.voteImageType,
                      ),
                    ),
                    const SizedBox(height: 22),
                    Text(l.voteTitle, style: theme.titleSmall),
                    const SizedBox(height: 8),
                    GlassSurface(
                      level: GlassLevel.heavy,
                      child: Column(
                        children: [
                          _field(
                            key: ValueKey('${c.key}-title'),
                            value: c.title.value,
                            label: l.voteTitleHint,
                            max: 32,
                            onChanged: (value) {
                              c.title.value = value;
                              c.updateCanCreate();
                            },
                          ),
                          const Divider(height: 1, indent: 14),
                          _field(
                            key: ValueKey('${c.key}-description'),
                            value: c.desc.value,
                            label: l.voteDescription,
                            max: 100,
                            onChanged: c.desc.call,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            l.feedPollOptions,
                            style: theme.titleSmall,
                          ),
                        ),
                        Text('$count/20', style: theme.labelMedium),
                      ],
                    ),
                    const SizedBox(height: 8),
                    GlassSurface(
                      level: GlassLevel.heavy,
                      child: Material(
                        type: MaterialType.transparency,
                        child: Column(
                          children: [
                            ReorderableListView.builder(
                              padding: EdgeInsets.zero,
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              buildDefaultDragHandles: false,
                              onReorderItem: c.reorder,
                              itemCount: count,
                              itemBuilder: (ctx, index) {
                                final item = c.options[index];
                                return _option(item, index, picture, count > 2);
                              },
                            ),
                            if (count < 20)
                              TextButton.icon(
                                onPressed: _add,
                                icon: const Icon(Icons.add_rounded),
                                label: Text(l.voteAddOption),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    GlassSurface(
                      level: GlassLevel.heavy,
                      child: Material(
                        type: MaterialType.transparency,
                        child: Column(
                          children: [
                            SwitchListTile.adaptive(
                              title: Text(l.voteAllowMultiple),
                              value: multiple,
                              onChanged: (v) => c.choiceCnt.value = v ? 2 : 1,
                            ),
                            AnimatedSize(
                              duration: duration,
                              alignment: Alignment.topCenter,
                              child: multiple
                                  ? Row(
                                      children: [
                                        const SizedBox(width: 16),
                                        Expanded(
                                          child: Text(
                                            l.voteMaxChoices(c.choiceCnt.value),
                                          ),
                                        ),
                                        IconButton(
                                          onPressed: c.choiceCnt.value > 2
                                              ? () => c.choiceCnt.value--
                                              : null,
                                          icon: const Icon(
                                            Icons.remove_circle_outline_rounded,
                                          ),
                                        ),
                                        IconButton(
                                          onPressed: c.choiceCnt.value < count
                                              ? () => c.choiceCnt.value++
                                              : null,
                                          icon: const Icon(
                                            Icons.add_circle_outline_rounded,
                                          ),
                                        ),
                                      ],
                                    )
                                  : const SizedBox(width: double.infinity),
                            ),
                            const Divider(height: 1, indent: 16),
                            ListTile(
                              onTap: _time,
                              title: Text(l.voteEndTime),
                              subtitle: Text(
                                DateFormatUtils.longFormatD.format(
                                  c.endtime.value,
                                ),
                              ),
                              trailing: const Icon(Icons.schedule_rounded),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _field({
    required Key key,
    required String? value,
    required String label,
    required int max,
    required ValueChanged<String> onChanged,
    FocusNode? node,
  }) => TextFormField(
    key: key,
    focusNode: node,
    initialValue: value,
    onChanged: onChanged,
    minLines: 1,
    maxLines: max == 100 ? 4 : 2,
    inputFormatters: [LengthLimitingTextInputFormatter(max)],
    decoration: InputDecoration(
      border: InputBorder.none,
      enabledBorder: InputBorder.none,
      focusedBorder: InputBorder.none,
      filled: false,
      hintText: label,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 15),
    ),
  );

  Widget _option(Option item, int index, bool picture, bool deletable) {
    final l = context.l10n;
    return Column(
      key: ObjectKey(item),
      children: [
        Row(
          children: [
            ReorderableDragStartListener(
              index: index,
              child: const SizedBox(
                width: 38,
                height: 48,
                child: Icon(Icons.drag_indicator_rounded, size: 20),
              ),
            ),
            if (picture)
              Obx(
                () => IconButton(
                  onPressed: c.uploading.containsKey(item)
                      ? null
                      : () => widget.pickImage(item),
                  tooltip: l.voteImageType,
                  icon: c.uploading.containsKey(item)
                      ? const GlassMotion.ring()
                      : item.imgUrl?.isNotEmpty == true
                      ? NetworkImgLayer(
                          src: item.imgUrl,
                          width: 38,
                          height: 38,
                          borderRadius: BorderRadius.circular(9),
                        )
                      : const Icon(Icons.add_photo_alternate_outlined),
                ),
              ),
            Expanded(
              child: _field(
                key: ValueKey(item),
                node: _nodes.putIfAbsent(item, FocusNode.new),
                value: item.optDesc,
                max: 20,
                label: l.voteOptionLabel(index + 1),
                onChanged: (value) {
                  item.optDesc = value;
                  c.updateCanCreate();
                },
              ),
            ),
            if (deletable)
              IconButton(
                tooltip: l.commonRemove,
                icon: const Icon(Icons.close_rounded, size: 19),
                onPressed: () {
                  final node = _nodes.remove(item);
                  node?.unfocus();
                  WidgetsBinding.instance.addPostFrameCallback(
                    (_) => node?.dispose(),
                  );
                  c.onDel(c.options.indexOf(item));
                },
              ),
          ],
        ),
        const Divider(height: 1, indent: 40),
      ],
    );
  }
}
