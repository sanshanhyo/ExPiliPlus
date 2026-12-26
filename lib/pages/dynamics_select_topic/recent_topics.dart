import 'package:ex_piliplus/models_new/dynamic/dyn_topic_top/topic_item.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';

abstract final class RecentTopics {
  static String key(int mid) => 'composerTopics:$mid';
  static bool get enabled =>
      Accounts.main.isLogin &&
      Accounts.anonymousSearchAccount == null &&
      Pref.recordSearchHistory;

  static List<TopicItem> decode(Object? data) {
    final result = <TopicItem>[];
    final seen = <int>{};
    if (data is List) {
      for (final entry in data) {
        if (entry case {'id': final int id, 'name': final String name}) {
          if (id <= 0 || name.trim().isEmpty || !seen.add(id)) continue;
          result.add(TopicItem.fromJson({'id': id, 'name': name}));
          if (result.length == 8) break;
        }
      }
    }
    return result;
  }

  static List<TopicItem> read() => enabled
      ? decode(GStorage.historyWord.get(key(Accounts.main.mid)))
      : const [];

  static Future<void> remember(TopicItem item) async {
    if (!enabled) return;
    final items = [item, ...read().where((e) => e.id != item.id)];
    await GStorage.historyWord.put(key(Accounts.main.mid), [
      for (final topic in items.take(8)) {'id': topic.id, 'name': topic.name},
    ]);
  }

  static Future<void> clear() async {
    if (enabled) await GStorage.historyWord.delete(key(Accounts.main.mid));
  }
}
