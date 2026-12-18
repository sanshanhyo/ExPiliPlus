List<String> predictionRuleLines(String text) {
  final normalized = text
      .replaceAll('\r\n', '\n')
      .replaceAllMapped(
        RegExp(r'(结算规则|結算規則|参与规则|參與規則|规则说明|規則說明)[ \t]*'),
        (match) => '\n${match[1]}\n',
      )
      .replaceAllMapped(
        RegExp(r'(?<![\d.])([1-9]\d*[.、．])(?=\s|[^\d])[ \t]*'),
        (match) => '\n${match[1]} ',
      )
      .replaceAllMapped(
        RegExp(r'(注[：:]|註[：:]|备注[：:]|備註[：:])'),
        (match) => '\n${match[1]}',
      );
  return normalized
      .split('\n')
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty)
      .toList();
}
