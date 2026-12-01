import 'package:ex_piliplus/services/startup_recovery.dart';
import 'package:flutter/material.dart';

/// Uses system locale, font and a fixed theme even if normal app settings or
/// the usual localization/router initialization could not be loaded.
class StartupRecoveryPage extends StatelessWidget {
  const StartupRecoveryPage({required this.controller, super.key});
  final StartupRecoveryController controller;

  @override
  Widget build(BuildContext context) {
    final locale = WidgetsBinding.instance.platformDispatcher.locale;
    final chinese = locale.languageCode == 'zh';
    final traditional =
        locale.scriptCode == 'Hant' ||
        locale.countryCode == 'TW' ||
        locale.countryCode == 'HK';
    String text(String english, String simplified, String full) =>
        chinese ? (traditional ? full : simplified) : english;
    return StartupReady(
      controller: controller,
      recovery: true,
      child: MaterialApp(
        theme: ThemeData(fontFamily: ''),
        home: Scaffold(
          body: SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: ValueListenableBuilder<StartupRecoveryStatus>(
                    valueListenable: controller.status,
                    builder: (context, status, _) => Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          text('Safe startup', '安全启动', '安全啟動'),
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          status == StartupRecoveryStatus.recovering
                              ? text(
                                  'Preparing safe startup…',
                                  '正在准备安全启动…',
                                  '正在準備安全啟動…',
                                )
                              : status == StartupRecoveryStatus.unavailable
                              ? text(
                                  'Startup could not finish and recovery information could not be saved. Free some storage and try again.',
                                  '启动未完成，恢复记录暂时无法保存。请检查存储空间后重试。',
                                  '啟動未完成，恢復記錄暫時無法儲存。請檢查儲存空間後重試。',
                                )
                              : status == StartupRecoveryStatus.blocked
                              ? text(
                                  'Safe startup could not finish. Your saved account, downloads and history are retained. You can try again.',
                                  '安全启动仍未完成。账号、下载和历史已保留，可再次尝试。',
                                  '安全啟動仍未完成。帳號、下載和歷史已保留，可再次嘗試。',
                                )
                              : text(
                                  'Startup recovery is prepared. Reopen the app to use the last working startup settings, or safe defaults when no saved settings are available.',
                                  '启动恢复已准备好。重新打开应用后会使用上次可用的启动设置；首次恢复没有记录时使用安全默认设置。',
                                  '啟動恢復已準備好。重新開啟應用後會使用上次可用的啟動設定；首次恢復沒有記錄時使用安全預設設定。',
                                ),
                        ),
                        const SizedBox(height: 24),
                        FilledButton(
                          onPressed: status == StartupRecoveryStatus.recovering
                              ? null
                              : controller.retry,
                          child: Text(
                            text('Retry safe startup', '重试安全启动', '重試安全啟動'),
                          ),
                        ),
                        TextButton(
                          onPressed: status == StartupRecoveryStatus.recovering
                              ? null
                              : controller.close,
                          child: Text(text('Close app', '关闭应用', '關閉應用')),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Keep the old root mounted until writes are flushed and its process exits.
/// MainApp.dispose closes the shared Hive boxes and must not race recovery.
class StartupRecoveryHost extends StatelessWidget {
  const StartupRecoveryHost({
    required this.controller,
    required this.child,
    super.key,
  });
  final StartupRecoveryController controller;
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: controller.status,
    child: child,
    builder: (context, status, child) {
      final showRecovery =
          status == StartupRecoveryStatus.recovering ||
          status == StartupRecoveryStatus.reopen ||
          status == StartupRecoveryStatus.blocked ||
          status == StartupRecoveryStatus.unavailable;
      return Stack(
        alignment: Alignment.topLeft,
        fit: StackFit.expand,
        children: [
          Offstage(offstage: showRecovery, child: child),
          if (showRecovery) StartupRecoveryPage(controller: controller),
        ],
      );
    },
  );
}
