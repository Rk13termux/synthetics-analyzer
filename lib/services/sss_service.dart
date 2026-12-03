import 'dart:async';
import 'dart:convert';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/deriv_feed.dart';
import '../engine/ssp_engine.dart';

/// Controlador del foreground task (notificación persistente "Centinela SSP activo").
class SspForegroundTask {
  static const String notificationChannelId = 'ssp_centinel';
  static const String notificationChannelName = 'Centinela SSP';
  static const int notificationId = 1;

  final DerivFeedController feedController;
  final SspEngine engine;
  final SspJournal? journal;
  final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();
  bool _isRunning = false;
  StreamSubscription<SspSignal>? _signalSub;
  int _notifSeq = notificationId;

  SspForegroundTask({
    required this.feedController,
    required this.engine,
    this.journal,
  });

  /// Iniciar el foreground task
  Future<void> start() async {
    _isRunning = true;
    await _initNotifications();
    _setupSignalListener();
  }

  Future<void> _initNotifications() async {
    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    await _notifications.initialize(const InitializationSettings(android: androidInit));

    final androidImpl = _notifications
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await androidImpl?.requestNotificationsPermission();
    await androidImpl?.createNotificationChannel(const AndroidNotificationChannel(
      notificationChannelId,
      notificationChannelName,
      description: 'Centinela SSP activo',
      importance: Importance.high,
      playSound: true,
      enableVibration: true,
    ));
  }

  /// Configurar listener de señales del motor SSP
  void _setupSignalListener() {
    _signalSub?.cancel();
    _signalSub = engine.onSignal.listen(onSignalGenerated);
  }

  /// Manejar señal generada por el motor
  void onSignalGenerated(SspSignal signal) {
    // Formato de payload de notificación:
    // "CRASH900 SELL 4/4 | E:17538.5 SL:17592.0 TP:17498.0 | lote 0.32 | vence en 3 velas M5"
    final payload =
        '${signal.symbol} ${signal.direction} ${_formatDouble(signal.entry)} SL:${_formatDouble(signal.sl)} TP:${_formatDouble(signal.tp)} | lote ${_formatDouble(signal.lot)} | vence en ${engine.params.alertWindowBars} velas M5';

    // Guardar en journal
    journal?.addSignal(<String, dynamic>{
      'ts': signal.timestamp,
      'symbol': signal.symbol,
      'tf': signal.timeframe,
      'dir': signal.direction,
      'entry': signal.entry,
      'sl': signal.sl,
      'tp': signal.tp,
      'lot': signal.lot,
      'score': signal.score,
      'smc': signal.smc,
      'locks': signal.locks,
    });

    showNotification(payload);
  }

  /// Mostrar notificación de señal Android real
  Future<void> showNotification(String payload) async {
    const androidDetails = AndroidNotificationDetails(
      notificationChannelId,
      notificationChannelName,
      importance: Importance.high,
      priority: Priority.high,
      playSound: true,
      enableVibration: true,
      ongoing: false,
      showWhen: true,
    );
    await _notifications.show(
      _notifSeq++,
      'SSP Cockpit - Señal',
      payload,
      const NotificationDetails(android: androidDetails),
      payload: payload,
    );
  }

  /// Formatear double de forma consistente
  String _formatDouble(double val) => val.toStringAsFixed(4);

  /// Detener el foreground task
  Future<void> stop() async {
    _isRunning = false;
    await _signalSub?.cancel();
    _signalSub = null;
    await _notifications.cancelAll();
  }

  /// Verificar si el task está corriendo
  bool get isRunning => _isRunning;
}

/// Journal JSONL para persistencia de señales
class SspJournal {
  static const String _prefsKey = 'ssp_journal_jsonl';
  final String _journalPath;
  final List<String> _lines = [];
  int _recordId = 0;
  SharedPreferences? _prefs;

  SspJournal({String? path}) : _journalPath = path ?? 'ssp_journal.jsonl' {
    _init();
  }

