import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:marginalia/main.dart';

void main() {
  testWidgets('Bookshelf shows the title, tabs and add button', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MarginaliaApp());
    await tester.pump();

    expect(find.text('Marginalia'), findsWidgets);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('PDFs'), findsOneWidget);
    expect(find.byIcon(Icons.add), findsOneWidget);
  });
}
