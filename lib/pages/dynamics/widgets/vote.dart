import 'package:ex_piliplus/common/widgets/glass_motion.dart';
import 'package:ex_piliplus/common/widgets/visual_effects.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:ex_piliplus/common/widgets/glass_routes.dart';

import 'dart:async';

import 'package:ex_piliplus/common/widgets/avatars.dart';
import 'package:ex_piliplus/common/widgets/badge.dart';
import 'package:ex_piliplus/common/widgets/dialog/report.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/http/dynamics.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models/common/badge_type.dart';
import 'package:ex_piliplus/models/common/image_preview_type.dart';
import 'package:ex_piliplus/models/dynamics/vote_model.dart';
import 'package:ex_piliplus/models_new/followee_votes/vote.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/date_utils.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/grid.dart';
import 'package:ex_piliplus/utils/num_utils.dart';
import 'package:ex_piliplus/utils/page_utils.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:collection/collection.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class VotePanel extends StatefulWidget {
  final VoteInfo voteInfo;
  final FutureOr<LoadingState<VoteInfo>> Function(Set<int>, bool) onVote;

  const VotePanel({
    super.key,
    required this.voteInfo,
    required this.onVote,
  });

  @override
  State<VotePanel> createState() => _VotePanelState();
}

class _VotePanelState extends State<VotePanel> {
  late bool anonymous = false;
  final _sending = false.obs;

  late VoteInfo _voteInfo;
  late final RxList<int> groupValue =
      (_voteInfo.myVotes?.toList() ?? <int>[]).obs;
  late var _percentage = _cnt2Percentage(_voteInfo.options);
  late bool _enabled =
      groupValue.isEmpty &&
      (_voteInfo.endTime ?? 0) * 1000 > DateTime.now().millisecondsSinceEpoch;
  late bool _showPercentage = !_enabled;
  late final _maxCnt = _voteInfo.choiceCnt ?? _voteInfo.options.length;
  final isLogin = Accounts.main.isLogin;
  late final followeeVote = Rxn<List<FolloweeVote>>();

