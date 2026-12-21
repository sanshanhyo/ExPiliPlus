import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:ex_piliplus/grpc/bilibili/main/community/reply/v1.pb.dart';
import 'package:ex_piliplus/grpc/bilibili/pagination.pb.dart';
import 'package:ex_piliplus/grpc/grpc_req.dart';
import 'package:ex_piliplus/grpc/reply.dart';
import 'package:ex_piliplus/grpc/url.dart';
import 'package:ex_piliplus/http/init.dart';
import 'package:ex_piliplus/utils/global_data.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

// One refresh must not scan an arbitrarily long run of hidden server pages.
// Count transport requests so this gate has the same result on slow CI hosts.
const _maximumRequestsPerRefresh = 3;
const _pageSize = 20;

class _MemoryBox implements Box<dynamic> {
  final Map<dynamic, dynamic> _values = {};

  @override
  dynamic get(dynamic key, {dynamic defaultValue}) =>
      _values.containsKey(key) ? _values[key] : defaultValue;

  @override
  Future<void> put(dynamic key, dynamic value) async => _values[key] = value;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

enum _Filters { off, uidOnly, nicknameOnly, both }

class _ReplyAdapter implements HttpClientAdapter {
  _ReplyAdapter(this.pages);

  final Map<String, MainListReply> pages;
  final List<MainListReq> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    expect(options.method, 'POST');
    expect(options.uri.path, GrpcUrl.mainList);
    final request = MainListReq.fromBuffer(
      GrpcReq.decompressProtobuf(options.data as Uint8List),
    );
    requests.add(request);
    // Keep a broken/cyclic implementation finite without reaching the network.
    if (requests.length > 16) {
      return ResponseBody.fromBytes(
        const [],
        200,
        headers: {
          'grpc-status': ['13'],
        },
      );
    }
    final offset = request.pagination.offset;
    expect(pages, contains(offset), reason: 'Unexpected reply cursor $offset');
    return ResponseBody.fromBytes(
      GrpcReq.compressProtobuf(pages[offset]!.writeToBuffer()),
      200,
      headers: {
        'grpc-status': ['0'],
        Headers.contentTypeHeader: ['application/grpc'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

ReplyInfo _reply(
  int index, {
  bool blockedUid = false,
  bool blockedName = false,
}) => ReplyInfo(
  id: Int64(index + 1),
  oid: Int64(1001),
  type: Int64.ONE,
  mid: Int64(blockedUid ? 12345678901 + index : 1000 + index),
  member: Member(name: blockedName ? 'blocked-name-$index' : 'Viewer $index'),
  content: Content(message: 'Original comment $index'),
);

MainListReply _page(
  Iterable<ReplyInfo> replies, {
  String nextOffset = '',
  bool isEnd = false,
  ReplyInfo? upTop,
}) => MainListReply(
  replies: replies,
  upTop: upTop,
  cursor: CursorReply(isEnd: isEnd),
  paginationReply: FeedPaginationReply(nextOffset: nextOffset),
  subjectControl: SubjectControl(count: Int64(200), upMid: Int64(1001)),
);

void _configure(_Filters filters) {
  ReplyGrpc.replyUidLengthLimit =
      filters == _Filters.uidOnly || filters == _Filters.both ? 10 : 0;
  ReplyGrpc.replyUsernameFilterList =
      filters == _Filters.nicknameOnly || filters == _Filters.both
      ? 'blocked-name'
      : '';
}

Future<MainListReply> _refresh({
  String? offset,
  Mode mode = Mode.MAIN_LIST_TIME,
}) async {
  final result = await ReplyGrpc.mainList(
    type: 1,
    oid: 1001,
    rpid: Int64(42),
    mode: mode,
    offset: offset,
  );
  expect(result.isSuccess, isTrue);
  return result.data;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GStorage.setting = _MemoryBox();
    GStorage.localCache = _MemoryBox();
    await GStorage.setting.put(SettingBoxKey.enableHttp2, false);
    await GStorage.setting.put(SettingBoxKey.retryCount, 0);
    Request();
    Request.dio.interceptors.clear();
  });

  setUp(() {
    _configure(_Filters.off);
    ReplyGrpc.enableFilter = false;
    ReplyGrpc.antiGoodsReply = false;
    ReplyGrpc.blockAtOnlyReply = false;
    ReplyGrpc.blockReplyAtCount = null;
    GlobalData().blackMids.clear();
  });

  test(
    'desktop filter statistics collect unique fetched roots across refills',
    () async {
      _configure(_Filters.both);
      final repeated = _reply(1, blockedName: true);
      final withChildren = _reply(2)..replies.add(_reply(3));
      Request.dio.httpClientAdapter = _ReplyAdapter({
        '': _page(
          [_reply(0, blockedUid: true)],
          upTop: repeated,
          nextOffset: 'next',
        ),
        'next': _page([withChildren], upTop: repeated, isEnd: true),
      });
      final received = <Int64>{};
      final response = await ReplyGrpc.mainList(
        type: 1,
        oid: 1001,
        mode: Mode.MAIN_LIST_HOT,
        offset: null,
        receivedRootIds: received,
      );
      expect(received, {Int64(1), Int64(2), Int64(3)});
      expect(response.data.replies.single.id, Int64(3));
    },
  );

  test('removed child previews do not leave a phantom reply count', () async {
    _configure(_Filters.nicknameOnly);
    final pinned = _reply(1)
      ..count = Int64.ONE
      ..replies.add(_reply(2, blockedName: true));
    final partial = _reply(3)
      ..count = Int64(7)
      ..replies.addAll([_reply(4, blockedName: true), _reply(5)]);
    Request.dio.httpClientAdapter = _ReplyAdapter({
      '': _page([partial], upTop: pinned, isEnd: true),
    });
    final page = await _refresh();
    expect(page.upTop.count, Int64.ZERO);
    expect(page.upTop.replies, isEmpty);
    expect(page.replies.single.count, Int64(6));
    expect(page.replies.single.replies.single.id, Int64(6));
  });

  for (final filters in _Filters.values) {
    test(
      '${filters.name} preserves visible comments and pagination in one request',
      () async {
        _configure(filters);
        final rows = List.generate(
          _pageSize,
          (index) => _reply(
            index,
            blockedUid: index % 4 == 0 || index % 4 == 2,
            blockedName: index % 4 == 1 || index % 4 == 2,
          ),
        );
        final adapter = _ReplyAdapter({
          'resume-cursor': _page(rows, nextOffset: 'next-cursor'),
        });
        Request.dio.httpClientAdapter = adapter;
        final response = await _refresh(
          offset: 'resume-cursor',
          mode: Mode.MAIN_LIST_HOT,
        );
        final expectedIds = [
          for (var index = 0; index < _pageSize; index++)
            if (switch (filters) {
              _Filters.off => true,
              _Filters.uidOnly => index % 4 == 1 || index % 4 == 3,
              _Filters.nicknameOnly => index % 4 == 0 || index % 4 == 3,
              _Filters.both => index % 4 == 3,
            })
              Int64(index + 1),
        ];
        expect(response.replies.map((reply) => reply.id), expectedIds);
        expect(response.paginationReply.nextOffset, 'next-cursor');
        expect(response.cursor.isEnd, isFalse);
        expect(response.subjectControl.count, Int64(200));
        expect(adapter.requests, hasLength(1));
        final request = adapter.requests.single;
        expect(request.pagination.offset, 'resume-cursor');
        expect(request.mode, Mode.MAIN_LIST_HOT);
        expect(request.oid, Int64(1001));
        expect(request.type, Int64.ONE);
        expect(request.rpid, Int64(42));
      },
    );
  }

  test(
    'a short hidden run keeps continuation within the refresh request budget',
    () async {
      _configure(_Filters.both);
      final adapter = _ReplyAdapter({
        '': _page([
          _reply(0, blockedUid: true),
          _reply(1, blockedName: true),
        ], nextOffset: 'visible-page'),
        'visible-page': _page([_reply(2)], nextOffset: 'later-page'),
      });
      Request.dio.httpClientAdapter = adapter;
      final response = await _refresh();
      expect(
        adapter.requests.length,
        lessThanOrEqualTo(_maximumRequestsPerRefresh),
      );
      expect(response.cursor.isEnd, isFalse);
      final nextOffset = response.paginationReply.nextOffset;
      expect(nextOffset, isNotEmpty);
      if (response.replies.isEmpty) {
        expect(nextOffset, 'visible-page');
        final continuation = await _refresh(offset: nextOffset);
        expect(continuation.replies.single.id, Int64(3));
        expect(continuation.paginationReply.nextOffset, 'later-page');
      } else {
        expect(response.replies.single.id, Int64(3));
        expect(nextOffset, 'later-page');
      }
    },
  );

  for (final filters in [_Filters.uidOnly, _Filters.both]) {
    test('${filters.name} limits serial refetches across eight hidden pages', () async {
      _configure(filters);
      final adapter = _ReplyAdapter({
        for (var page = 0; page < 9; page++)
          page == 0 ? '' : 'page-$page': _page(
            List.generate(
              _pageSize,
              (index) => _reply(
                page * _pageSize + index,
                blockedUid:
                    page < 8 && (filters == _Filters.uidOnly || index.isOdd),
                blockedName:
                    page < 8 && filters == _Filters.both && index.isEven,
              ),
            ),
            nextOffset: page < 8 ? 'page-${page + 1}' : '',
            isEnd: page == 8,
          ),
      });
      Request.dio.httpClientAdapter = adapter;
      final response = await _refresh();
      expect(response.replies.any(ReplyGrpc.needRemoveGrpc), isFalse);
      expect(
        adapter.requests.length,
        lessThanOrEqualTo(_maximumRequestsPerRefresh),
        reason:
            'One comment refresh must return control after at most '
            '$_maximumRequestsPerRefresh server pages. UID/nickname filtering '
            'must not serialize the entire hidden run into the refresh.',
      );
      if (response.replies.isEmpty) {
        expect(response.cursor.isEnd, isFalse);
        expect(
          adapter.requests.map((request) => request.pagination.offset),
          [
            for (var page = 0; page < adapter.requests.length; page++)
              page == 0 ? '' : 'page-$page',
          ],
        );
        expect(
          response.paginationReply.nextOffset,
          'page-${adapter.requests.length}',
        );
      }
    });
  }

  test('a nonadvancing hidden-page cursor returns control within the request budget', () async {
    _configure(_Filters.uidOnly);
    final adapter = _ReplyAdapter({
      'stuck-cursor': _page([
        _reply(0, blockedUid: true),
      ], nextOffset: 'stuck-cursor'),
    });
    Request.dio.httpClientAdapter = adapter;
    final result = await ReplyGrpc.mainList(
      type: 1,
      oid: 1001,
      mode: Mode.MAIN_LIST_TIME,
      offset: 'stuck-cursor',
    );
    expect(
      adapter.requests.length,
      lessThanOrEqualTo(_maximumRequestsPerRefresh),
      reason:
          'A repeated cursor must not keep serially refetching the same '
          'fully hidden page until the fixture circuit breaker is reached.',
    );
    expect(result.isSuccess, isTrue);
    expect(result.data.replies, isEmpty);
    expect(result.data.paginationReply.nextOffset, 'stuck-cursor');
    expect(result.data.cursor.isEnd, isTrue);
  });
}
