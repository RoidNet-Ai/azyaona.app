import 'package:bill_splitter/main.dart';
import 'dart:ui' show Size;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('home shows people with edit and delete text actions',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const ProviderScope(child: BillSplitterApp()),
    );
    await tester.pumpAndSettle();
    expect(find.text('Bill Splitter'), findsWidgets);
    expect(find.text('Sara'), findsOneWidget);
    expect(find.text('Edit'), findsWidgets);
    expect(find.text('Delete'), findsWidgets);
    expect(find.text('Add person'), findsOneWidget);
  });

  testWidgets('first back press stays and shows the exit notice',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const ProviderScope(child: BillSplitterApp()),
    );
    await tester.pumpAndSettle();
    final handled = await tester.binding.handlePopRoute();
    await tester.pump();
    expect(handled, isTrue);
    expect(
      find.textContaining('Press back again to exit'),
      findsOneWidget,
    );
    expect(find.text('Sara'), findsOneWidget);
  });

  testWidgets('items step and result step are reachable', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const ProviderScope(child: BillSplitterApp()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Pizza'), findsOneWidget);
    expect(find.text('Add item'), findsOneWidget);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Who pays whom?'), findsOneWidget);
  });
}
