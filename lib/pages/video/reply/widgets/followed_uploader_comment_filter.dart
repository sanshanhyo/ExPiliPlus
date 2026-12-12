import 'dart:async';

import 'package:ex_piliplus/grpc/bilibili/main/community/reply/v1.pb.dart';
import 'package:ex_piliplus/grpc/reply.dart';
import 'package:ex_piliplus/services/followed_uploader_comment_settings.dart';
import 'package:ex_piliplus/services/followed_uploader_filter.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:flutter/widgets.dart';

/// Checks only the root and inline previews of a mounted comment row. Results
/// rebuild affected rows, and unmounting releases queued work for these authors.
class FollowedUploaderCommentFilter extends StatefulWidget {
  const FollowedUploaderCommentFilter({
    super.key,
    required this.reply,
    required this.builder,
    this.filter,
  });

  final ReplyInfo reply;
  final WidgetBuilder builder;
  final FollowedUploaderFilter? filter;

  @override
  State<FollowedUploaderCommentFilter> createState() =>
      _FollowedUploaderCommentFilterState();
}

class _FollowedUploaderCommentFilterState
    extends State<FollowedUploaderCommentFilter> {
  late FollowedUploaderFilter _filter;
  late Set<int> _authors;
  StreamSubscription<int?>? _subscription;
  bool _scheduled = false;

  @override
  void initState() {
    super.initState();
    _connect();
    FollowedUploaderCommentSettings.revision.addListener(_settingsChanged);
    Accounts.mainRevision.addListener(_settingsChanged);
    GStorage.importRevision.addListener(_settingsChanged);
  }

  void _connect() {
    _filter = widget.filter ?? FollowedUploaderCommentSettings.filter;
    _authors = {
      ReplyGrpc.authorMid(widget.reply),
      ...widget.reply.replies.map(ReplyGrpc.authorMid),
    }..removeWhere((mid) => mid <= 0);
    _subscription = _filter.changes.listen((mid) {
      if (mid == null || _authors.contains(mid)) _rebuild();
    });
    _filter.observe(_authors);
  }

  void _settingsChanged() {
    _filter.refresh();
    _rebuild();
  }

  void _rebuild() {
    if (_scheduled) return;
    _scheduled = true;
    scheduleMicrotask(() {
      _scheduled = false;
      if (mounted) setState(() {});
    });
  }

  @override
  void didUpdateWidget(FollowedUploaderCommentFilter oldWidget) {
    super.didUpdateWidget(oldWidget);
    final authors = {
      ReplyGrpc.authorMid(widget.reply),
      ...widget.reply.replies.map(ReplyGrpc.authorMid),
    }..removeWhere((mid) => mid <= 0);
    if (oldWidget.filter != widget.filter ||
        authors.length != _authors.length ||
        !authors.containsAll(_authors)) {
      _filter.unobserve(_authors);
      unawaited(_subscription?.cancel());
      _connect();
    } else {
      _filter.recheck(_authors);
    }
  }

  @override
  void dispose() {
    FollowedUploaderCommentSettings.revision.removeListener(_settingsChanged);
    Accounts.mainRevision.removeListener(_settingsChanged);
    GStorage.importRevision.removeListener(_settingsChanged);
    _filter.unobserve(_authors);
    unawaited(_subscription?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}
