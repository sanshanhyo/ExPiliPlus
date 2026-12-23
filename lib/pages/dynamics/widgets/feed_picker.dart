import 'dart:async';

import 'package:ex_piliplus/common/widgets/glass_motion.dart';
import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/common/widgets/glass_surface.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/http/dynamics.dart';
import 'package:ex_piliplus/http/member.dart';
import 'package:ex_piliplus/models/dynamics/result.dart';
import 'package:ex_piliplus/models/dynamics/up.dart';
import 'package:ex_piliplus/pages/dynamics/controller.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/page_utils.dart';
import 'package:material_ui/material_ui.dart';

Future<void> showFeedPicker(
  BuildContext context,
  DynamicsController owner, {
  required bool authors,
}) async {
  final result = await showGlassSheet<Object>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _Picker(owner, authors),
  );
  if (!context.mounted) return;
  if (result is DynamicItemModel) {
    await PageUtils.pushDynDetail(result);
  } else if (result is UpItem) {
    for (final item
        in owner.loadingState.value.dataOrNull?.upList ?? const <UpItem>[]) {
      if (item.mid == result.mid) item.hasUpdate = false;
    }
    owner.onSelectUp(result.mid);
    owner.loadingState.refresh();
  }
}

String feedExcerpt(DynamicItemModel item) {
  final content = item.modules.moduleDynamic;
  final major = content?.major;
  return [
    content?.desc?.text,
    major?.opus?.title,
    major?.opus?.summary?.text,
    major?.archive?.title,
    major?.pgc?.title,
    major?.ugcSeason?.title,
  ].whereType<String>().where((s) => s.isNotEmpty).join(' ');
}

class _Picker extends StatefulWidget {
  const _Picker(this.owner, this.authors);
  final DynamicsController owner;
  final bool authors;
  @override
  State<_Picker> createState() => _PickerState();
}

class _PickerState extends State<_Picker> {
  final people = <UpItem>[];
  final mid = Accounts.main.mid;
  String search = '';
  int request = 0, page = 1;
  bool busy = false, more = true, failed = false;
  Timer? debounce;
  @override
  void initState() {
    super.initState();
    if (widget.authors) _fetch();
  }

  @override
  void dispose() {
    debounce?.cancel();
    super.dispose();
  }

  void _change(String input) {
    debounce?.cancel();
    request++;
    setState(() {
      search = input.trim();
      people.clear();
      page = 1;
      more = true;
      failed = false;
      busy = widget.authors;
    });
    if (widget.authors) {
      debounce = Timer(const Duration(milliseconds: 300), _fetch);
    }
  }

  Future<void> _fetch() async {
    final token = ++request;
    setState(() {
      busy = true;
      failed = false;
    });
    try {
      final List<UpItem>? rows = search.isEmpty
          ? (await DynamicsHttp.followings(vmid: mid, pn: page)).data.upList
          : (await MemberHttp.getfollowSearch(
              mid: mid,
              ps: 20,
              pn: page,
              name: search,
            )).data.list;
      if (!mounted || request != token) return;
      final ids = people.map((e) => e.mid).toSet();
      final fresh = rows?.where((e) => ids.add(e.mid)).toList() ?? [];
      people.addAll(fresh);
      more = fresh.isNotEmpty && (rows?.length ?? 0) >= 20;
      page++;
    } catch (_) {
      if (mounted && request == token) failed = true;
    } finally {
      if (mounted && request == token) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    final posts = widget.authors
        ? const <DynamicItemModel>[]
        : (widget.owner.controller?.loadingState.value.dataOrNull ??
                  const <DynamicItemModel>[])
              .where((item) {
                if (item.visible == false) return false;
                if (search.isEmpty) return true;
                return [
                  item.modules.moduleAuthor?.name,
                  feedExcerpt(item),
                  if (item.orig != null) feedExcerpt(item.orig!),
                ].join(' ').toLowerCase().contains(search.toLowerCase());
              })
              .toList();
    final count = widget.authors ? people.length : posts.length;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .72,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: TextField(
                autofocus: !widget.authors,
                onChanged: _change,
                decoration: glassInput(
                  context,
                  InputDecoration(
                    prefixIcon: const Icon(Icons.search),
                    hintText: widget.authors
                        ? '${l.commonSearch} · ${l.mineFollowing}'
                        : zh
                        ? '搜索当前已加载的动态'
                        : 'Search loaded posts',
                  ),
                  radius: 24,
                ),
              ),
            ),
            Expanded(
              child: ListView.builder(
                key: ValueKey(search),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                itemCount: count + 1,
                itemBuilder: (context, i) {
                  if (i == count) {
                    return Center(
                      child: busy
                          ? const GlassMotion.dots()
                          : widget.authors && (more || failed)
                          ? TextButton(
                              onPressed: _fetch,
                              child: Text(
                                failed ? l.commonTapToRetry : l.commonSeeMore,
                              ),
                            )
                          : Padding(
                              padding: const EdgeInsets.all(18),
                              child: Text(
                                count == 0
                                    ? (zh ? '暂无匹配结果' : 'No matches')
                                    : l.commonNoMore,
                              ),
                            ),
                    );
                  }
                  final user = widget.authors ? people[i] : null;
                  final post = widget.authors ? null : posts[i];
                  final author = post?.modules.moduleAuthor;
                  return ListTile(
                    leading: NetworkImgLayer(
                      width: 36,
                      height: 36,
                      type: .avatar,
                      src: user?.face ?? author?.face,
                    ),
                    selected: user?.mid == widget.owner.currentMid,
                    title: Text(
                      user?.uname ?? author?.name ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: post == null
                        ? null
                        : Text(
                            feedExcerpt(post),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                    onTap: () => Navigator.pop(context, user ?? post),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
