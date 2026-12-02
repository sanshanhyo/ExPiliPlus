import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:ex_piliplus/http/init.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models_new/fav/fav_detail/media.dart';
import 'package:ex_piliplus/pages/fav_detail/controller.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final responses = <String, Completer<void>>{};

  setUpAll(() async {
    GStorage.setting = await Hive.openBox('setting', bytes: Uint8List(0));
    GStorage.video = await Hive.openBox('video', bytes: Uint8List(0));
    Request();
    Request.dio.interceptors.clear();
    Request.dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          await responses[options.data['resources']]!.future;
          handler.resolve(
            Response(data: {'code': 0}, requestOptions: options),
          );
        },
      ),
    );
  });
  tearDownAll(Hive.close);

  test('parallel removals locate current favorites by identity', () async {
    final items = [
      FavDetailItemModel(id: 1, type: 2),
      FavDetailItemModel(id: 2, type: 2),
      FavDetailItemModel(id: 3, type: 2),
    ];
    final controller = FavDetailController()
      ..mediaId = 9
      ..loadingState.value = Success(items);
    controller.folderInfo.value.mediaCount = 3;
    responses['1:2'] = Completer();
    responses['3:2'] = Completer();
    final removeFirst = controller.onCancelFav(0, 1, 2);
    final removeLast = controller.onCancelFav(2, 3, 2);
    responses['1:2']!.complete();
    await removeFirst;
    responses['3:2']!.complete();
    await removeLast;
    expect(items.map((item) => item.id), [2]);
    expect(controller.folderInfo.value.mediaCount, 1);
    controller.onDelete();
  });
}
