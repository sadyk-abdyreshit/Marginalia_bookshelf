import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:marginalia/main.dart';

void main() {
  testWidgets('Bookshelf shows the title, filters and Add Book button', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MarginaliaApp());
    await tester.pump();

    expect(find.text('Marginalia'), findsWidgets);
    expect(find.text('Reading'), findsOneWidget);
    expect(find.text('Add Book'), findsOneWidget);
  });
}
