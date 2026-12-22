import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

part 'state_art.dart';

enum GlassScene {
  favorite('还没有收藏', '喜欢的视频，可以先收藏起来。'),
  comment('还没有评论', '说说你的想法，来发第一条评论吧。'),
  history('暂无观看记录', '看过的视频会出现在这里。'),
  dynamicFeed('还没有新动态', '关注感兴趣的 UP 主，在这里查看更新。'),
  download('暂无下载任务', '缓存视频后，离线也能观看。'),
  search('没有找到相关结果', '试试其他关键词，或减少筛选条件。'),
  network('网络连接失败', '请检查网络连接，然后再试一次。'),
  service('服务暂时不可用', '请稍后重试。'),
  permission('访问受限', ''),
  login('请先登录', ''),
  unavailable('视频暂时无法播放', '视频可能已删除，或发布者调整了访问权限。'),
  end('已经到底了', ''),
  pagination('下一页加载失败', '已加载的内容仍然可以浏览。');

  const GlassScene(this.title, this.hint);
  final String title, hint;
  static GlassScene forMessage(String message) {
    final s = message.toLowerCase();
    if (RegExp('未登录|请先登录|登录失效|登录过期|not logged|unauthorized').hasMatch(s)) {
      return login;
    }
    if (RegExp('权限|禁止访问|permission|forbidden').hasMatch(s)) return permission;
    if (RegExp('视频.*(删除|失效|不存在|下架|不可用)').hasMatch(s)) return unavailable;
    if (RegExp(
      '网络|超时|timeout|timed out|connection|socketexception|dns|offline|network',
    ).hasMatch(s)) {
      return network;
    }
    return service;
  }
}

class GlassStateArt extends StatelessWidget {
  const GlassStateArt(this.scene, {super.key, this.size = 132});
  final GlassScene scene;
  final double size;

  @override
  Widget build(BuildContext context) {
    final graphic = SvgPicture.string(
      '$_start${_shapes[scene.index]}$_end',
      theme: SvgTheme(currentColor: Theme.of(context).colorScheme.primary),
      width: size,
      height: size * .8,
      excludeFromSemantics: true,
    );
    if (MediaQuery.disableAnimationsOf(context) || size < 40) return graphic;
    return TweenAnimationBuilder<double>(
      key: ValueKey(scene),
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 310),
      curve: Curves.easeOutCubic,
      child: graphic,
      builder: (_, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, (1 - t) * 8),
          child: Transform.scale(scale: .93 + t * .07, child: child),
        ),
      ),
    );
  }
}

class GlassListEnd extends StatelessWidget {
  const GlassListEnd({super.key, this.retry});
  final VoidCallback? retry;
  @override
  Widget build(BuildContext context) {
    final failed = retry != null;
    final content = Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 5,
      children: [
        GlassStateArt(
          failed ? GlassScene.pagination : GlassScene.end,
          size: 26,
        ),
        Text(
          failed ? context.l10n.commonTapToRetry : context.l10n.commonNoMore,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: failed
                ? ColorScheme.of(context).primary
                : ColorScheme.of(context).onSurfaceVariant,
          ),
        ),
      ],
    );
    return failed ? TextButton(onPressed: retry, child: content) : content;
  }
}
