import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fn_concretos/config/connectivity_service.dart';
import 'package:fn_concretos/widgets/connectivity_banner.dart';

void main() {
  testWidgets(
    'ConnectivityBannerOverlay renders inside MaterialApp.builder when offline without Overlay or Row overflow errors',
    (tester) async {
      ConnectivityService.isOnline.value = true;

      await tester.pumpWidget(
        MaterialApp(
          home: const Scaffold(
            body: Center(child: ConnectivityStatusPill()),
          ),
          builder: (context, child) => ConnectivityBannerOverlay(
            child: child ?? const SizedBox.shrink(),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('En línea'), findsOneWidget);

      // Simulate losing internet while on LoginScreen / Scaffold
      ConnectivityService.isOnline.value = false;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Sin conexión a internet'), findsOneWidget);
      expect(find.text('Sin conexión'), findsOneWidget);
      expect(find.text('Reintentar'), findsOneWidget);

      // Dismiss banner cleanly
      await tester.tap(find.byIcon(Icons.close));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Simulate restoring connection
      ConnectivityService.isOnline.value = true;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Conexión a internet restablecida'), findsOneWidget);
      expect(find.text('En línea'), findsOneWidget);

      // Let auto-hide timer finish cleanly before teardown
      await tester.pump(const Duration(milliseconds: 2600));
    },
  );
}
