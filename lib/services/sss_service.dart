import 'package:flavor_foreground_task/flavor_foreground_task.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:path_provider/path_provider.dart';
import 'dart:io';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'engine/ssp_engine.dart';
import 'core/deriv_feed.dart';
import 'dart:async';

/// Controlador del foreground task (notificación persistente "🎯 Centinela SSP activo")
class SspForegroundTask {
  static const String _notificationChannelId = 'ssp_centinel';
  static const String _notificationChannelName = 'Centinela SSP';
  static const String _notificationTag = 'ssp_signal';

  final DerivFeedController _feedController;
  final SspEngine _engine;
  final FlutterForegroundTask _foregroundTask;
  final FlutterLocalNotificationsPlugin _notifications;
  bool _isRunning = false;
  bool _isPaused = false;

  SspForegroundTask({
    required DerivFeedController feedController,
    required SspEngine engine,
  })  : _feedController = feedController,
        _engine = engine,
        _foregroundTask = FlutterForegroundTask(),
        _notifications = FlutterLocalNotificationsPlugin();

  /// Iniciar el foreground task con notificación persistente
  Future<void> start() async {
    // Inicializar notificaciones
    await _initNotifications();

    // Solicitar permisos de notificación
    await _requestNotificationPermissions();

    // Configurar el foreground task
    await _configureForegroundTask();

    _isRunning = true;

    // Iniciar el task
    await _foregroundTask.start(
      androidNotification: const AndroidNotificationDetails(
        _notificationChannelId,
        _notificationChannelName,
        importance: Importance.high,
        priority: Priority.high,
        ongoing: true, // mantiene la notification aunque el app esté en segundo plano
        onlyAlertOnce: true,
        showWhen: false, // ocultar timestamp
      ),
      // Callback cuando el task necesita ser mantenido vivo
      onNeedKeepAlive: () async {
        // Aquí retornamos true para decirle al sistema que sigamos trabajando
        return _isRunning;
      },
      // Callback cuando el task es killado
      onTaskRemoved: () async {
        // Cuando el usuario fuerza el cierre desde el gestor de apps
        _isRunning = false;
        // Intentar reconectar o mantener estado
        print('Foreground task removido');
      },
    );

    // Agregar listener de señales del engine
    _setupSignalListener();

    // Agregar listener de estado de conexión
    _setupConnectionListener();
  }

  /// Inicializar configuración de notificaciones
  Future<void> _initNotifications() async {
    const androidDetails = AndroidNotificationDetails(
      _notificationChannelId,
      _notificationChannelName,
      importance: Importance.high,
      priority: Priority.high,
      playSound: false, // sin sonido
      enableVibration: true, // vibración
      showWhen: false,
    );

    const iOSDetails = DarwinNotificationDetails(
      presentAlert: false,
      presentSound: false,
      presentBadge: true,
    );

    await _notifications.resolvePlatformSpecificImplementation()
        .initialize(isAndroid: true, iOSSettings: iOSSettings(
      presentAlert: false,
      presentSound: false,
      presentBadge: false,
    ));

    await _notifications
        .platformSpecifics
        .resolvePlatformSpecificImplementation()
        .initialize(isAndroid: true, iOSSettings: iOSSettings());

    await _notifications.platforms.android.createNotificationChannel(
        androidDetails);
  }

  /// Solicitar permisos de notificación
  Future<void> _requestNotificationPermissions() async {
    // Solicitar permiso en Android 13+
    // En iOS, el usuario será preguntado por el sistema
    final platform = _notifications.resolvePlatformSpecificImplementation();

    if (platform is AndroidFlutterLocalNotificationsPlugin) {
      await platform.requestPermission();
    }
  }

  /// Configurar el foreground task con parámetros SSP
  Future<void> _configureForegroundTask() async {
    // El foreground task se mantiene vivo con la notificación
    // Las actualizaciones de estado vienen del stream del engine
  }

  /// Configurar listener de señales del motor SSP
  void _setupSignalListener() {
    // Escuchar señales generadas por el engine
    // _engine.onSignalGenerated.listen(_onSignalGenerated);
  }

  /// Manejar señal generada por el motor
  void _onSignalGenerated(dynamic signal) {
    // Formato de payload de notificación:
    // "🎯 CRASH900 SELL 4/4 | E:17538.5 SL:17592.0 TP:17498.0 | lote 0.32 | vence en 3 velas M5"
    final symbol = signal.symbol;
    final direction = signal.direction;
    final entry = signal.entry;
    final sl = signal.sl;
    final tp = signal.tp;
    final lot = signal.lot;

    final payload = '🎯 $symbol $direction ${_formatDouble(entry)} SL:${_formatDouble(sl)} TP:${_formatDouble(tp)} | lote $lot | vence en ${_engine.params.alertWindowBars} velas M5';

    // Mostrar notificación
    _showNotification(payload);
  }

  /// Mostrar notificación de señal
  Future<void> _showNotification(String payload) async {
    const androidDetails = AndroidNotificationDetails(
      _notificationChannelId,
      _notificationChannelName,
      importance: Importance.high,
      priority: Priority.high,
      playSound: false,
      enableVibration: true,
      showWhen: false,
    );

    const iOSDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentSound: false,
      presentBadge: false,
    );

    await _notifications.show(
      0,
      '🎯 SSP Cockpit - Señal',
      payload,
      const NotificationDetails(
        android: androidDetails,
        iOS: iOSDetails,
      ),
      payload: payload,
    );
  }

  /// Formatear double de forma consistente
  String _formatDouble(double val) => val.toStringAsFixed(4);

  /// Configurar listener de estado de conexión
  void _setupConnectionListener() {
    // Escuchar cambios de estado del feed
    // _feedController.state.listen((state) {
    //   // Actualizar UI o task state
    // });
  }

  /// Detener el foreground task
  Future<void> stop() async {
    _isRunning = false;
    await _foregroundTask.stop();
    await _notifications.dispose();
  }

  /// Verificar si el task está corriendo
  bool get isRunning => _isRunning;
}

