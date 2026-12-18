import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:ex_piliplus/http/api.dart';
import 'package:ex_piliplus/http/init.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models/model_video.dart';
import 'package:ex_piliplus/pages/rcmd/widgets/desktop_video_preview.dart';
import 'package:ex_piliplus/utils/accounts/account.dart';
import 'package:ex_piliplus/utils/accounts/account_manager/account_mgr.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _Video extends BaseVideoItemModel {
  _Video(int? page) {
    bvid = 'BV17x411w7KC';
    cid = page;
    duration = 120;
  }
}

class _PendingRequests implements HttpClientAdapter {
  final started = <String>[];
  final cancelled = <String>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    started.add(options.path);
    await cancelFuture!;
    cancelled.add(options.path);
    throw options.cancelToken!.cancelError!;
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final adapter = _PendingRequests();
  setUpAll(() async {
    GStorage.setting = await Hive.openBox(
      'preview-settings',
      bytes: Uint8List(0),
    );
    Request();
    Request.dio
      ..httpClientAdapter = adapter
      ..options.extra['account'] = const NoAccount()
      ..interceptors.clear()
      ..interceptors.add(AccountManager());
  });
  tearDownAll(() async {
    Request.dio.close(force: true);
    await GStorage.setting.close();
  });

  testWidgets(
    'disposing previews and cancelling POSTs stay silent, but timeouts still notify',
    (tester) async {
      final preview = ValueNotifier<_Video?>(null);
      addTearDown(preview.dispose);
      await tester.pumpWidget(
        GetMaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: FlutterSmartDialog.init(),
          home: Scaffold(
            body: ValueListenableBuilder<_Video?>(
              valueListenable: preview,
              builder: (_, video, _) => video == null
                  ? const SizedBox.shrink()
                  : DesktopVideoPreview(videoItem: video, fraction: 0.4),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Both the optional CID lookup and the thumbnail lookup use CancelToken.
      for (final (cid, endpoint) in [(null, Api.ab2c), (123, Api.videoshot)]) {
        preview.value = _Video(cid);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 20));
        expect(adapter.started, contains(endpoint));
        preview.value = null;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(adapter.cancelled, contains(endpoint));
        expect(find.textContaining(endpoint), findsNothing);
      }

      final token = CancelToken();
      final post = Request().post('/test-cancel', cancelToken: token);
      await tester.pump(const Duration(milliseconds: 20));
      expect(adapter.started, contains('/test-cancel'));
      token.cancel();
      await tester.pump(const Duration(milliseconds: 300));
      final response = await post;
      expect(response.statusCode, -1);
      expect(response.data['message'], 'Request cancelled');
      expect(find.textContaining('Request cancelled'), findsNothing);

      AccountManager.toast(
        DioException(
          requestOptions: RequestOptions(path: Api.videoshot),
          type: DioExceptionType.receiveTimeout,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('Response timed out'), findsOneWidget);
      final dismiss = SmartDialog.dismiss(status: SmartStatus.allToast);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      await dismiss;
    },
  );
}
