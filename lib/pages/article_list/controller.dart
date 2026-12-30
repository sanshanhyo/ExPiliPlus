import 'package:yuri/http/dynamics.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/models/model_owner.dart';
import 'package:yuri/models_new/article/article_list/article.dart';
import 'package:yuri/models_new/article/article_list/data.dart';
import 'package:yuri/models_new/article/article_list/list.dart';
import 'package:yuri/pages/common/common_list_controller.dart';
import 'package:get/get.dart';

class ArticleListController
    extends CommonListController<ArticleListData, ArticleListItemModel> {
  final id = Get.parameters['id']!;

  @override
  void onInit() {
    super.onInit();
    queryData();
  }

  final list = Rxn<ArticleListInfo>();
  Owner? author;

  @override
  List<ArticleListItemModel>? getDataList(ArticleListData response) {
    list.value = response.list;
    author = response.author;
    return response.articles;
  }

  @override
  Future<LoadingState<ArticleListData>> customGetData() =>
      DynamicsHttp.articleList(id: id);
}