/// Journal JSONL para persistencia de señales
class SspJournal {
  final String _journalPath;
  File? _journalFile;
  int _recordId = 0;

  SspJournal({String? path}) {
    // Usar path_provider para obtener directorio de documents
    _journalPath = path ?? '/data/user/0/com.rk13.apksintentico/journal.jsonl';
    _initFile();
  }

  Future<void> _initFile() async {
    final directory = await getDocumentsDirectory();
    final file = File('${directory.path}/ssp_journal.jsonl');
    _journalFile = file;

    // Crear archivo si no existe
    if (!await file.exists()) {
      await file.writeAsString('[]\n');
    } else {
      // Cargar ID máximo existente
      final content = await file.readAsString();
      final records = content.split('\n').where((line) => line.isNotEmpty);
      if (records.isNotEmpty) {
        final lastRecord = records.last;
        final lastJson = json.decode(lastRecord);
        _recordId = (lastRecord['ts'] as int?) ?? 0;
      }
    }
  }

  /// Añadir una señal al journal
  Future<void> addSignal(Map<String, dynamic> signal) async {
    if (_journalFile == null) return;

    final record = {
      'id': _recordId++,
      'ts': signal['ts'],
      'symbol': signal['symbol'],
      'tf': signal['tf'],
      'dir': signal['dir'],
      'entry': signal['entry'],
      'sl': signal['sl'],
      'tp': signal['tp'],
      'lot': signal['lot'],
      'score': signal['score'],
      'smc': signal['smc'],
      'locks': signal['locks'],
      'engine_version': 'v4.2-port',
    };

    // Agregar al final del archivo (formato JSONL)
    await _journalFile!.writeAsString(
      json.encode(record) + '\n',
      mode: FileMode.append,
    );
  }

  /// Exportar journal para compartir
  Future<String> exportJournal() async {
    if (_journalFile == null) return '';

    final content = await _journalFile!.readAsString();
    return content;
  }

  /// Obtener todas las señales del journal
  Future<List<Map<String, dynamic>>> getAllSignals() async {
    if (_journalFile == null) return [];

    final content = await _journalFile!.readAsString();
    final records = <Map<String, dynamic>>[];

    for (final line in content.split('\n')) {
      if (line.isNotEmpty) {
        try {
          records.add(json.decode(line));
        } catch (e) {
          // Ignorar líneas mal formateadas
        }
      }
    }

    return records;
  }

  /// Buscar señales por símbolo
  Future<List<Map<String, dynamic>>> searchBySymbol(String symbol) async {
    final all = await getAllSignals();
    return all.where((s) => s['symbol'] == symbol).toList();
  }

  /// Buscar señales expiradas
  Future<List<Map<String, dynamic>>> getExpiredSignals() async {
    final all = await getAllSignals();
    return all.where((s) => s.containsKey('resultado_manual') &&
        s['resultado_manual'] == 'EXPIRADA').toList();
  }

  /// Cerrar y guardar
  Future<void> close() async {
    if (_journalFile != null) {
      // El archivo se mantiene abierto para append
      // No es necesario cerrar explícitamente en modo append
    }
  }
}

/// Gestor de settings (shared_preferences)
class SspSettings {
  static const String _appIdKey = 'deriv_app_id';
  static const String _symbolsKey = 'monitored_symbols';
  static const String _timeframeKey = 'timeframe';
  static const String _capitalKey = 'capital';
  static const String _riskPctKey = 'risk_pct';

  final SharedPreferences _prefs;

  SspSettings(this._prefs);

  /// ID de aplicación Deriv
  int get appId => _prefs.getInt(_appIdKey) ?? 1089;
  set appId(int value) => _prefs.setInt(_appIdKey, value);

  /// Símbolos monitoreados (máx 2)
  List<String> get monitoredSymbols =>
      _prefs.getStringList(_symbolsKey) ?? ['BOOM1000', 'CRASH1000'];
  set monitoredSymbols(List<String> value) {
    // Limitar a máximo 2
    final limited = value.length > 2 ? value.take(2).toList() : value;
    _prefs.setStringList(_symbolsKey, limited);
  }

  /// Temporalidad activa
  String get timeframe => _prefs.getString(_timeframeKey) ?? 'M5';
  set timeframe(String value) => _prefs.setString(_timeframeKey, value);

  /// Capital
  double get capital => _prefs.getDouble(_capitalKey) ?? 100.0;
  set capital(double value) => _prefs.setDouble(_capitalKey, value);

  /// Riesgo porcentaje
  double get riskPct => _prefs.getDouble(_riskPctKey) ?? 2.0;
  set riskPct(double value) => _prefs.setDouble(_riskPctKey, value);

  /// Todos los parámetros SSP engine
  Map<String, dynamic> getAllParams() {
    // Retornar todos los parámetros almacenados
    return {
      'appId': appId,
      'symbols': monitoredSymbols,
      'timeframe': timeframe,
      'capital': capital,
      'riskPct': riskPct,
      // Los demás parámetros se cargarían desde defaults o persisted individualmente
    };
  }

  /// Guardar parámetros completos
  Future<void> saveAllParams(Map<String, dynamic> params) async {
    appId = params['appId'] as int?;
    monitoredSymbols = (params['symbols'] as List?) ?? ['BOOM1000', 'CRASH1000'];
    timeframe = params['timeframe'] as String?;
    capital = params['capital'] as double?;
    riskPct = params['riskPct'] as double?;
    // Guardar parámetros adicionales individualmente si es necesario
  }
}