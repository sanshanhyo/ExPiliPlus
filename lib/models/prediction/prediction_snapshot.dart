import 'dart:convert';

class PredictionSnapshot {
  const PredictionSnapshot({
    required this.title,
    required this.items,
    this.hasMore = true,
  });

  final String title;
  final List<PredictionItem> items;
  final bool hasMore;

  PredictionSnapshot merge(PredictionSnapshot next) {
    final merged = <String, PredictionItem>{};
    for (final item in [...items, ...next.items]) {
      merged[item.identity] = item;
    }
    return PredictionSnapshot(
      title: next.title.isEmpty ? title : next.title,
      items: merged.values.toList(),
      hasMore: next.hasMore,
    );
  }

  static PredictionSnapshot? fromPageResult(Object? value) {
    if (value is String) {
      try {
        value = jsonDecode(value);
      } on FormatException {
        return null;
      }
    }
    if (value is! Map || value['items'] is! List) return null;
    final items = <PredictionItem>[];
    for (final item in value['items'] as List) {
      if (item is! Map) continue;
      final title = item['title'];
      final status = item['status'];
      final metadata = item['metadata'];
      if (title is! String ||
          title.isEmpty ||
          status is! String ||
          metadata is! String ||
          item['options'] is! List) {
        continue;
      }
      final options = <PredictionOption>[];
      for (final option in item['options'] as List) {
        if (option is! Map || option['label'] is! String) continue;
        final percent = double.tryParse(
          '${option['percent']}'.replaceAll('%', '').trim(),
        );
        if (percent == null ||
            !percent.isFinite ||
            percent < 0 ||
            percent > 100) {
          continue;
        }
        options.add(
          PredictionOption(
            label: option['label'] as String,
            percent: percent,
            isCorrect: option['isCorrect'] == true,
          ),
        );
      }
      if (options.isEmpty) continue;
      items.add(
        PredictionItem(
          title: title,
          status: status,
          metadata: metadata,
          options: options,
          hasMoreOptions: item['hasMoreOptions'] == true,
        ),
      );
    }
    if (items.isEmpty) return null;
    return PredictionSnapshot(
      title: value['title'] is String ? value['title'] as String : '',
      items: {for (final item in items) item.identity: item}.values.toList(),
      hasMore: value['hasMore'] != false,
    );
  }
}

class PredictionItem {
  const PredictionItem({
    required this.title,
    required this.status,
    required this.metadata,
    required this.options,
    this.hasMoreOptions = false,
  });
  final String title;
  final String status;
  final String metadata;
  final List<PredictionOption> options;
  final bool hasMoreOptions;
  String get identity => jsonEncode([
    title,
    options.map((option) => option.label).toList()..sort(),
  ]);
}

class PredictionOption {
  const PredictionOption({
    required this.label,
    required this.percent,
    this.isCorrect = false,
  });
  final String label;
  final double percent;
  final bool isCorrect;
}
