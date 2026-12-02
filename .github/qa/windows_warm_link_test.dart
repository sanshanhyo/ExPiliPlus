import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ex_piliplus/utils/app_scheme.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'released secondary process forwards warm video URI through production routing',
    (tester) async {
      const executable = String.fromEnvironment('WARM_LINK_EXE');
      expect(executable, isNotEmpty);
      expect(File(executable).existsSync(), isTrue);
      GStorage.setting = await Hive.openBox<dynamic>(
        'warm-link-qa',
        bytes: Uint8List(0),
      );
      Map<dynamic, dynamic>? routedArguments;
      await tester.pumpWidget(
        GetMaterialApp(
          initialRoute: '/',
          getPages: [
            GetPage(
              name: '/',
              page: () => const Scaffold(body: Text('WARM_LINK_READY')),
            ),
            GetPage(
              name: '/videoV',
              page: () {
                routedArguments = Map<dynamic, dynamic>.from(
                  Get.arguments as Map,
                );
                return const Scaffold(body: Text('WARM_LINK_RECEIVED'));
              },
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      PiliScheme.init();
      const link = 'bilibili://video/170001?cid=279786&t=12';
      int? secondaryExit;
      await tester.runAsync(() async {
        final child = await Process.start(executable, [
          link,
        ], workingDirectory: File(executable).parent.path);
        secondaryExit = await child.exitCode.timeout(
          const Duration(seconds: 15),
        );
      });
      // Native runner exits before Dart startup once the first window is found.
      expect(secondaryExit, 1);
      for (var i = 0; i < 50 && routedArguments == null; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pumpAndSettle();
      expect(Get.currentRoute, '/videoV');
      expect(find.text('WARM_LINK_RECEIVED'), findsOneWidget);
      expect(routedArguments?['aid'], 170001);
      expect(routedArguments?['cid'], 279786);
      expect(routedArguments?['progress'], 12000);
      debugPrint(
        'WARM_LINK_PASS ${jsonEncode({'sourceCommit': '584f012c6c4b92912da47a0a98022dfddbaf0047', 'uri': link, 'secondaryExit': secondaryExit, 'route': Get.currentRoute, 'aid': routedArguments?['aid'], 'cid': routedArguments?['cid'], 'progress': routedArguments?['progress']})}',
      );
      await PiliScheme.listener?.cancel();
      await tester.pumpWidget(const SizedBox.shrink());
      await GStorage.setting.close();
      Get.reset();
    },
  );
}
