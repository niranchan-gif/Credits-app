import 'package:credit/widgets/sliding_glass_pill_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('glass pills keep tap, drag and active-only labels working',
      (tester) async {
    var index = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 280,
            child: StatefulBuilder(
              builder: (context, setState) => SlidingGlassPillBar(
                selectedIndex: index,
                onChanged: (value) => setState(() => index = value),
                items: const [
                  SlidingGlassPillItem(icon: Icons.home, label: 'Home'),
                  SlidingGlassPillItem(icon: Icons.bar_chart, label: 'Reports'),
                  SlidingGlassPillItem(icon: Icons.settings, label: 'Settings'),
                ],
                expandActivePill: true,
                showInactiveLabels: false,
              ),
            ),
          ),
        ),
      ),
    ));
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Reports'), findsNothing);

    await tester.tap(find.byIcon(Icons.bar_chart));
    await tester.pumpAndSettle();
    expect(index, 1);
    expect(find.text('Reports'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.home));
    await tester.pump(const Duration(milliseconds: 40));
    await tester.tap(find.byIcon(Icons.settings));
    await tester.pumpAndSettle();
    expect(index, 2);
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Home'), findsNothing);

    await tester.drag(find.byIcon(Icons.settings), const Offset(-220, 0));
    await tester.pumpAndSettle();
    expect(index, 0);
    expect(find.text('Home'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('glass borrower filters keep counts and labels at narrow widths',
      (tester) async {
    var index = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 288,
            child: StatefulBuilder(
              builder: (context, setState) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: const TextScaler.linear(1.5),
                ),
                child: SlidingGlassPillBar(
                  selectedIndex: index,
                  onChanged: (value) => setState(() => index = value),
                  items: const [
                    SlidingGlassPillItem(label: 'Collect', badgeText: '240'),
                    SlidingGlassPillItem(label: 'Paid', badgeText: '32'),
                    SlidingGlassPillItem(label: 'Closed', badgeText: '14'),
                    SlidingGlassPillItem(label: 'Inactive', badgeText: '7'),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Closed'));
    await tester.pumpAndSettle();
    expect(index, 2);
    for (final label in [
      'Collect',
      'Paid',
      'Closed',
      'Inactive',
      '240',
      '32',
      '14',
      '7'
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });
}
