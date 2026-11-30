import 'dart:convert';
import 'dart:io';

import 'package:ex_piliplus/pages/login/geetest/geetest_html.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('generated captcha script reports failures and a valid challenge', () {
    final html = buildGeetestHtml(
      gt: 'gt"</script>',
      challenge: 'challenge',
      linux: false,
    );
    final script = RegExp(r'<script>([\s\S]*?)</script>')
        .firstMatch(html)!
        .group(1)!;
    // Run the actual generated script with an SDK double, without network or
    // account requests. Node is also used by the repository tooling.
    final program =
        '''
const vm = require('node:vm');
const assert = require('node:assert/strict');
const script = ${jsonEncode(script)};
function create(throws = false, bridgeReady = true) {
  const messages = [];
  const callbacks = {};
  const captcha = {
    onSuccess(f) { callbacks.success = f; return this; },
    onError(f) { callbacks.error = f; return this; },
    onClose(f) { callbacks.close = f; return this; },
    onReady(f) { callbacks.ready = f; return this; },
    verify() {},
    getValidate() { return { geetest_validate: 'validated' }; }
  };
  const context = {
    window: { addEventListener(name, callback) { callbacks[name] = callback; }, flutter_inappwebview: {
      callHandler: (name, data) => messages.push([name, data])
    } },
    Geetest(config) {
      if (throws) throw Error('SDK failure');
      assert.equal(config.gt, 'gt"</script>');
      return captcha;
    }
  };
  if (!bridgeReady) delete context.window.flutter_inappwebview;
  vm.createContext(context);
  vm.runInContext(script, context);
  return { context, messages, callbacks };
}
function load(s) {
  s.context.geetest_config({status:'success', data:{type:'fullpage'}});
  s.context.G();
}
let s = create();
s.context.geetest_config({status:'error'});
assert.equal(s.messages[0][0], 'error');
s = create(true);
load(s);
assert.equal(s.messages[0][0], 'error');
s = create();
load(s);
s.callbacks.error();
s.callbacks.success();
assert.deepEqual(s.messages.map(m => m[0]), ['error']);
s = create();
s.context.window.onerror();
s.context.window.onunhandledrejection();
assert.deepEqual(s.messages.map(m => m[0]), ['error']);
s = create();
load(s);
s.callbacks.ready();
s.callbacks.success();
assert.deepEqual(s.messages.map(m => m[0]), ['ready', 'success']);
assert.equal(s.messages[1][1].geetest_validate, 'validated');
s = create(false, false);
s.context.geetest_config({status:'error'});
assert.equal(s.messages.length, 0);
s.context.window.flutter_inappwebview = {
  callHandler: (name, data) => s.messages.push([name, data])
};
s.callbacks.flutterInAppWebViewPlatformReady();
assert.deepEqual(s.messages.map(m => m[0]), ['error']);
''';
    final result = Process.runSync('node', ['-e', program]);
    expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
  });

  test(
    'Linux bridge reports error and successful validation as JSON messages',
    () {
      final html = buildGeetestHtml(
        gt: 'gt',
        challenge: 'challenge',
        linux: true,
      );
      final script = RegExp(r'<script>([\s\S]*?)</script>')
          .firstMatch(html)!
          .group(1)!;
      final result = Process.runSync('node', [
        '-e',
        '''
const vm = require('node:vm');
const assert = require('node:assert/strict');
const messages = [];
let success, ready;
const captcha = {
  onSuccess(f) { success = f; return this; },
  onError() { return this; },
  onClose() { return this; },
  onReady(f) { ready = f; return this; },
  verify() {},
  getValidate() { return { geetest_validate: 'validated' }; }
};
const context = {
  window: { addEventListener() {}, PiliPlus: {
    postMessage: (message) => messages.push(message)
  } },
  Geetest() { return captcha; }
};
vm.createContext(context);
vm.runInContext(${jsonEncode(script)}, context);
context.geetest_config({status:'success', data:{}});
context.G();
ready();
success();
assert.equal(messages[0], 'ready:null');
assert.deepEqual(JSON.parse(messages[1].slice('success:'.length)), {
  geetest_validate: 'validated'
});
context.window.onerror();
assert.equal(messages[2].slice(0, 6), 'error:');
''',
      ]);
      expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
    },
  );
}
