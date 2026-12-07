import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/deriv_feed.dart';
import '../../engine/ssp_engine.dart';
import '../../services/sss_service.dart';
import 'settings_page.dart';
import 'chart_page.dart';

/// Configuración SSP - Permite ingresar app_id manualmente
class SspConfig {
  static const String appIdKey = 'deriv_app_id';

  /// Controlador para el TextField de app_id
  final TextEditingController appIdController;

  /// Valor actual de app_id (numérico o string)
  String currentAppId;

  SspConfig(this.appIdController, this.currentAppId);

  /// Guardar el app_id en shared_preferences
  Future<void> saveAppId() async {
    final raw = appIdController.text.trim();
    final appId = raw.isEmpty ? currentAppId : raw;
    currentAppId = appId;

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(appIdKey, appId);
    await prefs.reload();
  }
}

/// Página principal: SEMÁFORO - muestra locks X/4, score/6, estado del centinela
class HomePage extends StatefulWidget {
  final DerivFeedController feedController;
  final SspEngine engine;
  final SspForegroundTask foregroundTask;
  final SspJournal journal;

  const HomePage({
    super.key,
    required this.feedController,
    required this.engine,
    required this.foregroundTask,
    required this.journal,
  });

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage>
    with SingleTickerProviderStateMixin {
  late FeedConnectionState _connectionState = FeedConnectionState.disconnected;
  late bool _hasActiveSignal = false;
  late double _scoreValue = 0.0;
  late int _smcPoints = 0;
  late bool _pdOk = false;
  double _lastPrice = 0;
  String _lastSymbol = '';
  Candle? _lastCandle;

  @override
  void initState() {
    super.initState();
    // Listener de estado del feed
    _listenToFeed();

    // Listener de señales del engine
    _listenToEngine();
  }

  void _openChart() {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ChartPage(
          feedController: widget.feedController,
          engine: widget.engine,
          foregroundTask: widget.foregroundTask,
        ),
      ),
    );
  }

  void _listenToFeed() {
    // Escuchar estado de conexión
    widget.feedController.stateStream.listen((state) {
      if (!mounted) return;
      setState(() => _connectionState = state.connectionState);
    });

    // Escuchar última vela/precio para mostrar datos en pantalla
    widget.feedController.liveCandleStream.listen((candle) {
      if (!mounted) return;
      setState(() {
        _lastCandle = candle;
        _lastPrice = candle.close;
        _lastSymbol = candle.symbol ?? '';
      });
    });
  }

  void _listenToEngine() {
    // Escuchar señales y estado del engine
    widget.engine.onSignal.listen((signal) {
      if (!mounted) return;
      setState(() {
        _scoreValue = signal.score.toDouble();
        _smcPoints = signal.smc;
        _pdOk = signal.pd == 1;
        _hasActiveSignal = widget.engine.hasActiveSignal;
      });
    });
  }

  /// Construir panel de datos de mercado (último precio / última vela)
  Widget _buildMarketData() {
    final candle = _lastCandle;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.blueGrey.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.blueGrey, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Último precio',
            style: TextStyle(fontSize: 12, color: Colors.grey),
          ),
          Text(
            _lastPrice.toStringAsFixed(4),
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          if (candle != null) ...[
            Text(
              'A: ${candle.open.toStringAsFixed(4)}',
              style: const TextStyle(fontSize: 11, color: Colors.grey),
            ),
            Text(
              'H: ${candle.high.toStringAsFixed(4)}',
              style: const TextStyle(fontSize: 11, color: Colors.grey),
            ),
            Text(
              'L: ${candle.low.toStringAsFixed(4)}',
              style: const TextStyle(fontSize: 11, color: Colors.grey),
            ),
            Text(
              'C: ${candle.close.toStringAsFixed(4)}',
              style: const TextStyle(fontSize: 11, color: Colors.grey),
            ),
          ],
          if (_lastSymbol.isNotEmpty)
            Text(
              _lastSymbol,
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
        ],
      ),
    );
  }

  /// Construir indicador circular de Score (0-10)
  Widget _buildScoreStatus() {
    final score = _scoreValue.toInt();
    final smc = _smcPoints;
    final pd = _pdOk;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.blueGrey.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.blueGrey, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Indicador circular de Score
          Row(
            children: [
              CircularProgressIndicator(
                value: _scoreValue / 10.0,
                strokeWidth: 6,
              ),
              const SizedBox(width: 12),
              Text(
                'Score: $score/10',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // Estado de la ultima evaluacion
          Text(
            _hasActiveSignal ? 'Señal activa' : 'Score $score/10: condiciones insuficientes',
            style: const TextStyle(fontSize: 14, color: Colors.grey),
          ),
          // SMC/3
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'SMC: $smc/3',
                style: const TextStyle(fontSize: 14, color: Colors.grey),
              ),
              // Icono PD
              Icon(
                pd ? Icons.check_circle : Icons.cancel,
                size: 16,
                color: pd ? Colors.green : Colors.red,
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Construir estado del centinela
  Widget _buildCentinelaStatus() {
    final isRunning = widget.foregroundTask.isRunning;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _connectionState == FeedConnectionState.connected
            ? Colors.green.withValues(alpha: 0.1)
            : Colors.red.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border(
          left: _connectionState == FeedConnectionState.connected
              ? const BorderSide(color: Colors.green, width: 3)
              : const BorderSide(color: Colors.red, width: 3),
        ),
      ),
      child: Row(
        children: [
          // Icono centinela
          const Icon(
            Icons.shield,
            size: 20,
            color: Colors.amber,
          ),
          const SizedBox(width: 8),
          // Texto estado
          Text(
            isRunning
                ? 'Centinela activo'
                : 'Centinela detenido',
            style: const TextStyle(
              fontSize: 12,
              color: Colors.grey,
            ),
          ),
          const Spacer(),
          // Botón reconectar si no está conectado
          if (_connectionState != FeedConnectionState.connected)
            TextButton(
              onPressed: () => widget.feedController.connect(),
              child: const Text('Reconectar'),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('SSP Cockpit'),
        actions: [
          // Botón de gráfico
          IconButton(
            icon: const Icon(Icons.candlestick_chart),
            onPressed: _openChart,
            tooltip: 'Gráfico',
          ),
          // Botón de settings
          IconButton(
            icon: const Icon(Icons.settings),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => SettingsPage(
                    feedController: widget.feedController,
                  ),
                ),
              );
            },
            tooltip: 'Configuración',
          ),
        ],
      ),
      body: Column(
        children: [
          // Datos de mercado (último precio / última vela)
          _buildMarketData(),
          // Indicador circular de Score
          _buildScoreStatus(),
          // Estado del centinela
          _buildCentinelaStatus(),
          // Botón descartar/ver señal
          if (_scoreValue.toInt() >= 7)
            Padding(
              padding: const EdgeInsets.all(8.0),
              child: ElevatedButton.icon(
                onPressed: () {
                  // Mostrar tarjeta de señal
                },
                icon: const Icon(Icons.remove_circle),
                label: const Text('Descartar señal'),
              ),
            ),
        ],
      ),
      bottomNavigationBar: BottomBar(
        foregroundTask: widget.foregroundTask,
        journal: widget.journal,
      ),
    );
  }
}

/// Barra inferior con botones principales
class BottomBar extends StatelessWidget {
  final SspForegroundTask foregroundTask;
  final SspJournal journal;

  const BottomBar({
    super.key,
    required this.foregroundTask,
    required this.journal,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Padding(
        padding: const EdgeInsets.all(8.0),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            // Botón de exportar journal
            Tooltip(
              message: 'Exportar journal',
              child: ElevatedButton.icon(
                onPressed: () async {
                  await journal.exportJournal();
                  // Compartir o guardar archivo
                },
                icon: const Icon(Icons.download),
                label: const Text('Exportar'),
              ),
            ),
            // Botón de modo discreto
            Tooltip(
              message: 'Modo discreto',
              child: ElevatedButton.icon(
                onPressed: () {
                  // Alternar modo discreto
                },
                icon: const Icon(Icons.remove),
                label: const Text('Discreto'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}