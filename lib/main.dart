import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'bill_logic.dart';
import 'core/config/app_config.dart';
import 'l10n/app_localizations.dart';

void main() => runApp(const ProviderScope(child: BillSplitterApp()));

final localeProvider = StateProvider<Locale?>((ref) => null);

class BillState {
  const BillState({
    required this.people,
    required this.items,
    required this.tipPercent,
  });

  final List<Person> people;
  final List<BillItem> items;
  final double tipPercent;

  BillState copyWith({
    List<Person>? people,
    List<BillItem>? items,
    double? tipPercent,
  }) =>
      BillState(
        people: people ?? this.people,
        items: items ?? this.items,
        tipPercent: tipPercent ?? this.tipPercent,
      );

  static const seed = BillState(
    people: [
      Person(id: 'p1', name: 'Sara'),
      Person(id: 'p2', name: 'Omar'),
      Person(id: 'p3', name: 'Lina'),
    ],
    items: [
      BillItem(
        id: 'i1',
        name: 'Pizza',
        price: 60,
        payerId: 'p1',
        sharerIds: ['p1', 'p2', 'p3'],
      ),
      BillItem(
        id: 'i2',
        name: 'Salad',
        price: 24,
        payerId: 'p2',
        sharerIds: ['p1', 'p2'],
      ),
      BillItem(
        id: 'i3',
        name: 'Juice',
        price: 15,
        payerId: 'p3',
        sharerIds: ['p1', 'p2', 'p3'],
      ),
    ],
    tipPercent: 10,
  );
}

class BillController extends StateNotifier<BillState> {
  BillController() : super(BillState.seed) {
    _load();
  }

  static const _key = 'bill_state_v1';
  int _counter = 100;

  String _newId(String prefix) =>
      '$prefix${DateTime.now().microsecondsSinceEpoch}${_counter++}';

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw == null) return;
      final json = jsonDecode(raw) as Map<String, dynamic>;
      state = BillState(
        people: (json['people'] as List)
            .map((e) => Person.fromJson(e as Map<String, dynamic>))
            .toList(),
        items: (json['items'] as List)
            .map((e) => BillItem.fromJson(e as Map<String, dynamic>))
            .toList(),
        tipPercent: (json['tipPercent'] as num?)?.toDouble() ?? 0,
      );
    } catch (_) {
      // Keep the seed data if saved data cannot be read.
    }
  }

  Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _key,
        jsonEncode({
          'people': state.people.map((p) => p.toJson()).toList(),
          'items': state.items.map((i) => i.toJson()).toList(),
          'tipPercent': state.tipPercent,
        }),
      );
    } catch (_) {
      // Saving is best effort; the bill still works in memory.
    }
  }

  void addPerson(String name) {
    state = state.copyWith(
      people: [...state.people, Person(id: _newId('p'), name: name)],
    );
    _save();
  }

  void renamePerson(String id, String name) {
    state = state.copyWith(
      people: [
        for (final p in state.people)
          if (p.id == id) p.copyWith(name: name) else p,
      ],
    );
    _save();
  }

  void deletePerson(String id) {
    final people = state.people.where((p) => p.id != id).toList();
    final items = <BillItem>[];
    for (final item in state.items) {
      final sharers = item.sharerIds.where((s) => s != id).toList();
      if (sharers.isEmpty) continue;
      items.add(item.copyWith(
        sharerIds: sharers,
        payerId: item.payerId == id ? sharers.first : item.payerId,
      ));
    }
    state = state.copyWith(people: people, items: items);
    _save();
  }

  void addItem({
    required String name,
    required double price,
    required String payerId,
    required List<String> sharerIds,
  }) {
    state = state.copyWith(items: [
      ...state.items,
      BillItem(
        id: _newId('i'),
        name: name,
        price: price,
        payerId: payerId,
        sharerIds: sharerIds,
      ),
    ]);
    _save();
  }

  void updateItem(BillItem item) {
    state = state.copyWith(items: [
      for (final i in state.items)
        if (i.id == item.id) item else i,
    ]);
    _save();
  }

  void deleteItem(String id) {
    state = state.copyWith(
      items: state.items.where((i) => i.id != id).toList(),
    );
    _save();
  }

  void setTip(double tipPercent) {
    state = state.copyWith(tipPercent: tipPercent);
    _save();
  }

  void newBill() {
    state = state.copyWith(items: const [], tipPercent: 0);
    _save();
  }
}

