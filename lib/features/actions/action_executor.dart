import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/utils/app_logger.dart';
import '../../routes/router.dart';
import '../../state/payment_store.dart';
import '../../state/school_store.dart';
import '../../state/user_store.dart';
import 'action_settings.dart';
import 'app_action.dart';
import 'school_actions.dart';

final actionsProvider = Provider<Map<String, AppAction>>((ref) {
  final school = ref.watch(schoolStoreProvider).school;
  final code = school?.code ?? '';
  final links =
      ref.watch(schoolLinksProvider).asData?.value ?? cachedSchoolLinks(code);
  return {
    for (final action in builtInActions)
      if (action.supported(school)) action.id: action,
    for (final action in schoolActions(code, links)) action.id: action,
  };
});

enum ActionResult { opened, cancelled, denied, unavailable, failed }

final actionExecutorProvider = Provider(ActionExecutor.new);

class ActionExecutor {
  ActionExecutor(this.ref);
  final Ref ref;
  bool _loggingIn = false;

  Future<ActionResult> run(String id, ActionSource source) async {
    if (_loggingIn) return ActionResult.cancelled;
    try {
      final router = ref.read(appRouterProvider);
      final settings = ref.read(actionSettingsProvider);
      final external = source == ActionSource.external;
      if (id.startsWith('tool.') &&
          !ref.read(actionsProvider).containsKey(id)) {
        await ref.read(schoolLinksProvider.future);
      }
      final requested = ref.read(actionsProvider)[id];
      if (requested == null) return ActionResult.unavailable;
      final verifyAfterLogin =
          requested.access == ActionAccess.sensitive &&
          settings.account == null;
      if (external &&
          (!settings.external ||
              (!verifyAfterLogin && !settings.granted(requested)))) {
        return ActionResult.denied;
      }
      if (requested.login && !ref.read(userStoreProvider).isLogin) {
        _loggingIn = true;
        try {
          if (await router.push<bool>(AppRoutes.login) != true) {
            return ActionResult.cancelled;
          }
        } finally {
          _loggingIn = false;
        }
      }
      final action = ref.read(actionsProvider)[id];
      if (action == null ||
          (action.login && !ref.read(userStoreProvider).isLogin)) {
        return ActionResult.unavailable;
      }
      if (external && !ref.read(actionSettingsProvider).allows(action)) {
        return ActionResult.denied;
      }
      if (action.target != null) {
        return await launchUrl(
              action.target!,
              mode: LaunchMode.externalApplication,
            )
            ? ActionResult.opened
            : ActionResult.failed;
      }
      final tileQr =
          source == ActionSource.home &&
          id == 'payment' &&
          ref.read(paymentStoreProvider).openQrCodeFromTile;
      final route = tileQr
          ? '${AppRoutes.paymentQrCode}?from=tile'
          : action.route!;
      if (source == ActionSource.launcher) {
        router.go(AppRoutes.home);
      }
      await router.push<void>(route);
      return ActionResult.opened;
    } catch (error, stack) {
      AppLogger.error('快捷功能执行失败', error: error, stackTrace: stack);
      return ActionResult.failed;
    }
  }
}
