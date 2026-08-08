import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mediasplit_pro/main.dart';

void main() {
  testWidgets('app boots and shows a MaterialApp', (tester) async {
    await tester.pumpWidget(const MediaSplitProApp());
    expect(find.byType(MaterialApp), findsOneWidget);
  });
}
