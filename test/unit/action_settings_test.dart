import 'package:flutter_test/flutter_test.dart';

import 'package:ios_club_app/features/actions/action_settings.dart';
import 'package:ios_club_app/features/actions/app_action.dart';
import 'package:ios_club_app/features/actions/school_actions.dart';
import 'package:ios_club_app/features/education/models/link_model.dart';
import 'package:ios_club_app/ui/pages/home_page/tiles_widget.dart';

void main() {
  const settings = ActionSettings('school', 'account', {});
  final actions = {for (final action in builtInActions) action.id: action};
  final payment = actions['payment']!;
  final qr = actions['payment.qrcode']!;

  test('should preserve order without overlap when sizes and widths vary', () {
    for (final width in [220.0, 320.0, 568.0, 800.0]) {
      final rects = packActions([
        ...ActionSize.values,
        ...ActionSize.values.reversed,
      ], width);
      for (final (index, rect) in rects.indexed) {
        expect(rect.right, lessThanOrEqualTo(width + 0.001));
        expect(rects.take(index).any(rect.overlaps), isFalse);
      }
    }
  });

  test('should isolate tools when the school or destination changes', () {
    List<AppAction> tools(String school, String url) => schoolActions(school, [
      CategoryModel(
        key: '1',
        name: 'test',
        icon: '',
        index: 0,
        links: [LinkModel(key: 'key', name: 'link', url: url, index: 0)],
      ),
    ]);
    final tool = tools('A', 'https://example.edu').single;
    final updated = tools('A', 'https://other.edu').single;
    expect(updated.id, tool.id);
    expect(tools('B', 'https://example.edu').single.id, isNot(tool.id));
    expect(settings.authorize(tool, true).allows(updated), isFalse);
    expect(tools('A', 'javascript:alert(1)'), isEmpty);
  });

  test(
    'should expose only unique explicit routes when registering actions',
    () {
      expect(actions.length, builtInActions.length);
      expect(
        actions.values.any((action) => action.route!.contains('Developer')),
        isFalse,
      );
      expect(
        actions.values.every(
          (action) => action.sizes.contains(action.recommended),
        ),
        isTrue,
      );
      expect(payment.tileId, '饭卡');
      expect(payment.route, isNot(qr.route));
    },
  );

  test('should enforce both gates when a payment action is requested', () {
    expect(settings.allows(payment), isTrue);
    expect(settings.allows(qr), isFalse);
    final allowed = settings.authorize(qr, true);
    expect(allowed.allows(qr), isTrue);
    expect(allowed.changed('external', false).allows(qr), isFalse);
    expect(allowed.authorize(qr, false).allows(qr), isFalse);
    expect(
      settings.authorize(actions['mcp']!, true).allows(actions['mcp']!),
      isFalse,
    );
  });

  test('should recover defaults when saved sizes or slots are invalid', () {
    expect(settings.changed('slots', ['oops']).slots, [
      'payment.qrcode',
      '',
      '',
      '',
    ]);
    expect(
      settings.changed('size:payment', 'bad').size(payment),
      ActionSize.square,
    );
    expect(
      settings.changed('size:payment', 'small').size(payment),
      ActionSize.small,
    );
  });
}
