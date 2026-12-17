import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ios_club_app/core/models/tile_configuration.dart';
import 'package:ios_club_app/core/utils/platform_utils.dart';
import 'package:ios_club_app/features/system/tile_service.dart';
import 'package:ios_club_app/state/app_states.dart';

import '../features/actions/action_executor.dart';
import '../features/actions/action_settings.dart';
import '../features/actions/app_action.dart';
import '../features/education/models/login_mode.dart';
import '../features/education/services/login_mode_service.dart';

typedef TileConfigurationReader = Future<TileConfigurationList> Function();
typedef TileConfigurationWriter =
    Future<void> Function(TileConfigurationList config);
typedef AvailableTilesReader = List<String> Function();

final tileConfigurationReaderProvider = Provider<TileConfigurationReader>((
  ref,
) {
  return TileService.getTileConfigurations;
});

final tileConfigurationWriterProvider = Provider<TileConfigurationWriter>((
  ref,
) {
  return TileService.saveTileConfigurations;
});

final availableTilesReaderProvider = Provider<AvailableTilesReader>((ref) {
  return TileService.getAvailableTiles;
});

final tileEditControllerProvider =
    NotifierProvider<TileEditNotifier, TileEditState>(TileEditNotifier.new);

class TileEditNotifier extends Notifier<TileEditState> {
  Timer? _inactivityTimer;
  static const Duration _inactivityDuration = Duration(seconds: 30);

  TileConfigurationReader get _readConfigurations =>
      ref.read(tileConfigurationReaderProvider);
  TileConfigurationWriter get _saveConfigurations =>
      ref.read(tileConfigurationWriterProvider);
  AvailableTilesReader get _readAvailableTiles =>
      ref.read(availableTilesReaderProvider);

  @override
  TileEditState build() {
    ref.onDispose(_cancelInactivityTimer);
    ref.listen(actionsProvider, (_, actions) {
      if (!state.isLoading && !state.isEditMode) _applyDefaults(actions);
    });
    Future<void>.microtask(_loadConfiguration);
    return TileEditState(config: TileConfigurationList.defaultConfig());
  }

  void _applyDefaults(Map<String, AppAction> actions) {
    final tiles = state.config.configurations;
    if (tiles.length != 3 || !actions.containsKey('payment.qrcode')) return;
    final defaults = TileConfigurationList.defaultConfig().configurations;
    if (!defaults.every(tiles.contains)) return;
    final settings = ref.read(actionSettingsProvider);
    if (settings.school != 'XAUAT') return;
    for (final id in ['payment', 'electricity', 'bus']) {
      final action = actions[id];
      if (action == null || settings.size(action) != ActionSize.square) return;
    }
    final tools = actions.values.where((item) => item.preferBrowser);
    final library = tools
        .where((item) => item.target?.origin == 'https://libspace.xauat.edu.cn')
        .firstOrNull;
    if (library == null) return;
    final graduate = LoginModeService.current == LoginMode.graduate;
    final host = graduate ? 'gmis.xauat.edu.cn' : 'swjw.xauat.edu.cn';
    final academic = tools
        .where((item) => item.target?.origin == 'https://$host')
        .firstOrNull;
    if (academic == null) return;
    state = state.copyWith(
      config: state.config.copyWith(
        configurations: [
          ...tiles,
          TileConfiguration(id: library.id, order: 3, isVisible: true),
          TileConfiguration(id: academic.id, order: 4, isVisible: true),
          const TileConfiguration(
            id: 'payment.qrcode',
            order: 5,
            isVisible: true,
          ),
        ],
      ),
    );
  }

  bool get isEditMode => state.isEditMode;
  TileConfigurationList get config => state.config;
  bool get isLoading => state.isLoading;

  Future<void> _loadConfiguration() async {
    try {
      state = state.copyWith(isLoading: true);
      var loadedConfig = await _readConfigurations();

      final availableTiles = _readAvailableTiles();
      final existingIds = loadedConfig.configurations.map((t) => t.id).toSet();

      var hasChanges = false;
      final newConfigs = List<TileConfiguration>.from(
        loadedConfig.configurations,
      );

      for (final id in availableTiles) {
        if (!existingIds.contains(id)) {
          newConfigs.add(
            TileConfiguration(
              id: id,
              order: newConfigs.length,
              isVisible: false,
            ),
          );
          hasChanges = true;
        }
      }

      if (hasChanges) {
        loadedConfig = loadedConfig.copyWith(configurations: newConfigs);
        await _saveConfigurations(loadedConfig);
      }

      state = state.copyWith(config: loadedConfig);
      _applyDefaults(ref.read(actionsProvider));
    } catch (_) {
      state = state.copyWith(config: TileConfigurationList.defaultConfig());
    } finally {
      state = state.copyWith(isLoading: false);
    }
  }

  Future<void> toggleEditMode() async {
    if (state.isEditMode) {
      await _saveConfiguration();
      state = state.copyWith(isEditMode: false);
      _cancelInactivityTimer();
    } else {
      state = state.copyWith(isEditMode: true);

      if (PlatformUtils.isIOS || PlatformUtils.isAndroid) {
        await HapticFeedback.mediumImpact();
      }

      _resetInactivityTimer();
    }
  }

  Future<void> reorderTile(String tileId, int oldIndex, int newIndex) async {
    try {
      state = state.copyWith(
        config: state.config.reorderTile(tileId, oldIndex, newIndex),
      );
      _resetInactivityTimer();
    } catch (_) {
      await _loadConfiguration();
      rethrow;
    }
  }

  Future<void> toggleVisibility(String tileId) async {
    try {
      if (!config.configurations.any((tile) => tile.id == tileId)) {
        state = state.copyWith(
          config: config.copyWith(
            configurations: [
              ...config.configurations,
              TileConfiguration(
                id: tileId,
                order: config.configurations.length,
                isVisible: false,
              ),
            ],
          ),
        );
      }
      state = state.copyWith(config: state.config.toggleVisibility(tileId));
      if (!state.isEditMode) await _saveConfiguration();

      if (PlatformUtils.isIOS || PlatformUtils.isAndroid) {
        await HapticFeedback.selectionClick();
      }

      _resetInactivityTimer();
    } catch (_) {
      await _loadConfiguration();
      rethrow;
    }
  }

  Future<void> _saveConfiguration() async {
    await _saveConfigurations(state.config);
  }

  void _resetInactivityTimer() {
    _cancelInactivityTimer();

    if (state.isEditMode) {
      _inactivityTimer = Timer(_inactivityDuration, () {
        if (state.isEditMode) {
          toggleEditMode();
        }
      });
    }
  }

  void _cancelInactivityTimer() {
    _inactivityTimer?.cancel();
    _inactivityTimer = null;
  }

  Future<void> forceExitEditMode() async {
    if (state.isEditMode) {
      await _saveConfiguration();
      state = state.copyWith(isEditMode: false);
      _cancelInactivityTimer();
    }
  }

  List<TileConfiguration> get visibleTiles => state.config.getVisibleTiles();
  List<TileConfiguration> get allTiles => state.config.configurations;

  bool isTileVisible(String tileId) {
    for (final tile in state.config.configurations) {
      if (tile.id == tileId) {
        return tile.isVisible;
      }
    }
    return false;
  }

  Future<void> reload() async {
    await _loadConfiguration();
  }
}
