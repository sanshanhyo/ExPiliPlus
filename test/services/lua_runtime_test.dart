import 'package:flutter_test/flutter_test.dart';
import 'package:yuri/services/lua/lua_contract.dart';
import 'package:yuri/services/lua/lua_resident_limits.dart';
import 'package:yuri/services/lua/lua_runtime.dart';

void main() {
  test('partial native upgrades never advertise resident support', () {
    const legacy = {'abi', 'alloc', 'free', 'run'};
    const methods = {
      ...legacy,
      'session_create',
      'session_run',
      'session_destroy',
    };
    final symbols = methods.map((name) => 'yuri_lua_$name').toSet();
    expect(supportsLuaBridge(symbols.contains), isTrue);
    expect(
      supportsLuaBridge(legacy.map((s) => 'yuri_lua_$s').toSet().contains),
      isFalse,
    );
    for (final name in symbols) {
      expect(
        supportsLuaBridge((symbol) => symbol != name),
        isFalse,
        reason: name,
      );
    }
  });

  if (const String.fromEnvironment('YURI_LUA_TEST_LIBRARY').isNotEmpty ||
      const String.fromEnvironment('YURI_LUA_TEST_HELPER').isNotEmpty) {
    test('the explicitly requested Lua backend is available', () {
      expect(LuaRuntime.supported, isTrue);
    });
  }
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

      test(
        'all declared hooks preserve nested JSON and 64-bit values',
        () async {
          final hooks = luaHookPermissions.keys;
          final names = hooks.map((h) => "'$h'").join(',');
          final actions = hooks
              .map((h) => '$h=function(ctx) return ctx end')
              .join(',');
          final source = 'return {hooks={$names},$actions}';
          expect(await run(source), {'hooks': hooks.toList()});
          const ctx = <String, Object?>{
            'state': {'text': '山海\u0000🌅', 'value': 9007199254740993},
            'values': [
              -12345678912345,
              12.5,
              true,
              false,
              {'text': '夜'},
            ],
            'options': <String, Object?>{},
          };
          for (final hook in hooks) {
            expect(await LuaRuntime.run(source, hook, ctx), ctx, reason: hook);
          }
        },
      );

      test(
        'warm callbacks are ordered and scoped to a single session',
        () async {
          const code = '''
            local n=0
            return { read=function(ctx) n=n+1; return {n,ctx.text} end }
        ''';
          final a = LuaResident(code);
          final b = LuaResident(code);
          addTearDown(a.dispose);
          addTearDown(b.dispose);
          const text = '一\n二\r三\u0000';
          final rows = await Future.wait([
            for (var i = 0; i < 4; i++) a.run('read', {'text': text}),
          ]);
          expect(rows, [
            for (var i = 1; i <= 4; i++) [i, text],
          ]);
          expect(await b.run('read', {'text': text}), [1, text]);
          expect(await LuaRuntime.run(code, 'read', {'text': text}), [1, text]);
          a.dispose();
          await expectLater(a.run('read', {}), rejected);
        },
      );

      test('VM eviction starts clean and never shares state', () async {
        final slots = [
          for (int i = 0; i <= luaLimits['residentVMs']!; i++)
            LuaResident('local n=0; return {f=function() n=n+1; return n end}'),
        ];
        for (final vm in slots) {
          addTearDown(vm.dispose);
          expect(await vm.run('f', {}), 1);
        }
        expect(slots.first.isWarm, isFalse);
        expect(await slots.last.run('f', {}), 2);
        expect(await slots.first.run('f', {}), 1);
      });

      test(
        'resident workers enforce budgets each call and reset after a fault',
        () async {
          final vm = LuaResident('''
          local n=0
          return {read=function(ctx)
            if ctx.oom then return string.rep('a',5000000) end
            if ctx.spin then while true do end end
            if ctx.oversize then return string.rep('a',140000) end
            if ctx.bad then error('rejected') end
            n=n+1;return n
          end}
        ''');
          addTearDown(vm.dispose);
          for (final condition in ['oom', 'spin', 'oversize', 'bad']) {
            expect(await vm.run('read', {}), 1);
            await expectLater(vm.run('read', {condition: true}), rejected);
            expect(vm.isWarm, isFalse);
          }
          expect(await vm.run('read', {}), 1);
        },
      );

      test(
        'queued or in-flight work cannot restart a disposed session',
        () async {
          final vm = LuaResident('return {f=function() return true end}');
          final calls = [for (var i = 0; i < 3; i++) vm.run('f', {})];
          vm.dispose();
          await Future.wait([
            for (final call in calls) expectLater(call, rejected),
          ]);
          expect(vm.isWarm, isFalse);
        },
      );

      test('bounds time in native library routines and recovers', () async {
        await expectLater(
          run('table.move({}, 1, 10000000000, 1); return {}'),
          rejected,
        );
        await expectLater(
          run("return {v=string.match(string.rep('a', 2048), 'a*a*a*a*a*b')}"),
          rejected,
        );
        expect(await run("return {ok=string.match('a1b', '%d')}"), {'ok': '1'});
      });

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
