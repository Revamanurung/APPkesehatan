// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:appkesehatan2/main.dart';

void main() {
  testWidgets('App loads and shows Dashboard', (WidgetTester tester) async {
    // Build our app and trigger a frame.
    // Note: Since the app initializes Supabase and SharedPreferences, 
    // a real widget test would require mocking those services.
    // This is a simple smoke test.
    await tester.pumpWidget(const CaloTrackPremiumApp(initialIsDark: false));
    await tester.pump();

    expect(find.text('Kalori Harian'), findsOneWidget);
  });
}