final billProvider =
    StateNotifierProvider<BillController, BillState>((ref) => BillController());

final _router = GoRouter(
  routes: [
    GoRoute(path: '/', builder: (context, state) => const HomePage()),
    GoRoute(
      path: '/settings',
      builder: (context, state) => const SettingsPage(),
    ),
  ],
);

class BillSplitterApp extends ConsumerWidget {
  const BillSplitterApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locale = ref.watch(localeProvider);
    return MaterialApp.router(
      onGenerateTitle: (context) => AppLocalizations.of(context)!.appTitle,
      debugShowCheckedModeBanner: false,
      locale: locale,
      supportedLocales: const [Locale('en'), Locale('ar')],
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0E7C66),
          secondary: const Color(0xFFF59E0B),
        ),
        scaffoldBackgroundColor: const Color(0xFFF4F8F6),
        textTheme: const TextTheme(
          headlineSmall: TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
          titleLarge: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          titleMedium: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          bodyLarge: TextStyle(fontSize: 17),
          bodyMedium: TextStyle(fontSize: 15),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(54),
            textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        ),
        cardTheme: CardThemeData(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: Color(0xFFDCE8E2)),
          ),
        ),
      ),
      routerConfig: _router,
    );
  }
}

class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  int _step = 0;
  DateTime? _lastBackPress;

  void _onBack(bool didPop) {
    if (didPop) return;
    if (_step > 0) {
      setState(() => _step--);
      return;
    }
    final now = DateTime.now();
    final last = _lastBackPress;
    if (last != null && now.difference(last) <= const Duration(seconds: 2)) {
      SystemNavigator.pop();
      return;
    }
    _lastBackPress = now;
    final l10n = AppLocalizations.of(context)!;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            l10n.exitNotice,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          duration: const Duration(seconds: 2),
        ),
      );
  }

  void _goNext(BillState bill) {
    final l10n = AppLocalizations.of(context)!;
    if (_step == 0 && bill.people.isEmpty) {
      _showMessage(l10n.needPerson);
      return;
    }
    if (_step == 1 && bill.items.isEmpty) {
      _showMessage(l10n.needItem);
      return;
    }
    if (_step < 2) setState(() => _step++);
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final bill = ref.watch(billProvider);
    final result = computeBill(bill.people, bill.items, bill.tipPercent);
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) => _onBack(didPop),
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            l10n.appTitle,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          actions: [
            TextButton(
              onPressed: () => ref.read(localeProvider.notifier).state =
                  Locale(isArabic ? 'en' : 'ar'),
              child: Text(
                isArabic ? 'English' : 'العربية',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            IconButton(
              tooltip: l10n.settings,
              icon: const Icon(Icons.settings),
              onPressed: () => context.push('/settings'),
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              _Header(result: result, bill: bill),
              _StepChips(
                step: _step,
                onTap: (s) => setState(() => _step = s),
              ),
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  child: switch (_step) {
                    0 => _PeopleStep(key: const ValueKey('people')),
                    1 => _ItemsStep(key: const ValueKey('items')),
                    _ => _ResultStep(key: const ValueKey('result')),
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: Row(
                  children: [
                    if (_step > 0)
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(54),
                            textStyle: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          onPressed: () => setState(() => _step--),
                          child: Text(l10n.back),
                        ),
                      ),
                    if (_step > 0) const SizedBox(width: 12),
                    if (_step < 2)
                      Expanded(
                        child: FilledButton(
                          onPressed: () => _goNext(bill),
                          child: Text(l10n.next),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.result, required this.bill});

  final BillResult result;
  final BillState bill;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          colors: [Color(0xFF0E7C66), Color(0xFF14A085)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Row(
        children: [
          const CircleAvatar(
            radius: 30,
            backgroundColor: Color(0xFFF59E0B),
            child: Icon(Icons.receipt_long, size: 32, color: Colors.white),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.tagline,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${l10n.peopleCount(bill.people.length)} • '
                  '${l10n.itemsCount(bill.items.length)} • '
                  '${l10n.offlineNote}',
                  style: const TextStyle(color: Colors.white70, fontSize: 14),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                l10n.totalWithTip,
                style: const TextStyle(color: Colors.white70, fontSize: 13),
              ),
              Text(
                money(result.total),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StepChips extends StatelessWidget {
  const _StepChips({required this.step, required this.onTap});

  final int step;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final labels = [l10n.stepPeople, l10n.stepItems, l10n.stepResult];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          for (var i = 0; i < 3; i++) ...[
            Expanded(
              child: ChoiceChip(
                label: SizedBox(
                  width: double.infinity,
                  child: Text(
                    labels[i],
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                selected: step == i,
                onSelected: (_) => onTap(i),
              ),
            ),
            if (i < 2) const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, required this.help});

  final String title;
  final String help;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 6),
          Text(help, style: Theme.of(context).textTheme.bodyLarge),
        ],
      ),
    );
  }
}

class _PeopleStep extends ConsumerWidget {
  const _PeopleStep({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final bill = ref.watch(billProvider);
    return ListView(
      children: [
        _SectionTitle(title: l10n.peopleTitle, help: l10n.peopleHelp),
        for (final person in bill.people)
          Card(
            margin: const EdgeInsets.fromLTRB(16, 6, 16, 6),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
              child: Row(
                children: [
                  CircleAvatar(
                    backgroundColor: const Color(0xFF0E7C66),
                    child: Text(
                      person.name.characters.first.toUpperCase(),
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      person.name,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  TextButton(
                    onPressed: () => _editPerson(context, ref, person),
                    child: Text(l10n.edit),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(foregroundColor: Colors.red),
                    onPressed: () => _deletePerson(context, ref, person),
                    child: Text(l10n.delete),
                  ),
                ],
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton.icon(
            onPressed: () => _editPerson(context, ref, null),
            icon: const Icon(Icons.person_add),
            label: Text(l10n.addPerson),
          ),
        ),
      ],
    );
  }

  Future<void> _editPerson(
    BuildContext context,
    WidgetRef ref,
    Person? person,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final controller = TextEditingController(text: person?.name ?? '');
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(person == null ? l10n.addPerson : l10n.edit),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            labelText: l10n.personName,
            hintText: l10n.nameHint,
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(96, 48)),
            onPressed: () {
              final value = controller.text.trim();
              if (value.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(l10n.needName)),
                );
                return;
              }
              Navigator.pop(dialogContext, value);
            },
            child: Text(l10n.save),
          ),
        ],
      ),
    );
    if (name == null) return;
    final notifier = ref.read(billProvider.notifier);
    if (person == null) {
      notifier.addPerson(name);
    } else {
      notifier.renamePerson(person.id, name);
    }
  }

  Future<void> _deletePerson(
    BuildContext context,
    WidgetRef ref,
    Person person,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.deletePersonTitle),
        content: Text(l10n.deletePersonBody(person.name)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size(96, 48),
              backgroundColor: Colors.red,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(l10n.delete),
          ),
        ],
      ),
    );
    if (ok == true) ref.read(billProvider.notifier).deletePerson(person.id);
  }
}

