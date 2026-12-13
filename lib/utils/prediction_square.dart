import 'dart:convert';

abstract final class PredictionSquare {
  static const activityPath = '/blackboard/era/FrfMUTqjlci54bkq.html';

  static const url = 'https://www.bilibili.com$activityPath';

  static bool isOfficialUrl(Uri uri) =>
      (uri.scheme == 'https' || uri.scheme == 'http') &&
      const {
        'www.bilibili.com',
        'm.bilibili.com',
        'bilibili.com',
      }.contains(uri.host) &&
      uri.path == activityPath;

  static Map<String, String> webviewParameters([
    Uri? uri,
    String? question,
    int? loadedCount,
  ]) => {
    'url': uri?.toString() ?? url,
    if (question != null && question.isNotEmpty) 'predictionQuestion': question,
    if (loadedCount != null && loadedCount > 0)
      'predictionLoadedCount': loadedCount.toString(),
  };

  /// Opens the same title control a user clicks on the official list.
  static String openQuestionScript(
    String question, {
    bool loadMore = false,
    int? previousScrollCount,
  }) =>
      '''
(() => {
  const title = ${jsonEncode(question)};
  const titles = Array.from(document.querySelectorAll('.ps-card__title, .td-card__title'));
  const matches = titles
    .filter(el => el.textContent.trim() === title && el.getClientRects().length > 0);
  if (matches.length > 1) return 'ambiguous';
  if (matches.length === 0) {
    if (document.querySelector('.ps-loadmore--end')) return 'end';
    if (!$loadMore || titles.length === 0 || titles.length === ${previousScrollCount ?? -1}) return 'pending';
    let container = document.querySelector('.ps');
    if (!container) {
      container = titles[titles.length - 1].parentElement;
      while (container) {
        const overflow = getComputedStyle(container).overflowY;
        if ((overflow === 'auto' || overflow === 'scroll') && container.scrollHeight > container.clientHeight) break;
        container = container.parentElement;
      }
    }
    if (!container) return 'pending';
    container.scrollTo(0, container.scrollHeight);
    return 'scrolled:' + titles.length;
  }
  matches[0].scrollIntoView({block: 'center'});
  matches[0].click();
  return 'opened';
})()
''';
}
