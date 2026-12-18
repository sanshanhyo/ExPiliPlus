import 'dart:async';

import 'package:ex_piliplus/grpc/bilibili/main/community/reply/v1.pb.dart';
import 'package:ex_piliplus/grpc/reply.dart';
import 'package:ex_piliplus/services/followed_uploader_comment_settings.dart';
import 'package:ex_piliplus/services/followed_uploader_filter.dart';
import 'package:ex_piliplus/services/followed_uploader_reply_filter.dart';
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
    this.registerReply = true,
  });

  final ReplyInfo reply;
  final WidgetBuilder builder;
  final FollowedUploaderFilter? filter;
  final bool registerReply;

  @override
  State<FollowedUploaderCommentFilter> createState() =>
      _FollowedUploaderCommentFilterState();
}

class _FollowedUploaderCommentFilterState
    extends State<FollowedUploaderCommentFilter> {
  late FollowedUploaderFilter _filter;
  late Set<int> _authors;
  late FollowedUploaderReplyFilter _replies;
  bool _ready = false;
  int _preparation = 0;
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
    _replies = widget.filter == null
        ? FollowedUploaderCommentSettings.replyFilter
        : FollowedUploaderReplyFilter(_filter);
    if (widget.registerReply) _replies.register([widget.reply]);
    _authors = widget.registerReply
        ? ({
            ReplyGrpc.authorMid(widget.reply),
            ...widget.reply.replies.map(ReplyGrpc.authorMid),
          }..removeWhere((mid) => mid <= 0))
        : <int>{};
    _subscription = _filter.changes.listen((mid) {
      if (mid == null ||
          _authors.contains(mid) ||
          _replies.dependsOnAuthor(widget.reply, mid)) {
        if (_replies.isHidden(widget.reply)) _ready = true;
        _rebuild();
      }
    });
    _filter.observe(_authors);
    _prepare();
  }

  void _prepare() {
    final generation = ++_preparation;
    _ready =
        !widget.registerReply ||
        !_filter.enabled ||
        _replies.isHidden(widget.reply) ||
        _replies.wasPrepared(widget.reply) ||
        _filter.hasCachedResult(ReplyGrpc.authorMid(widget.reply));
    if (_ready) return;
    unawaited(
      _replies.prepare([widget.reply]).then((_) {
        if (mounted && generation == _preparation) {
          _ready = true;
          _rebuild();
        }
      }),
    );
  }

  void _settingsChanged() {
    _filter.refresh();
    _prepare();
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
    final authors = widget.registerReply
        ? ({
            ReplyGrpc.authorMid(widget.reply),
            ...widget.reply.replies.map(ReplyGrpc.authorMid),
          }..removeWhere((mid) => mid <= 0))
        : <int>{};
    if (oldWidget.filter != widget.filter ||
        oldWidget.registerReply != widget.registerReply ||
        authors.length != _authors.length ||
        !authors.containsAll(_authors)) {
      _filter.unobserve(_authors);
      unawaited(_subscription?.cancel());
      _connect();
    } else {
      if (widget.registerReply) _replies.register([widget.reply]);
      _filter.recheck(_authors);
      if (oldWidget.reply.id != widget.reply.id) _prepare();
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
  Widget build(BuildContext context) =>
      _ready ? widget.builder(context) : const SizedBox(height: 96);
}