class _ItemsStep extends ConsumerWidget {
  const _ItemsStep({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final bill = ref.watch(billProvider);
    final names = {for (final p in bill.people) p.id: p.name};
    return ListView(
      children: [
        _SectionTitle(title: l10n.itemsTitle, help: l10n.itemsHelp),
        Card(
          margin: const EdgeInsets.fromLTRB(16, 6, 16, 6),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                const Icon(Icons.percent, color: Color(0xFF0E7C66)),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    l10n.tipPercent,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                SizedBox(
                  width: 110,
                  child: TextFormField(
                    key: ValueKey('tip-${bill.tipPercent}'),
                    initialValue: bill.tipPercent == 0
                        ? ''
                        : bill.tipPercent.toStringAsFixed(0),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    textAlign: TextAlign.center,
                    decoration: const InputDecoration(
                      hintText: '0',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (value) {
                      final parsed =
                          double.tryParse(value.replaceAll(',', '.')) ?? 0;
                      ref.read(billProvider.notifier).setTip(parsed);
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
        for (final item in bill.items)
          Card(
            margin: const EdgeInsets.fromLTRB(16, 6, 16, 6),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const CircleAvatar(
                    backgroundColor: Color(0xFFF59E0B),
                    child: Icon(Icons.shopping_bag, color: Colors.white),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.name,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        Text(
                          money(item.price),
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF0E7C66),
                          ),
                        ),
                        Text(l10n.paidByLine(names[item.payerId] ?? '-')),
                        Text(
                          l10n.sharedByLine(
                            item.sharerIds
                                .map((id) => names[id] ?? '-')
                                .join(', '),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    children: [
                      TextButton(
                        onPressed: () => _editItem(context, ref, item),
                        child: Text(l10n.edit),
                      ),
                      TextButton(
                        style:
                            TextButton.styleFrom(foregroundColor: Colors.red),
                        onPressed: () => _deleteItem(context, ref, item),
                        child: Text(l10n.delete),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton.icon(
            onPressed: bill.people.isEmpty
                ? null
                : () => _editItem(context, ref, null),
            icon: const Icon(Icons.add_shopping_cart),
            label: Text(l10n.addItem),
          ),
        ),
      ],
    );
  }

  Future<void> _editItem(
    BuildContext context,
    WidgetRef ref,
    BillItem? item,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final bill = ref.read(billProvider);
    final nameController = TextEditingController(text: item?.name ?? '');
    final priceController = TextEditingController(
      text: item == null ? '' : money(item.price),
    );
    var payerId = item?.payerId ?? bill.people.first.id;
    var sharers = <String>{
      ...(item?.sharerIds ?? bill.people.map((p) => p.id)),
    };

    final saved = await showDialog<BillItem>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(item == null ? l10n.addItem : l10n.edit),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: nameController,
                  autofocus: true,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    labelText: l10n.itemName,
                    hintText: l10n.itemHint,
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: priceController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: l10n.price,
                    hintText: '0.00',
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  l10n.paidBy,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                DropdownButton<String>(
                  value: payerId,
                  isExpanded: true,
                  items: [
                    for (final p in bill.people)
                      DropdownMenuItem(value: p.id, child: Text(p.name)),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      setDialogState(() => payerId = value);
                    }
                  },
                ),
                const SizedBox(height: 10),
                Text(
                  l10n.sharedBy,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                for (final p in bill.people)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(p.name),
                    value: sharers.contains(p.id),
                    onChanged: (checked) => setDialogState(() {
                      if (checked == true) {
                        sharers.add(p.id);
                      } else {
                        sharers.remove(p.id);
                      }
                    }),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(96, 48)),
              onPressed: () {
                final name = nameController.text.trim();
                final price = double.tryParse(
                      priceController.text.replaceAll(',', '.'),
                    ) ??
                    0;
                String? error;
                if (name.isEmpty) error = l10n.needName;
                if (price <= 0) error = l10n.needPrice;
                if (sharers.isEmpty) error = l10n.needSharer;
                if (error != null) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(error)),
                  );
                  return;
                }
                Navigator.pop(
                  dialogContext,
                  BillItem(
                    id: item?.id ?? '',
                    name: name,
                    price: price,
                    payerId: payerId,
                    sharerIds: sharers.toList(),
                  ),
                );
              },
              child: Text(l10n.save),
            ),
          ],
        ),
      ),
    );
    if (saved == null) return;
    final notifier = ref.read(billProvider.notifier);
    if (item == null) {
      notifier.addItem(
        name: saved.name,
        price: saved.price,
        payerId: saved.payerId,
        sharerIds: saved.sharerIds,
      );
    } else {
      notifier.updateItem(saved);
    }
  }