  Future<void> _init() async {
    _prefs = await SharedPreferences.getInstance();
    final content = _prefs!.getString(_prefsKey);
    _lines.clear();
    if (content != null && content.isNotEmpty) {
      _lines.addAll(content.split('\n').where((l) => l.isNotEmpty));
    }
    _recordId = _lines.length;
  }

  Future<void> _persist() async {
    final prefs = _prefs ?? await SharedPreferences.getInstance();
    _prefs = prefs;
    await prefs.setString(_prefsKey, _lines.join('\n'));
  }

  /// Ruta del journal
  String get journalPath => _journalPath;

  /// Añadir una señal al journal
  Future<void> addSignal(Map<String, dynamic> signal) async {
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

    _lines.add(json.encode(record));
    await _persist();
  }

  /// Exportar journal para compartir
  Future<String> exportJournal() async {
    return _lines.join('\n');
  }

  /// Obtener todas las señales del journal
  Future<List<Map<String, dynamic>>> getAllSignals() async {
    final records = <Map<String, dynamic>>[];
    for (final line in _lines) {
      if (line.isEmpty) continue;
      try {
        final decoded = json.decode(line);
        if (decoded is Map<String, dynamic>) records.add(decoded);
      } catch (_) {
        // Ignorar líneas mal formateadas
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
    return all
        .where((s) =>
            s.containsKey('resultado_manual') && s['resultado_manual'] == 'EXPIRADA')
        .toList();
  }

  /// Cerrar y guardar
  Future<void> close() async {
    await _persist();
  }
}

/// Gestor de settings (shared_preferences)
class SspSettings {
  static const String appIdKey = 'deriv_app_id';
  static const String symbolsKey = 'monitored_symbols';
  static const String timeframeKey = 'timeframe';
  static const String capitalKey = 'capital';
  static const String riskPctKey = 'risk_pct';

  final SharedPreferences _prefs;

  SspSettings(this._prefs);

  /// Crear instancia obteniendo SharedPreferences
  static Future<SspSettings> create() async {
    final prefs = await SharedPreferences.getInstance();
    return SspSettings(prefs);
  }

  /// ID de aplicación Deriv
  int get appId => _prefs.getInt(appIdKey) ?? 1089;
  set appId(int value) => _prefs.setInt(appIdKey, value);

  /// Símbolos monitoreados (máx 2)
  List<String> get monitoredSymbols =>
      _prefs.getStringList(symbolsKey) ?? ['BOOM1000', 'CRASH1000'];
  set monitoredSymbols(List<String> value) {
    // Limitar a máximo 2
    final limited = value.length > 2 ? value.take(2).toList() : value;
    _prefs.setStringList(symbolsKey, limited);
  }

  /// Temporalidad activa
  String get timeframe => _prefs.getString(timeframeKey) ?? 'M5';
  set timeframe(String value) => _prefs.setString(timeframeKey, value);

  /// Capital
  double get capital => _prefs.getDouble(capitalKey) ?? 100.0;
  set capital(double value) => _prefs.setDouble(capitalKey, value);

  /// Riesgo porcentaje
  double get riskPct => _prefs.getDouble(riskPctKey) ?? 2.0;
  set riskPct(double value) => _prefs.setDouble(riskPctKey, value);

  /// Todos los parámetros SSP engine
  Map<String, dynamic> getAllParams() {
    return {
      'appId': appId,
      'symbols': monitoredSymbols,
      'timeframe': timeframe,
      'capital': capital,
      'riskPct': riskPct,
    };
  }

  /// Guardar parámetros completos
  Future<void> saveAllParams(Map<String, dynamic> params) async {
    if (params['appId'] is int) appId = params['appId'] as int;
    if (params['symbols'] is List) {
      monitoredSymbols = (params['symbols'] as List).cast<String>();
    }
    if (params['timeframe'] is String) {
      timeframe = params['timeframe'] as String;
    }
    if (params['capital'] is num) {
      capital = (params['capital'] as num).toDouble();
    }
    if (params['riskPct'] is num) {
      riskPct = (params['riskPct'] as num).toDouble();
    }
  }
}
