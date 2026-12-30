/// Pure bill-splitting logic. No Flutter imports, so it is easy to test.
class Person {
  const Person({required this.id, required this.name});
  final String id;
  final String name;

  Person copyWith({String? name}) => Person(id: id, name: name ?? this.name);

  Map<String, Object?> toJson() => {'id': id, 'name': name};
  factory Person.fromJson(Map<String, dynamic> json) =>
      Person(id: json['id'] as String, name: json['name'] as String);
}

class BillItem {
  const BillItem({
    required this.id,
    required this.name,
    required this.price,
    required this.payerId,
    required this.sharerIds,
  });
  final String id;
  final String name;
  final double price;
  final String payerId;
  final List<String> sharerIds;

  BillItem copyWith({
    String? name,
    double? price,
    String? payerId,
    List<String>? sharerIds,
  }) =>
      BillItem(
        id: id,
        name: name ?? this.name,
        price: price ?? this.price,
        payerId: payerId ?? this.payerId,
        sharerIds: sharerIds ?? this.sharerIds,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'price': price,
        'payerId': payerId,
        'sharerIds': sharerIds,
      };

  factory BillItem.fromJson(Map<String, dynamic> json) => BillItem(
        id: json['id'] as String,
        name: json['name'] as String,
        price: (json['price'] as num).toDouble(),
        payerId: json['payerId'] as String,
        sharerIds: (json['sharerIds'] as List).cast<String>(),
      );
}

class PersonResult {
  const PersonResult({
    required this.person,
    required this.share,
    required this.paid,
  });
  final Person person;
  final double share;
  final double paid;

  /// Positive: gets money back. Negative: owes money.
  double get balance => paid - share;
}

class Settlement {
  const Settlement({required this.from, required this.to, required this.amount});
  final Person from;
  final Person to;
  final double amount;
}

class BillResult {
  const BillResult({
    required this.subtotal,
    required this.tip,
    required this.total,
    required this.people,
    required this.settlements,
  });
  final double subtotal;
  final double tip;
  final double total;
  final List<PersonResult> people;
  final List<Settlement> settlements;
}

/// Splits every item equally between its sharers. The tip percent is
/// added to each item and is paid by that item's payer.
BillResult computeBill(
  List<Person> people,
  List<BillItem> items,
  double tipPercent,
) {
  final share = {for (final p in people) p.id: 0.0};
  final paid = {for (final p in people) p.id: 0.0};
  var subtotal = 0.0;
  final tipRate = tipPercent < 0 ? 0.0 : tipPercent / 100.0;

  for (final item in items) {
    final sharers = item.sharerIds.where(share.containsKey).toList();
    if (sharers.isEmpty || item.price <= 0) continue;
    subtotal += item.price;
    final withTip = item.price * (1 + tipRate);
    final each = withTip / sharers.length;
    for (final id in sharers) {
      share[id] = share[id]! + each;
    }
    if (paid.containsKey(item.payerId)) {
      paid[item.payerId] = paid[item.payerId]! + withTip;
    }
  }

  final results = [
    for (final p in people)
      PersonResult(person: p, share: share[p.id]!, paid: paid[p.id]!),
  ];

  // Greedy settlement: biggest debtor pays biggest creditor first.
  final debtors = results.where((r) => r.balance < -0.005).toList()
    ..sort((a, b) => a.balance.compareTo(b.balance));
  final creditors = results.where((r) => r.balance > 0.005).toList()
    ..sort((a, b) => b.balance.compareTo(a.balance));
  final settlements = <Settlement>[];
  final owed = {for (final r in debtors) r.person.id: -r.balance};
  final due = {for (final r in creditors) r.person.id: r.balance};
  var i = 0;
  var j = 0;
  while (i < debtors.length && j < creditors.length) {
    final d = debtors[i].person;
    final c = creditors[j].person;
    final amount = owed[d.id]! < due[c.id]! ? owed[d.id]! : due[c.id]!;
    if (amount > 0.005) {
      settlements.add(Settlement(from: d, to: c, amount: amount));
    }
    owed[d.id] = owed[d.id]! - amount;
    due[c.id] = due[c.id]! - amount;
    if (owed[d.id]! <= 0.005) i++;
    if (due[c.id]! <= 0.005) j++;
  }

  final tip = subtotal * tipRate;
  return BillResult(
    subtotal: subtotal,
    tip: tip,
    total: subtotal + tip,
    people: results,
    settlements: settlements,
  );
}

/// Latin digits always, in every language.
String money(double value) => value.toStringAsFixed(2);
