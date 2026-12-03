import 'package:flutter/material.dart';

import 'core/deriv_feed.dart';
import 'engine/ssp_engine.dart';
import 'services/sss_service.dart';
import 'ui/home_page.dart';

/// Punto de entrada de la app SSP Cockpit.
void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Cargar app_id de Deriv guardado en configuración
  final settings = await SspSettings.create();

  final tf = kSspTimeframes.firstWhere(
    (t) => t.timeframe == settings.timeframe,
    orElse: () => kSspTimeframes.firstWhere((t) => t.timeframe == 'M5'),
  );

  final feedController = DerivFeedController(
    config: DerivFeedConfig(
      appId: settings.appId,
      apiToken: settings.apiToken,
      symbols: settings.monitoredSymbols,
      granularity: tf.granularity,
      timeframe: tf.timeframe,
    ),
  );

  final engine = SspEngine(
    params: SymbolParams(),
    monitoredSymbols: feedController.config.symbols,
    timeframe: feedController.config.timeframe,
  );

  final journal = SspJournal();

  final foregroundTask = SspForegroundTask(
    feedController: feedController,
    engine: engine,
    journal: journal,
  );

  // Velas cerradas -> motor SSP (registrar ANTES de connect para no perder histórico inicial)
  feedController.closedCandleStream.listen((candle) {
    engine.addCandleClosed(candle, candle.symbol ?? '');
  });

  // Conectar el feed real a Deriv API v3
  await feedController.connect();
  await foregroundTask.start();

  runApp(SspCockpitApp(
    feedController: feedController,
    engine: engine,
    foregroundTask: foregroundTask,
    journal: journal,
  ));
}

/// Aplicación principal
class SspCockpitApp extends StatelessWidget {
  final DerivFeedController feedController;
  final SspEngine engine;
  final SspForegroundTask foregroundTask;
  final SspJournal journal;

  const SspCockpitApp({
    super.key,
    required this.feedController,
    required this.engine,
    required this.foregroundTask,
    required this.journal,
  });

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SSP Cockpit',
      theme: ThemeData(
        colorSchemeSeed: Colors.blue,
        useMaterial3: true,
        brightness: Brightness.dark,
      ),
      home: HomePage(
        feedController: feedController,
        engine: engine,
        foregroundTask: foregroundTask,
        journal: journal,
      ),
    );
  }
}