  Future<void> _deleteItem(
    BuildContext context,
    WidgetRef ref,
    BillItem item,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.deleteItemTitle),
        content: Text(l10n.deleteItemBody(item.name)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size(96, 48),
              backgroundColor: Colors.red,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(l10n.delete),
          ),
        ],
      ),
    );
    if (ok == true) ref.read(billProvider.notifier).deleteItem(item.id);
  }
}

class _ResultStep extends ConsumerWidget {
  const _ResultStep({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final bill = ref.watch(billProvider);
    final result = computeBill(bill.people, bill.items, bill.tipPercent);
    return ListView(
      children: [
        _SectionTitle(title: l10n.resultTitle, help: l10n.resultHelp),
        Card(
          margin: const EdgeInsets.fromLTRB(16, 6, 16, 6),
          color: const Color(0xFFE6F4EF),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              children: [
                _AmountRow(label: l10n.subtotal, amount: result.subtotal),
                _AmountRow(label: l10n.tip, amount: result.tip),
                const Divider(),
                _AmountRow(
                  label: l10n.totalWithTip,
                  amount: result.total,
                  bold: true,
                ),
              ],
            ),
          ),
        ),
        for (final person in result.people)
          Card(
            margin: const EdgeInsets.fromLTRB(16, 6, 16, 6),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    person.person.name,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 6),
                  _AmountRow(label: l10n.yourShare, amount: person.share),
                  _AmountRow(label: l10n.paid, amount: person.paid),
                  _AmountRow(
                    label: person.balance >= 0 ? l10n.getsBack : l10n.owes,
                    amount: person.balance.abs(),
                    bold: true,
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 10),
        if (result.settlements.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              l10n.settled,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          )
        else
          for (final settlement in result.settlements)
            Card(
              margin: const EdgeInsets.fromLTRB(16, 6, 16, 6),
              color: const Color(0xFFFFF4DE),
              child: ListTile(
                leading: const Icon(
                  Icons.payments,
                  color: Color(0xFFF59E0B),
                  size: 32,
                ),
                title: Text(
                  l10n.paysTo(settlement.from.name, settlement.to.name),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                trailing: Text(
                  money(settlement.amount),
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(54),
              textStyle: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            onPressed: () => _newBill(context, ref),
            icon: const Icon(Icons.restart_alt),
            label: Text(l10n.newBill),
          ),
        ),
      ],
    );
  }

  Future<void> _newBill(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context)!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.newBillTitle),
        content: Text(l10n.newBillBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(96, 48)),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(l10n.start),
          ),
        ],
      ),
    );
    if (ok == true) ref.read(billProvider.notifier).newBill();
  }
}