  @override
  void initState() {
    super.initState();
    _voteInfo = widget.voteInfo;
    if (isLogin) {
      DynamicsHttp.followeeVotes(voteId: _voteInfo.voteId).then((res) {
        if (!mounted) return;
        if (res case Success(:final response)) {
          followeeVote.value = response;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final size = MediaQuery.sizeOf(context);
    final usePortrait = size.width < 600 || size.shortestSide >= 600;
    final right = [
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(
              _enabled
                  ? context.l10n.feedPollOptions
                  : groupValue.isEmpty
                  ? context.l10n.feedPollEnded
                  : context.l10n.feedPollCompleted,
            ),
          ),
          if (_enabled) Obx(() => Text('${groupValue.length} / $_maxCnt')),
        ],
      ),
      Flexible(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: _voteInfo.type == 1 && !PlatformUtils.isMobile
              ? GridView.builder(
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  itemCount: _voteInfo.options.length,
                  gridDelegate: SliverGridDelegateWithExtentAndRatio(
                    maxCrossAxisExtent: 100,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    mainAxisExtent: MediaQuery.textScalerOf(context).scale(50),
                  ),
                  itemBuilder: (context, index) =>
                      _buildPicOptions(index, theme.colorScheme),
                )
              : ListView.separated(
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  itemCount: _voteInfo.options.length,
                  itemBuilder: (context, index) => _buildOptions(index),
                  separatorBuilder: (context, index) =>
                      const SizedBox(height: 6),
                ),
        ),
      ),
      if (_enabled) ...[
        _checkBoxes,
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Obx(
            () => OutlinedButton(
              onPressed: groupValue.isNotEmpty && !_sending.value
                  ? () async {
                      if (_sending.value) return;
                      _sending.value = true;
                      try {
                        final res = await widget.onVote(
                          groupValue.toSet(),
                          anonymous,
                        );
                        if (!mounted) return;
                        if (res case Success(:final response)) {
                          _enabled = false;
                          _showPercentage = true;
                          _voteInfo = response;
                          _percentage = _cnt2Percentage(_voteInfo.options);
                          setState(() {});
                        } else {
                          res.toast();
                        }
                      } catch (error) {
                        if (mounted) SmartDialog.showToast(error.toString());
                      } finally {
                        if (mounted) _sending.value = false;
                      }
                    }
                  : null,
              child: Center(
                child: _sending.value
                    ? const GlassMotion.ring()
                    : Text(context.l10n.feedPoll),
              ),
            ),
          ),
        ),
      ],
    ];
    Widget title = Text(
      _voteInfo.title ?? '',
      style: theme.textTheme.titleMedium,
    );
    if (isLogin) {
      title = Row(
        spacing: 3,
        crossAxisAlignment: .start,
        children: [
          Expanded(child: title),
          Obx(() {
            final list = followeeVote.value;
            if (list != null && list.isNotEmpty) {
              return GestureDetector(
                behavior: .opaque,
                onTap: () {
                  showGlassDialog(
                    context: context,
                    builder: (context) {
                      final colorScheme = ColorScheme.of(context);
                      return SimpleDialog(
                        clipBehavior: .hardEdge,
                        title: Text(context.l10n.feedFollowedPeopleVotes),
                        contentPadding: const .only(bottom: 12),
                        titlePadding: const .fromLTRB(20, 20, 20, 10),
                        children: list
                            .map(
                              (e) => ListTile(
                                dense: true,
                                onTap: () =>
                                    Get.toNamed('/member?mid=${e.mid}'),
                                leading: NetworkImgLayer(
                                  src: e.face,
                                  width: 40,
                                  height: 40,
                                  type: .avatar,
                                ),
                                title: Text.rich(
                                  style: const TextStyle(fontSize: 13),
                                  TextSpan(
                                    children: [
                                      TextSpan(text: e.name),
                                      TextSpan(
                                        text: ' ${context.l10n.feedVotedFor} ',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: colorScheme.outline,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                subtitle: Text(
                                  style: const TextStyle(fontSize: 13),
                                  e.votes
                                      .map(
                                        (vote) => _voteInfo.options
                                            .firstWhereOrNull(
                                              (e) => e.optIdx == vote,
                                            )
                                            ?.optDesc,
                                      )
                                      .join(context.l10n.commonListSeparator),
                                ),
                              ),
                            )
                            .toList(),
                      );
                    },
                  );
                },
                child: Row(
                  mainAxisSize: .min,
                  children: [
                    avatars(
                      colorScheme: theme.colorScheme,
                      users: list.take(3),
                    ),
                    Icon(
                      size: 18,
                      color: theme.colorScheme.outline.withValues(alpha: .7),
                      Icons.keyboard_arrow_right,
                    ),
                  ],
                ),
              );
            }
            return const SizedBox.shrink();
          }),
        ],
      );
    }
    Widget child = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        title,
        if (_voteInfo.desc != null)
          Text(
            _voteInfo.desc!,
            style: theme.textTheme.titleSmall!.copyWith(
              color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.8),
            ),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Wrap(
            spacing: 10,
            runSpacing: 5,
            children: [
              Text(
                context.l10n.feedPollEndsAt(
                  DateFormatUtils.format(
                    _voteInfo.endTime,
                    format: DateFormatUtils.longFormatDs,
                  ),
                ),
              ),
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: NumUtils.numFormat(_voteInfo.joinNum),
                      style: TextStyle(color: theme.colorScheme.primary),
                    ),
                    TextSpan(
                      text: context.l10n.feedParticipantCount(''),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (usePortrait) ...right,
      ],
    );
    if (!usePortrait) {
      child = Row(
        spacing: 12,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: child),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: right,
            ),
          ),
        ],
      );
    }
    return child;
  }

  Widget get _checkBoxes => Wrap(
    spacing: 16,
    children: [
      CheckBoxText(
        text: context.l10n.feedShowPercentage,
        selected: _showPercentage,
        onChanged: (value) {
          setState(() {
            _showPercentage = value;
          });
        },
      ),
      CheckBoxText(
        text: context.l10n.feedAnonymous,
        selected: anonymous,
        onChanged: (val) => anonymous = val,
      ),
    ],
  );

  Widget _buildPicOptions(int index, ColorScheme colorScheme) {
    void onLongPress() => PageUtils.imageView(
      initialPage: index,
      scrollWheelZoom: true,
      imgList: _voteInfo.options
          .map((e) => SourceModel(url: e.imgUrl!))
          .toList(),
    );
    return Card(
      clipBehavior: Clip.hardEdge,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(6)),
      ),
      child: Builder(
        builder: (context) {
          final opt = _voteInfo.options[index];
          final selected = groupValue.contains(opt.optIdx);
          return InkWell(
            onTap: !_enabled
                ? null
                : () => _onSelected(context, !selected, opt.optIdx!),
            onLongPress: PlatformUtils.isMobile ? onLongPress : null,
            onSecondaryTap: PlatformUtils.isDesktop ? onLongPress : null,
            child: Column(
              spacing: 5,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    AspectRatio(
                      aspectRatio: 1,
                      child: LayoutBuilder(
                        builder: (context, constraints) => NetworkImgLayer(
                          src: opt.imgUrl,
                          width: constraints.maxWidth,
                          height: constraints.maxHeight,
                          type: .emote,
                        ),
                      ),
                    ),
                    if (_enabled || selected)
                      Positioned(
                        right: 4,
                        top: 4,
                        width: 20,
                        height: 20,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: selected
                                ? colorScheme.primaryContainer
                                : null,
                            border: selected
                                ? null
                                : Border.all(
                                    color: colorScheme.primaryContainer,
                                  ),
                          ),
                          child: selected
                              ? Icon(
                                  size: 15,
                                  Icons.check_rounded,
                                  color: colorScheme.onPrimaryContainer,
                                )
                              : null,
                        ),
                      ),
                    if (_showPercentage) ...[
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: -1,
                        child: LinearProgressIndicator(
                          // ignore: deprecated_member_use
                          year2023: true,
                          value: _percentage[index],
                        ),
                      ),
                      PBadge(
                        right: 6,
                        bottom: 8,
                        type: PBadgeType.primary,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 3,
                          vertical: 1,
                        ),
                        text:
                            '${(_percentage[index] * 100).toStringAsFixed(0)}%',
                      ),
                    ],
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  child: Text(
                    opt.optDesc!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildOptions(int index) {
    return Builder(
      builder: (context) {
        final opt = _voteInfo.options[index];
        final selected = groupValue.contains(opt.optIdx);
        if (PlatformUtils.isMobile) {
          return MobilePollOption(
            label: opt.optDesc ?? '',
            image: opt.imgUrl,
            selected: selected,
            percentage: _showPercentage ? _percentage[index] : null,
            onTap: !_enabled || opt.optIdx == null
                ? null
                : () {
                    if (!_sending.value) {
                      _onSelected(context, !selected, opt.optIdx!);
                    }
                  },
            onPreview: () => PageUtils.imageView(
              initialPage: 0,
              imgList: [SourceModel(url: opt.imgUrl!)],
            ),
          );
        }
        return PercentageChip(
          label: opt.optDesc!,
          percentage: _showPercentage ? _percentage[index] : null,
          selected: selected,
          onSelected: !_enabled
              ? null
              : (value) => _onSelected(context, value, opt.optIdx!),
        );
      },
    );
  }

  void _onSelected(BuildContext itemCtx, bool value, int optidx) {
    final bool isMax = groupValue.length >= _maxCnt;
    if (isMax && value && !groupValue.contains(optidx)) {
      groupValue
        ..removeAt(0)
        ..add(optidx);
      setState(() {});
      return;
    }

    if (value) {
      groupValue.add(optidx);
    } else {
      groupValue.remove(optidx);
    }
    (itemCtx as Element).markNeedsBuild();
  }

  static List<double> _cnt2Percentage(List<Option> options) {
    final total = options.fold(0, (sum, opt) => sum + opt.cnt);
    return total == 0
        ? List<double>.filled(options.length, 0)
        : options.map((i) => i.cnt / total).toList(growable: false);
  }
}

