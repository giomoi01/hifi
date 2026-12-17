import 'package:flutter_test/flutter_test.dart';
import 'package:hifi/ui/features/calculator/view_models/calculator_engine.dart';

void _pressSequence(CalculatorEngine engine, List<String> keys) {
  for (final key in keys) {
    engine.pressKey(key);
  }
}

void main() {
  group('CalculatorEngine', () {
    late CalculatorEngine engine;

    setUp(() {
      engine = CalculatorEngine();
    });

    test('evaluates basic arithmetic operations (+, -, ×, ÷)', () {
      _pressSequence(engine, ['1', '2', '+', '8', '=']);
      expect(engine.display, '20');

      _pressSequence(engine, ['AC', '1', '5', '-', '4', '=']);
      expect(engine.display, '11');

      _pressSequence(engine, ['AC', '6', '×', '7', '=']);
      expect(engine.display, '42');

      _pressSequence(engine, ['AC', '4', '8', '÷', '6', '=']);
      expect(engine.display, '8');
    });

    test('respects operator precedence (2 + 3 × 4 = 14)', () {
      _pressSequence(engine, ['2', '+', '3', '×', '4', '=']);
      expect(engine.display, '14');
      expect(engine.expression, '2 + 3 × 4 =');
    });

    test('supports percentage (%) and sign toggle (+/-)', () {
      _pressSequence(engine, ['5', '0', '%']);
      expect(engine.display, '0.5');

      _pressSequence(engine, ['AC', '9', '+/-']);
      expect(engine.display, '-9');
      engine.pressKey('+/-');
      expect(engine.display, '9');

      _pressSequence(engine, ['AC', '+/-']);
      expect(engine.display, '0');
    });

    test('returns error text on division by zero and recovers on next digit', () {
      _pressSequence(engine, ['3', '÷', '0', '=']);
      expect(engine.display, CalculatorEngine.divisionByZeroText);
      expect(engine.display, 'Không chia được cho 0');
      expect(engine.isError, isTrue);

      engine.pressKey('5');
      expect(engine.display, '5');
      expect(engine.isError, isFalse);
    });

    test('handles backspace (⌫), clear (AC), and decimal point (.)', () {
      _pressSequence(engine, ['1', '2', '.', '3', '4']);
      expect(engine.display, '12.34');

      engine.pressKey('.');
      expect(engine.display, '12.34');

      engine.pressKey('⌫');
      expect(engine.display, '12.3');

      _pressSequence(engine, ['+', '0', '.', '7', '=']);
      expect(engine.display, '13');

      engine.pressKey('AC');
      expect(engine.display, '0');
      expect(engine.expression, isEmpty);
    });
  });
}
