import 'package:ex_piliplus/models/common/search/search_type.dart';
import 'package:ex_piliplus/pages/search_panel/all/view.dart';
import 'package:ex_piliplus/pages/search_panel/article/view.dart';
import 'package:ex_piliplus/pages/search_panel/live/view.dart';
import 'package:ex_piliplus/pages/search_panel/pgc/view.dart';
import 'package:ex_piliplus/pages/search_panel/user/view.dart';
import 'package:ex_piliplus/pages/search_panel/video/view.dart';
import 'package:flutter/widgets.dart' show Widget;

typedef SearchResultPanelBuilder = Widget Function(
  SearchType category,
  String keyword,
  String tag, {
  required bool desktop,
});

Widget buildSearchResultPanel(
  SearchType category,
  String keyword,
  String tag, {
  required bool desktop,
}) => switch (category) {
  .all => SearchAllPanel(
    keyword: keyword,
    searchType: category,
    tag: tag,
    desktop: desktop,
  ),
  .video => SearchVideoPanel(
    keyword: keyword,
    searchType: category,
    tag: tag,
    desktop: desktop,
  ),
  .media_bangumi || .media_ft => SearchPgcPanel(
    keyword: keyword,
    searchType: category,
    tag: tag,
  ),
  .live_room => SearchLivePanel(
    keyword: keyword,
    searchType: category,
    tag: tag,
  ),
  .bili_user => SearchUserPanel(
    keyword: keyword,
    searchType: category,
    tag: tag,
  ),
  .article => SearchArticlePanel(
    keyword: keyword,
    searchType: category,
    tag: tag,
  ),
};
