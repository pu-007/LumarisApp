import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ios_club_app/core/models/tile_configuration.dart';
import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/features/actions/action_settings.dart';
import 'package:ios_club_app/features/actions/app_action.dart';
import 'package:ios_club_app/ui/components/tiles/editable_tile_wrapper.dart';
import 'package:ios_club_app/features/education/models/payment_model.dart';
import 'package:ios_club_app/l10n/app_localizations.dart';
import 'package:ios_club_app/state/electricity_store.dart';
import 'package:ios_club_app/state/payment_store.dart';
import 'package:ios_club_app/state/tile_edit_notifier.dart';
import 'package:ios_club_app/ui/pages/home_page/tiles_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

List<Override> _overrides() => [
  tileConfigurationReaderProvider.overrideWithValue(
    () async => TileConfigurationList.defaultConfig(),
  ),
  tileConfigurationWriterProvider.overrideWithValue((config) async {}),
  availableTilesReaderProvider.overrideWithValue(
    () => const ['电费', '校车', '饭卡'],
  ),
  electricityReaderProvider.overrideWithValue(() async => 23.5),
  electricityWeeklyReaderProvider.overrideWithValue(() async => []),
  electricityTileVisibilityReaderProvider.overrideWithValue((_) async => true),
  studentIsLoginReaderProvider.overrideWithValue(() => true),
  paymentStudentIdReaderProvider.overrideWithValue(() async => 'student-1'),
  paymentDataFetcherProvider.overrideWithValue(
    (_, _) async => const PaymentData([], 20),
  ),
  tileVisibilityReaderProvider.overrideWithValue((_) async => true),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({'username': 'student-1'});
    await PrefsService.init();
  });

  testWidgets('should_save_supported_size_when_dragging_a_tile_handle', (
    tester,
  ) async {
    final container = ProviderContainer(overrides: _overrides());
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(
            body: SingleChildScrollView(child: TilesWidget()),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    container.read(tileEditControllerProvider.notifier).toggleEditMode();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    final wrapper = find.byType(EditableTileWrapper).first;
    final action = tester.widget<EditableTileWrapper>(wrapper).action!;
    expect(
      container.read(actionSettingsProvider).size(action),
      ActionSize.square,
    );
    final handle = find.byKey(ValueKey('resize:${action.id}'));
    await tester.tap(handle);
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text(ActionSize.square.label), findsNothing);
    expect(
      container.read(actionSettingsProvider).size(action),
      ActionSize.square,
    );
    final cancelled = await tester.startGesture(tester.getCenter(handle));
    await cancelled.moveBy(const Offset(-132, -132));
    await tester.pump(const Duration(milliseconds: 200));
    await cancelled.cancel();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(
      container.read(actionSettingsProvider).size(action),
      ActionSize.square,
    );
    final drag = await tester.startGesture(tester.getCenter(handle));
    await tester.pump(const Duration(milliseconds: 800));
    for (var step = 0; step < 12; step++) {
      await drag.moveBy(const Offset(-11, -11));
      await tester.pump(const Duration(milliseconds: 40));
    }
    expect(
      container.read(actionSettingsProvider).size(action),
      ActionSize.square,
    );
    await drag.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      container.read(actionSettingsProvider).size(action),
      ActionSize.small,
    );
    await tester.drag(handle, const Offset(132, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(container.read(actionSettingsProvider).size(action), ActionSize.row);
    await tester.drag(handle, const Offset(0, 132));
    await tester.pump();
    expect(
      container.read(actionSettingsProvider).size(action),
      ActionSize.square,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('should_render_tiles_widget_and_enter_edit_mode', (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: _overrides(),
        child: MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(body: TilesWidget()),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('快捷功能'), findsOneWidget);
    expect(find.text('编辑'), findsOneWidget);

    await tester.tap(find.text('编辑'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('完成'), findsOneWidget);
  });
}
