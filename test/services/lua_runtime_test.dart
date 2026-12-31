import 'package:flutter_test/flutter_test.dart';
import 'package:yuri/services/lua/lua_runtime.dart';

void main() {
  group(
    'Lua helper',
    () {
      Future<Object?> run(String source) =>
          LuaRuntime.run(source, '', const {});
      final rejected = throwsA(isA<LuaRuntimeException>());

      test(
        'keeps text, numbers, booleans and dense arrays across the boundary',
        () async {
          const source = '''
      return {
        name = '播放时间', api = 1, hooks = {'card'},
        card = function(ctx)
          return {ctx.title, math.ceil(ctx.seconds / ctx.speed), ctx.enabled,
                  string.find(ctx.title, '教程', 1, true) ~= nil}
        end
      }
      ''';
          expect(await run(source), {
            'name': '播放时间',
            'api': 1,
            'hooks': ['card'],
          });
          expect(
            await LuaRuntime.run(source, 'card', {
              'title': 'Lua 教程',
              'seconds': 91,
              'speed': 1.5,
              'enabled': false,
            }),
            ['Lua 教程', 61, false, true],
          );
        },
      );

      test(
        'metadata validates declared handler names without invoking callbacks',
        () async {
          await expectLater(run("return {hooks={'missing'}}"), rejected);
          await expectLater(run("return {hooks={'page'},page=42}"), rejected);
          expect(
            await run("return {hooks={'page'},page=function() error() end}"),
            {
              'hooks': ['page'],
            },
          );
        },
      );

      test('opens only the host allowlist, with no compiled chunks', () async {
        expect(
          await run('''
        assert(not os and not io and not debug and not package and not require)
        assert(not load and not loadfile and not dofile and not string.dump)
        assert(not getmetatable and not setmetatable and not collectgarbage)
        assert(not coroutine and not print and not _G)
        return {unicode=utf8.len("你好"), number=math.floor(3.9)}
      '''),
          {'unicode': 2, 'number': 3},
        );
        await expectLater(run('\x1bLua'), rejected);
      });

      test(
        'bounds Lua memory, instructions and output, and recovers',
        () async {
          for (final source in [
            'while true do end',
            "return {x=string.rep('a', 5000000)}",
            "return {x=string.rep('b', 140000)}",
            'local t = {}; t.t = t; return t',
            'return {number = 0/0}',
            "return {text=string.char(255)}",
            'return {bad=',
          ]) {
            await expectLater(run(source), rejected);
          }
          expect(await run('return {ok=true}'), {'ok': true});
        },
      );

      test(
        'no state persists across calls, including simultaneous invocations',
        () async {
          const source = 'n=(n or 0)+1; return {n=n}';
          final values = await Future.wait(
            List.generate(8, (_) => run(source)),
          );
          expect(values, everyElement({'n': 1}));
          await expectLater(
            LuaRuntime.run(source, 'missing', const {}),
            rejected,
          );
        },
      );

      test('rejects oversized and non-JSON requests', () async {
        await expectLater(run('好' * 23000), rejected);
        await expectLater(
          LuaRuntime.run('return {}', '', {'x': 'a' * 530000}),
          rejected,
        );
        await expectLater(
          LuaRuntime.run('return {}', '', {'x': Object()}),
          rejected,
        );
      });
    },
    skip: LuaRuntime.supported ? false : 'Run tool/check_lua_macos.sh on macOS',
  );
}
