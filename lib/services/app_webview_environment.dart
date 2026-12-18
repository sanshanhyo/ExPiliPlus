import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:path/path.dart' as path;

/// All Windows web views and cookie stores must use the same environment.
abstract final class AppWebViewEnvironment {
  static WebViewEnvironment? _current;
  static WebViewEnvironment? get current => _current;

  static Future<void> initialize(String supportPath) async {
    if (await WebViewEnvironment.getAvailableVersion() != null) {
      _current = await WebViewEnvironment.create(
        settings: WebViewEnvironmentSettings(
          userDataFolder: path.join(supportPath, 'flutter_inappwebview'),
        ),
      );
    }
  }
}
