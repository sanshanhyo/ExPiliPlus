import 'dart:convert';

/// Builds one isolated challenge. JavaScript reports failures to the dialog so
/// an empty or crashed WebView can be replaced with recovery controls.
String buildGeetestHtml({
  required String gt,
  required String challenge,
  required bool linux,
}) {
  // Escape HTML delimiters as well as JavaScript quotes in server-supplied data.
  String jsString(String value) => jsonEncode(value).replaceAll('<', r'\u003c');
  final config = Uri.https('api.geetest.com', '/gettype.php', {
    'gt': gt,
    'callback': 'geetest_config',
    '_': DateTime.now().microsecondsSinceEpoch.toString(),
  }).toString();
  final bridge = linux
      ? "window.PiliPlus.postMessage(n+':'+JSON.stringify(o))"
      : 'window.flutter_inappwebview?.callHandler(n,o)';
  return '''<!DOCTYPE html><html><head>
<meta name="viewport" content="width=device-width">
</head><body><script>
var C, S, captcha, failed = false;
var messages = [];
function R(n, o) {
  if (${linux ? 'false' : '!window.flutter_inappwebview?.callHandler'}) {
    messages.push([n, o]);
    return;
  }
  $bridge;
}
window.addEventListener('flutterInAppWebViewPlatformReady', function() {
  var pending = messages;
  messages = [];
  pending.forEach(function(message) { R(message[0], message[1]); });
});
function E() {
  if (failed) return;
  failed = true;
  R('error', 'Verification failed to load');
}
window.onerror = E;
window.onunhandledrejection = E;
function T() {
  if (!C || !S || captcha || failed) return;
  try {
    captcha = Geetest(C);
    captcha.onSuccess(function() {
      if (!failed) R('success', captcha.getValidate());
    }).onError(E).onClose(function() {
      if (!failed) R('close', null);
    });
    captcha.onReady(function() {
      if (failed) return;
      R('ready', null);
      try { captcha.verify(); } catch (_) { E(); }
    });
  } catch (_) { E(); }
}
function geetest_config(d) {
  if (!d || d.status !== 'success' || !d.data) { E(); return; }
  C = Object.assign({
    gt: ${jsString(gt)}, challenge: ${jsString(challenge)},
    offline: false, new_captcha: true, product: 'bind',
    width: '100%', https: true, protocol: 'https://'
  }, d.data);
  T();
}
function G() { S = true; T(); }
</script>
<script src="https://static.geetest.com/static/js/fullpage.0.0.0.js" onload="G()" onerror="E()"></script>
<script src="${htmlEscape.convert(config)}" onerror="E()"></script>
</body></html>''';
}
