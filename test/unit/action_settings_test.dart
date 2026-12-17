import 'package:flutter_test/flutter_test.dart';

import '../../lib/features/actions/action_settings.dart';
import '../../lib/features/actions/app_action.dart';

void main() {
  const settings = ActionSettings('school', 'account', {});
  final actions = {for (final action in builtInActions) action.id: action};
  final payment = actions['payment']!;
  final qr = actions['payment.qrcode']!;

  test('should expose only unique explicit routes when registering actions', () {
    expect(actions.length, builtInActions.length);
    expect(actions.values.any((action) => action.route!.contains('Developer')), isFalse);
    expect(actions.values.every((action) => action.sizes.contains(action.recommended)), isTrue);
    expect(payment.tileId, '饭卡');
    expect(payment.route, isNot(qr.route));
  });

  test('should enforce both gates when a payment action is requested', () {
    expect(settings.allows(payment), isTrue);
    expect(settings.allows(qr), isFalse);
    final allowed = settings.authorize(qr, true);
    expect(allowed.allows(qr), isTrue);
    expect(allowed.changed('external', false).allows(qr), isFalse);
    expect(allowed.authorize(qr, false).allows(qr), isFalse);
    expect(settings.authorize(actions['mcp']!, true).allows(actions['mcp']!), isFalse);
  });

  test('should recover defaults when saved sizes or slots are invalid', () {
    expect(settings.changed('slots', ['oops']).slots, ['payment.qrcode', '', '', '']);
    expect(settings.changed('size:payment', 'bad').size(payment), ActionSize.square);
    expect(settings.changed('size:payment', 'small').size(payment), ActionSize.small);
  });
}
