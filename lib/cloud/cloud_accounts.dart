import 'package:shared_preferences/shared_preferences.dart';

import 'account_session.dart';
import 'cloud_sync.dart';
import '../local_store.dart';

/// 全局装配：云账号会话 + 云同步控制器。
///
/// 在 App 初始化、本地存储打开后调用 [init]；各页面通过 [instance] 访问。
class CloudAccounts {
  CloudAccounts._();

  static final CloudAccounts instance = CloudAccounts._();

  CloudAccountSession? session;
  CloudSyncController? sync;

  bool get initialized => session != null;

  void init(SharedPreferences prefs, LocalStore store) {
    session ??= CloudAccountSession(prefs)..restoreSession();
    sync ??= CloudSyncController(store, session!);
  }

  void dispose() {
    sync?.dispose();
    sync = null;
    session = null;
  }
}
