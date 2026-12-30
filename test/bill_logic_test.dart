import 'package:bill_splitter/bill_logic.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const sara = Person(id: 'a', name: 'Sara');
  const omar = Person(id: 'b', name: 'Omar');
  const lina = Person(id: 'c', name: 'Lina');

  test('equal split with tip settles who pays whom', () {
    final result = computeBill(
      [sara, omar, lina],
      [
        const BillItem(
          id: '1',
          name: 'Pizza',
          price: 60,
          payerId: 'a',
          sharerIds: ['a', 'b', 'c'],
        ),
        const BillItem(
          id: '2',
          name: 'Salad',
          price: 24,
          payerId: 'b',
          sharerIds: ['a', 'b'],
        ),
      ],
      10,
    );
    expect(result.subtotal, 84);
    expect(result.tip, closeTo(8.4, 0.001));
    expect(result.total, closeTo(92.4, 0.001));
    final shareSum = result.people.fold<double>(0, (s, p) => s + p.share);
    expect(shareSum, closeTo(result.total, 0.001));
    expect(result.settlements, isNotEmpty);
    for (final s in result.settlements) {
      expect(s.amount, greaterThan(0));
      expect(s.from.id, isNot(s.to.id));
    }
  });

  test('one person paying only for themselves owes nothing', () {
    final result = computeBill(
      [sara],
      [
        const BillItem(
          id: '1',
          name: 'Coffee',
          price: 5,
          payerId: 'a',
          sharerIds: ['a'],
        ),
      ],
      0,
    );
    expect(result.settlements, isEmpty);
    expect(result.people.single.balance, 0);
  });

  test('money always uses Latin digits', () {
    expect(money(1234.5), '1234.50');
  });
}