class PercentageChip extends StatelessWidget {
  final String label;
  final double? percentage;
  final bool selected;
  final ValueChanged<bool>? onSelected;

  const PercentageChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelected,
    this.percentage,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return ChoiceChip(
      tooltip: label,
      labelPadding: EdgeInsets.zero,
      padding: EdgeInsets.zero,
      showCheckmark: false,
      clipBehavior: Clip.hardEdge,
      label: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          if (percentage != null)
            Positioned.fill(
              left: 0,
              child: FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: percentage,
                child: ColoredBox(
                  color: selected
                      ? colorScheme.inversePrimary
                      : colorScheme.outlineVariant,
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              spacing: 8,
              children: [
                Expanded(
                  child: Row(
                    spacing: 4,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (selected)
                        Icon(
                          Icons.check_circle,
                          size: 12,
                          color: colorScheme.onPrimaryContainer,
                        ),
                    ],
                  ),
                ),
                if (percentage != null)
                  Text('${(percentage! * 100).toStringAsFixed(0)}%'),
              ],
            ),
          ),
        ],
      ),
      selected: selected,
      onSelected: onSelected,
    );
  }
}

Future<void> showVoteDialog(
  BuildContext context,
  int voteId, {
  int? dynamicId,
  ValueChanged<VoteInfo>? onResult,
}) async {
  final voteInfo = await DynamicsHttp.voteInfo(voteId);
  if (context.mounted) {
    if (voteInfo case Success(:final response)) {
      if (PlatformUtils.isMobile) {
        if (response.myVotes?.isNotEmpty == true ||
            (response.endTime ?? 0) * 1000 <=
                DateTime.now().millisecondsSinceEpoch) {
          onResult?.call(response);
        }
        await showGlassSheet<void>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          builder: (ctx) => SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(ctx).height * .81,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 36,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(
                        color: ColorScheme.of(ctx).outlineVariant,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    Flexible(
                      child: VotePanel(
                        voteInfo: response,
                        onVote: (votes, anonymous) async {
                          final result = await DynamicsHttp.doVote(
                            voteId: voteId,
                            votes: votes.toList(),
                            anonymous: anonymous,
                            dynamicId: dynamicId,
                          );
                          if (result case Success(:final response)) {
                            response.myVotes ??= votes.toList();
                            onResult?.call(response);
                          }
                          return result;
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        return;
      }
      showGlassDialog(
        context: context,
        builder: (context) => Dialog(
          constraints: const BoxConstraints(minWidth: 280, maxWidth: 625),
          child: Padding(
            padding: const .all(24),
            child: VotePanel(
              voteInfo: response,
              onVote: (votes, anonymous) => DynamicsHttp.doVote(
                voteId: voteId,
                votes: votes.toList(),
                anonymous: anonymous,
                dynamicId: dynamicId,
              ),
            ),
          ),
        ),
      );
    } else {
      voteInfo.toast();
    }
  }
}

/// Dynamic feeds only carry a poll summary. Load choices on demand and
/// reflect the authoritative response in the original card after voting.
class MobilePollCard extends StatefulWidget {
  const MobilePollCard({
    super.key,
    required this.voteId,
    required this.title,
    this.participants,
    this.dynamicId,
  });
  final int voteId;
  final String title;
  final int? participants;
  final int? dynamicId;

  @override
  State<MobilePollCard> createState() => _MobilePollCardState();
}

class _MobilePollCardState extends State<MobilePollCard> {
  VoteInfo? _result;
  bool _busy = false;
  Future<void> _open() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await showVoteDialog(
        context,
        widget.voteId,
        dynamicId: widget.dynamicId,
        onResult: (result) {
          if (mounted) setState(() => _result = result);
        },
      );
    } catch (error) {
      if (mounted) SmartDialog.showToast(error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    final result = _result;
    final counts = result == null
        ? const <double>[]
        : _VotePanelState._cnt2Percentage(result.options);
    return Material(
      color: colors.primary.withValues(alpha: .055),
      shape: RoundedRectangleBorder(
        side: BorderSide(color: colors.primary.withValues(alpha: .17)),
        borderRadius: BorderRadius.circular(19),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: _open,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.poll_outlined, size: 20, color: colors.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      result?.title ?? widget.title,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                ],
              ),
              if (result != null)
                for (final (i, opt) in result.options.indexed.take(3))
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: MobilePollOption(
                      label: opt.optDesc ?? '',
                      percentage: counts[i],
                      selected: result.myVotes?.contains(opt.optIdx) == true,
                    ),
                  ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      context.l10n.feedParticipantCount(
                        NumUtils.numFormat(
                          result?.joinNum ?? widget.participants,
                        ),
                      ),
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                  ),
                  const SizedBox(width: 4),
                  if (_busy)
                    const GlassMotion.ring()
                  else
                    Icon(
                      Icons.arrow_forward_ios_rounded,
                      size: 15,
                      color: colors.primary,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class MobilePollOption extends StatelessWidget {
  const MobilePollOption({
    super.key,
    required this.label,
    required this.selected,
    this.image,
    this.percentage,
    this.onTap,
    this.onPreview,
  });
  final String label;
  final bool selected;
  final String? image;
  final double? percentage;
  final VoidCallback? onTap;
  final VoidCallback? onPreview;

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    final radius = BorderRadius.circular(15);
    return Semantics(
      selected: selected,
      button: onTap != null,
      child: AnimatedContainer(
        duration: VisualEffects.of(context).duration(160),
        decoration: BoxDecoration(
          color: (selected ? colors.primary : colors.onSurface).withValues(
            alpha: selected ? .115 : .035,
          ),
          border: Border.all(
            color: (selected ? colors.primary : colors.onSurface).withValues(
              alpha: selected ? .56 : .10,
            ),
          ),
          borderRadius: radius,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: radius,
            onTap: onTap,
            onLongPress: image?.isNotEmpty == true ? onPreview : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      if (image?.isNotEmpty == true) ...[
                        NetworkImgLayer(
                          src: image,
                          width: 44,
                          height: 44,
                          borderRadius: BorderRadius.circular(9),
                        ),
                        const SizedBox(width: 9),
                      ],
                      Expanded(child: Text(label)),
                      if (selected)
                        Padding(
                          padding: const EdgeInsets.only(left: 5),
                          child: Icon(
                            Icons.check_circle_rounded,
                            color: colors.primary,
                            size: 17,
                          ),
                        ),
                      if (percentage != null)
                        Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: Text(
                            '${(percentage! * 100).round()}%',
                            style: Theme.of(context).textTheme.labelMedium,
                          ),
                        ),
                    ],
                  ),
                  if (percentage != null) ...[
                    const SizedBox(height: 8),
                    GlassProgress(
                      value: percentage!,
                      height: 4,
                      color: selected
                          ? colors.primary
                          : colors.onSurfaceVariant,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
