import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/extensions/localization_extensions.dart';
import '../../core/utils/app_logger.dart';
import 'action_channel.dart';
import 'action_executor.dart';
import 'action_settings.dart';
import 'app_action.dart';

class ActionHost extends ConsumerStatefulWidget {
  const ActionHost({required this.child, super.key});
  final Widget child;
  @override
  ConsumerState<ActionHost> createState() => _ActionHostState();
}

class _ActionHostState extends ConsumerState<ActionHost> {
  static const channel = ActionChannel.channel;
  final active = <String>{};
  @override
  void initState() {
    super.initState();
    channel.setMethodCallHandler((call) async {
      if (call.method == 'open') unawaited(open(call.arguments));
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      try {
        await open(await channel.invokeMethod('ready'));
      } on PlatformException catch (error) {
        AppLogger.warning('快捷入口初始化失败: $error');
      }
    });
  }

  Future<void> open(dynamic request) async {
    if (!mounted || request is! Map || request['id'] is! String) return;
    final String id = request['id'];
    if (!active.add(id)) return;
    final source = switch (request['source']) {
      'launcher' => ActionSource.launcher,
      'control' => ActionSource.control,
      _ => ActionSource.external,
    };
    final result = await ref.read(actionExecutorProvider).run(id, source);
    active.remove(id);
    if (!mounted) return;
    if (active.isEmpty &&
        (source == ActionSource.external || source == ActionSource.control) &&
        (result == ActionResult.opened || result == ActionResult.cancelled)) {
      await channel.invokeMethod<bool>('background');
      return;
    }
    if (result != ActionResult.opened && result != ActionResult.cancelled) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.l10n.actionUnavailable)));
    }
  }

  @override
  void dispose() {
    channel.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final actions = ref.watch(actionsProvider);
    final settings = ref.watch(actionSettingsProvider);
    final text = context.l10n;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      try {
        await channel.invokeMethod('sync', {
          'slots': [
            for (final id in settings.slots)
              if (actions.containsKey(id))
                {'id': id, 'title': actions[id]!.title(text)}
              else
                <String, String>{},
          ],
          'choices': {
            for (final action in actions.values)
              if (settings.allows(action)) action.id: action.title(text),
          },
          'menu': {
            for (final id in settings.menu)
              if (actions.containsKey(id)) id: actions[id]!.title(text),
          },
        });
      } on PlatformException catch (error) {
        AppLogger.warning('同步快捷入口失败: $error');
      }
    });
    return widget.child;
  }
}
