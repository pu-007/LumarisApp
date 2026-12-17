import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:luamris_ui/luamris_ui.dart';

import '../../../core/extensions/localization_extensions.dart';
import '../../../features/actions/action_executor.dart';
import '../../../features/actions/action_settings.dart';
import '../../../features/actions/app_action.dart';
import '../../../state/schedule_store.dart';
import '../../../state/tile_edit_notifier.dart';
import '../../components/tiles/bus_tile.dart';
import '../../components/tiles/editable_tile_wrapper.dart';
import '../../components/tiles/electricity_tile.dart';
import '../../components/tiles/payment_tile.dart';
import '../../components/tiles/tile_edit_controls.dart';

class TilesWidget extends ConsumerStatefulWidget {
  const TilesWidget({super.key});

  @override
  ConsumerState<TilesWidget> createState() => _TilesWidgetState();
}

class _TilesWidgetState extends ConsumerState<TilesWidget>
    with AutomaticKeepAliveClientMixin, WidgetsBindingObserver {
  late final TileEditNotifier _tileEditController;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _tileEditController = ref.read(tileEditControllerProvider.notifier);
    // Listen to app lifecycle changes
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);

    _tileEditController.forceExitEditMode();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);

    // Handle app going to background
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      if (ref.read(tileEditControllerProvider).isEditMode) {
        // Save changes when app goes to background
        _tileEditController.forceExitEditMode();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context); // Required for AutomaticKeepAliveClientMixin
    final edit = ref.watch(tileEditControllerProvider);
    final settings = ref.watch(actionSettingsProvider);
    final registry = {
      for (final action in ref.watch(actionsProvider).values)
        action.tileId: action,
    };
    final all = edit.config.getVisibleTiles();
    final visible = all
        .map((tile) => registry[tile.id])
        .whereType<AppAction>()
        .toList();
    final sizes = visible.map(settings.size).toList();
    return Column(
      children: [
        const TileEditControls(),
        if (edit.isEditMode) const AvailableTilesList(),
        if (visible.isEmpty)
          const EmptyTilesMessage()
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final rects = packActions(sizes, constraints.maxWidth);
                return SizedBox(
                  width: constraints.maxWidth,
                  height: rects
                      .map((rect) => rect.bottom)
                      .reduce(
                        (first, second) => first > second ? first : second,
                      ),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      for (final (index, action) in visible.indexed)
                        Positioned.fromRect(
                          key: ValueKey(action.id),
                          rect: rects[index],
                          child: edit.isEditMode
                              ? DragTarget<String>(
                                  onWillAcceptWithDetails: (details) =>
                                      details.data != action.tileId,
                                  onAcceptWithDetails: (details) {
                                    final from = all.indexWhere(
                                      (tile) => tile.id == details.data,
                                    );
                                    final to = all.indexWhere(
                                      (tile) => tile.id == action.tileId,
                                    );
                                    if (from >= 0 && to >= 0) {
                                      _tileEditController.reorderTile(
                                        details.data,
                                        from,
                                        to,
                                      );
                                    }
                                  },
                                  builder: (context, candidates, rejected) =>
                                      Opacity(
                                        opacity: candidates.isEmpty ? 1 : 0.6,
                                        child: LongPressDraggable<String>(
                                          data: action.tileId,
                                          feedback: SizedBox.fromSize(
                                            size: rects[index].size,
                                            child: EditableTileWrapper(
                                              tileId: action.tileId,
                                              index: index,
                                              isDragging: true,
                                              child: _ActionCard(
                                                action,
                                                sizes[index],
                                              ),
                                            ),
                                          ),
                                          childWhenDragging:
                                              const SizedBox.shrink(),
                                          child: EditableTileWrapper(
                                            tileId: action.tileId,
                                            index: index,
                                            action: action,
                                            child: _ActionCard(
                                              action,
                                              sizes[index],
                                            ),
                                          ),
                                        ),
                                      ),
                                )
                              : McAnimatedCard(
                                  delay: Duration(
                                    milliseconds: 80 * index.clamp(0, 5),
                                  ),
                                  child: _ActionCard(action, sizes[index]),
                                ),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

List<Rect> packActions(List<ActionSize> sizes, double width) {
  final columns = width >= 568
      ? 6
      : width < 260
      ? 2
      : 4;
  final gap = width < 260 ? 8.0 : 16.0;
  final step = (width + gap) / columns;
  final used = <int>{};
  final result = <Rect>[];
  int cursor = 0;
  for (final size in sizes) {
    final span = size.columns.clamp(1, columns);
    while (cursor % columns + span > columns ||
        List.generate(span, (offset) => cursor + offset).any(used.contains)) {
      cursor++;
    }
    result.add(
      Rect.fromLTWH(
        cursor % columns * step,
        cursor ~/ columns * step,
        span * step - gap,
        size.rows * step - gap,
      ),
    );
    for (int row = 0; row < size.rows; row++) {
      for (int offset = 0; offset < span; offset++) {
        used.add(cursor + row * columns + offset);
      }
    }
    cursor += span;
  }
  return result;
}

class _ActionCard extends ConsumerWidget {
  const _ActionCard(this.action, this.size);
  final AppAction action;
  final ActionSize size;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (size != ActionSize.small) {
      switch (action.id) {
        case 'payment':
          return const PaymentTile();
        case 'electricity':
          return const ElectricityTile();
        case 'bus':
          return const BusTile();
      }
    }
    final text = context.l10n;
    String title = action.title(text);
    if (size == ActionSize.wide && action.id == 'schedule') {
      ref.watch(scheduleStoreProvider);
      final courses = ref
          .read(scheduleStoreProvider.notifier)
          .getHomeCourses(showTomorrow: false)
          .courses;
      title =
          '${text.todayScheduleLabel} · ${courses.isEmpty ? text.noCourseToday : courses.map((course) => course.courseName).join(' · ')}';
    }
    return McCard.elevated(
      radius: McRadii.tile,
      padding: const EdgeInsets.all(6),
      onPressed: () async {
        final result = await ref
            .read(actionExecutorProvider)
            .run(action.id, ActionSource.home);
        if (context.mounted &&
            result != ActionResult.opened &&
            result != ActionResult.cancelled) {
          McFeedback.showMessage(context, message: text.loadFailed);
        }
      },
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(action.icon, color: context.mc.colors.primary, size: 24),
              const SizedBox(height: 4),
              SizedBox(
                width: size.columns * 62.0,
                child: Text(
                  title,
                  textAlign: TextAlign.center,
                  maxLines: size.rows,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
