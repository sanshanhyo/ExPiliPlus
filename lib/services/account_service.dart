import 'dart:async';

import 'package:yuri/utils/accounts.dart';
import 'package:yuri/utils/storage_pref.dart';
import 'package:get/get.dart';

class AccountService extends GetxService {
  final RxString face = ''.obs;
  final RxBool isLogin = false.obs;

  @override
  void onInit() {
    super.onInit();
    _readCurrentProfile();
    Accounts.mainRevision.addListener(_readCurrentProfile);
  }

  void _readCurrentProfile() {
    final profile = Pref.userInfoCache;
    face.value = profile?.face ?? '';
    isLogin.value = profile != null;
  }

  @override
  void onClose() {
    Accounts.mainRevision.removeListener(_readCurrentProfile);
    super.onClose();
  }
}

mixin AccountMixin on GetLifeCycleBase {
  StreamSubscription<bool>? _listener;

  AccountService get accountService => Get.find<AccountService>();

  void onChangeAccount(bool isLogin);

  @override
  void onInit() {
    super.onInit();
    _listener = accountService.isLogin.listen(onChangeAccount);
  }

  @override
  void onClose() {
    _listener?.cancel();
    _listener = null;
    super.onClose();
  }
}
