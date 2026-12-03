import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';

import 'package:apksintetico/core/deriv_feed.dart';
import 'package:apksintetico/engine/ssp_engine.dart';
import 'package:apksintetico/services/sss_service.dart';
import 'package:apksintetico/main.dart';

void main() {
  testWidgets('SSP Cockpit smoke test', (WidgetTester tester) async {
    final feedController = DerivFeedController(
      config: DerivFeedConfig(symbols: const ['BOOM1000', 'CRASH1000']),
    );
    final engine = SspEngine(params: SymbolParams());
    final foregroundTask =
        SspForegroundTask(feedController: feedController, engine: engine);
    final journal = SspJournal();

    await tester.pumpWidget(SspCockpitApp(
      feedController: feedController,
      engine: engine,
      foregroundTask: foregroundTask,
      journal: journal,
    ));

    expect(find.byType(MaterialApp), findsOneWidget);
    expect(find.text('SSP Cockpit'), findsOneWidget);
  });
}
