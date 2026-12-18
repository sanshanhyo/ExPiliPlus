import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations_en.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations_zh.dart';
import 'package:ex_piliplus/models/common/rcmd_source.dart';
import 'package:ex_piliplus/pages/rcmd/controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('desktop update labels localize counts and both Chinese scripts', () {
    final english = AppLocalizationsEn();
    final simplified = AppLocalizationsZh();
    final traditional = AppLocalizationsZhHant();
    expect(
      english.desktopDynamicsUpdatesCount(1),
      '1 new update · Jump to latest',
    );
    expect(
      english.desktopDynamicsUpdatesCount(3),
      '3 new updates · Jump to latest',
    );
    expect(simplified.desktopDynamicsUpdatesCount(3), '有 3 条新动态 · 回到最新');
    expect(traditional.desktopDynamicsUpdatesCount(3), '有 3 則新動態 · 回到最新');
    expect(traditional.desktopFollowingExpand, '展開關注清單');
    expect(traditional.desktopPlayerExitWide, '退出寬螢幕');
  });

  test(
    'a pending feed error follows the view locale without a widget context',
    () async {
      final english = AppLocalizationsEn();
      final traditional = AppLocalizationsZhHant();
      for (final message in [null, '', 'Server message']) {
        final controller = RcmdController(
          useDesktopFeed: true,
          source: RcmdSource.app,
          minUpFollowerCount: 0,
          fetchPage: (_, _) async => Error(message),
        )..enableSaveLastData = true;
        addTearDown(controller.onClose);
        expect(controller.desktopErrorText(english.desktopFeedFailed), isEmpty);
        await controller.onRefresh();
        for (final fallback in [
          english.desktopFeedFailed,
          traditional.desktopFeedFailed,
        ]) {
          expect(
            controller.desktopErrorText(fallback),
            message == null || message.isEmpty ? fallback : message,
          );
        }
      }
    },
  );
}