class _AmountRow extends StatelessWidget {
  const _AmountRow({
    required this.label,
    required this.amount,
    this.bold = false,
  });

  final String label;
  final double amount;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: bold ? 19 : 16,
      fontWeight: bold ? FontWeight.w900 : FontWeight.w500,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Text(money(amount), style: style),
        ],
      ),
    );
  }
}

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  Future<void> _open(String url) async {
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    return Scaffold(
      appBar: AppBar(title: Text(l10n.settings)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(l10n.language, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 10),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'en', label: Text('English')),
              ButtonSegment(value: 'ar', label: Text('العربية')),
            ],
            selected: {isArabic ? 'ar' : 'en'},
            onSelectionChanged: (selection) =>
                ref.read(localeProvider.notifier).state =
                    Locale(selection.first),
          ),
          const SizedBox(height: 24),
          Text(l10n.about, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(l10n.aboutBody, style: Theme.of(context).textTheme.bodyLarge),
          const SizedBox(height: 20),
          // English UI: support email first. Arabic UI: WhatsApp first.
          if (!isArabic) ...[
            FilledButton.icon(
              onPressed: () => _open(AppConfig.supportEmailUrl),
              icon: const Icon(Icons.email),
              label: Text(l10n.supportEmail),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(54),
              ),
              onPressed: () => _open(AppConfig.getWhatsappUrl('en')),
              icon: const Icon(Icons.chat),
              label: Text(l10n.whatsapp),
            ),
          ] else ...[
            FilledButton.icon(
              onPressed: () => _open(AppConfig.getWhatsappUrl('ar')),
              icon: const Icon(Icons.chat),
              label: Text(l10n.whatsapp),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(54),
              ),
              onPressed: () => _open(AppConfig.supportEmailUrl),
              icon: const Icon(Icons.email),
              label: Text(l10n.supportEmail),
            ),
          ],
          const SizedBox(height: 10),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(54),
            ),
            onPressed: () => _open(AppConfig.privacyPolicyUrl),
            icon: const Icon(Icons.privacy_tip),
            label: Text(l10n.privacy),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(54),
            ),
            onPressed: () => _open(AppConfig.termsOfUseUrl),
            icon: const Icon(Icons.description),
            label: Text(l10n.terms),
          ),
          const SizedBox(height: 24),
          Text('${l10n.developer}: ${AppConfig.developerName}'),
          Text('${l10n.version}: ${AppConfig.versionName}'),
        ],
      ),
    );
  }
}
