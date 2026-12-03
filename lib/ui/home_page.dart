import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter/services.dart';
import 'package:wakelock/wakelock.dart';

import '../../core/deriv_feed.dart';
import '../../engine/ssp_engine.dart';
import '../../services/sss_service.dart';

/// Configuración SSP - Permite ingresar app_id manualmente
class SspConfig {
  static const String _appIdKey = 'deriv_app_id';

  /// Controlador para el TextField de app_id
  final TextEditingController _appIdController;

  /// Valor actual de app_id
  int _currentAppId;

  SspConfig(this._appIdController, this._currentAppId);

  /// Obtener el valor actual de app_id
  int get currentAppId => _currentAppId;

  /// Guardar el app_id en shared_preferences
  Future<void> saveAppId() async {
    final prefs = await SspSettings._prefs;
    prefs.setInt(_appIdKey, _currentAppId);
  }
}

/// Página principal: SEMÁFORO - muestra locks X/4, score/6, estado del centinela
class HomePage extends StatefulWidget {
  final DerivFeedController feedController;
  final SspEngine engine;
  final SspForegroundTask foregroundTask;
  final SspJournal journal;

  const HomePage({
    Key? key,
    required this.feedController,
    required this.engine,
    required this.foregroundTask,
    required this.journal,
  }) : super(key: key);

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage>
    with SingleTickerProviderStateMixin {
  late FeedConnectionState _connectionState = FeedConnectionState.disconnected;
  late String _symbol = '---';
  late int _locksCount = 0;
  late double _scoreValue = 0.0;
  late int _smcPoints = 0;
  late bool _pdOk = false;
  late bool _htfUp = false;
  late DateTime _lastSignalTime = DateTime.now();

  @override
  void initState() {
    super.initState();
    // Listener de estado del feed
    _listenToFeed();

    // Listener de señales del engine
    _listenToEngine();

    // Mantener pantalla encendida mientras task está activo
    Wakelock.enable();
  }

  @override
  void dispose() {
    Wakelock.disable();
    super.dispose();
  }

  void _listenToFeed() {
    // Escuchar estado de conexión
    // _feedController.state.listen((state) {
    //   setState(() => _connectionState = state.connectionState);
    // });
  }

  void _listenToEngine() {
    // Escuchar señales y estado del engine
    // _engine.lastSignal.listen((signal) {
    //   setState(() {
    //     _symbol = signal.symbol;
    //     _locksCount = signal.locks;
    //     _scoreValue = signal.score.toDouble();
    //     _smcPoints = signal.smc;
    //     _pdOk = signal.pd == 1;
    //     _lastSignalTime = DateTime.now();
    //   });
    // });
  }

  /// Construir tarjeta de estado (semáforo)
  Widget _buildStatusSemaphore() {
    final locks = _locksCount;
    final score = _scoreValue;
    final smc = _smcPoints;
    final pd = _pdOk;
    final htf = _htfUp;

    // Determinar color del semáforo basado en locks
    final Color semaphoreColor;
    if (locks >= 4) {
      semaphoreColor = Colors.green; // Verde: señal completa
    } else if (locks >= 3) {
      semaphoreColor = Colors.amber; // Amarillo: casi completa
    } else {
      semaphoreColor = Colors.red; // Roja: insuficiente
    }

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: semaphoreColor.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: semaphoreColor, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Semáforo grande
          Row(
            children: [
              // Globo verde (indicador de estado)
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: semaphoreColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              // Texto locks/4
              Text(
                '$locks/4',
                style: TextStyle(
                  color: semaphoreColor,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // Score/6
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Score: $score/6',
                style: const TextStyle(fontSize: 14, color: Colors.grey),
              ),
              // Icono HTF
              Icon(
                _htfUp ? Icons.arrow_upward : Icons.arrow_downward,
                size: 16,
                color: _htfUp ? Colors.green : Colors.red,
              ),
            ],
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
                _pdOk ? Icons.check_circle : Icons.cancel,
                size: 16,
                color: _pdOk ? Colors.green : Colors.red,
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
            ? Colors.green.withOpacity(0.1)
            : Colors.red.withOpacity(0.1),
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
              const Text('Reconectar'),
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
          // Botón de settings
          IconButton(
            icon: const Icon(Icons.settings),
            onPressed: () {
              // Navegar a settings
            },
            tooltip: 'Configuración',
          ),
        ],
      ),
      body: Column(
        children: [
          // Semáforo principal
          Expanded(
            flex: 1,
            child: _buildStatusSemaphore(),
          ),
          // Estado del centinela
          _buildCentinelaStatus(),
          // Botón descartar/ver señal
          if (_locksCount >= 4)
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
    Key? key,
    required this.foregroundTask,
    required this.journal,
  }) : super(key: key);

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
                  final content = await journal.exportJournal();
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