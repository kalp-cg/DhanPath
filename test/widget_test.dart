// DhanPath App - Smoke Tests

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:dhanpath/providers/transaction_provider.dart';
import 'package:dhanpath/providers/theme_provider.dart';
import 'package:dhanpath/screens/splash_screen.dart';
import 'package:dhanpath/main.dart';

void main() {
  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('App launches without crashing', (WidgetTester tester) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => TransactionProvider()),
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ],
        child: const DhanPathApp(),
      ),
    );
    await tester.pump();
    await tester.runAsync(() => GoogleFonts.pendingFonts());
    await tester.pump();
    // App should render without throwing
    expect(find.byType(MaterialApp), findsOneWidget);
    // Should show splash screen initially
    expect(find.byType(SplashScreen), findsOneWidget);
  });

  testWidgets('App has scaffold structure', (WidgetTester tester) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => TransactionProvider()),
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ],
        child: const DhanPathApp(),
      ),
    );
    await tester.pump();
    await tester.runAsync(() => GoogleFonts.pendingFonts());
    await tester.pump();
    // Should find a Scaffold (splash screen has scaffold)
    expect(find.byType(Scaffold), findsOneWidget);
  });
}
