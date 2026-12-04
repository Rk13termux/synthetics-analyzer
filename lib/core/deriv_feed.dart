import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' show max, min;

/// Configuración del WebSocket de Deriv API v3 (endpoint público de datos de mercado)
class DerivFeedConfig {
  /// ID de aplicación configurable; '1089' por defecto para pruebas. Se envía
  /// como query param en el endpoint publico de Deriv.
  String appId;

  /// API token (PAT/token Deriv). El endpoint publico de datos de mercado no
  /// requiere autorizacion; no se envia al WebSocket.
  String apiToken;

  /// Granularidad de las velas (60=M1, 300=M5, 3600=H1)
  int granularity;

  /// Símbolos a suscribir
  List<String> symbols;

  /// Temporalidad activa
  String timeframe;

  DerivFeedConfig({
    this.appId = '1089',
    this.apiToken = '',
    this.granularity = 300, // M5 por defecto
    required this.symbols,
    this.timeframe = 'M5',
  });
}

/// Estado de conexión del feed
enum FeedConnectionState { disconnected, connecting, connected, reconnecting, error }

/// Modelo de mensaje entrante desde Deriv WS
class DerivMessage {
  final dynamic tick;
  final Map<String, dynamic>? ohlc;
  final String? raw;
  final Map<String, dynamic>? params;
  final int? ts;

  DerivMessage({
    this.tick,
    this.ohlc,
    this.raw,
    this.params,
    this.ts,
  });

  factory DerivMessage.fromJson(Map<String, dynamic> json) {
    return DerivMessage(
      tick: json['tick'],
      ohlc: json['ohlc'] is Map
          ? (json['ohlc'] as Map).cast<String, dynamic>()
          : null,
      raw: json['raw'] as String?,
      params: json['params'] is Map
          ? (json['params'] as Map).cast<String, dynamic>()
          : null,
      ts: _toInt(json['ts']),
    );
  }
}

/// Modelo de vela (OHLC)
class Candle {
  final double open;
  final double high;
  final double low;
  final double close;
  final int openTime;
  final int closeTime;
  final bool isClosed;
  final String? symbol;

  Candle({
    required this.open,
    required this.high,
    required this.low,
    required this.close,
    required this.openTime,
    required this.closeTime,
    this.isClosed = false,
    this.symbol,
  });

  factory Candle.fromJson(Map<String, dynamic> json) {
    final open = _toDouble(json['o'] ?? json['open']);
    final high = _toDouble(json['h'] ?? json['high']);
    final low = _toDouble(json['l'] ?? json['low']);
    final close = _toDouble(json['c'] ?? json['close']);
    final openTime = _toInt(
      json['open_time'] ?? json['ot'] ?? json['openTime'] ?? json['epoch'],
    );
    final closeTime = _toInt(
      json['close_time'] ?? json['ct'] ?? json['closeTime'] ?? json['epoch'],
    );
    final isClosed = json['closed'] == 1 ||
        json['closed'] == true ||
        json['status'] == 'closed';
    final symbol = (json['s'] ?? json['symbol'])?.toString();

    return Candle(
      open: open,
      high: high,
      low: low,
      close: close,
      openTime: openTime,
      closeTime: closeTime,
      isClosed: isClosed,
      symbol: symbol,
    );
  }

  Candle copyWith({
    double? open,
    double? high,
    double? low,
    double? close,
    int? openTime,
    int? closeTime,
    bool? isClosed,
    String? symbol,
  }) {
    return Candle(
      open: open ?? this.open,
      high: high ?? this.high,
      low: low ?? this.low,
      close: close ?? this.close,
      openTime: openTime ?? this.openTime,
      closeTime: closeTime ?? this.closeTime,
      isClosed: isClosed ?? this.isClosed,
      symbol: symbol ?? this.symbol,
    );
  }

  /// Cuerpo de la vela (close - open). Positivo = alcista, negativo = bajista.
  double get body => close - open;

  /// Cuerpo con signo direccional. Equivalente a [body].
  double get bodyDir => close - open;

  /// Rango total de la vela (high - low).
  double get range => high - low;

  /// Mecha superior (high - max(open, close)).
  double get upperWick => high - max(open, close);

  /// Mecha inferior (min(open, close) - low).
  double get lowerWick => min(open, close) - low;

  bool get isAlcista => body > 0;
  bool get isBajista => body < 0;
}

/// Temporalidad disponible (granularidad Deriv en segundos)
class SspTimeframe {
  final String label;
  final String timeframe;
  final int granularity;

  const SspTimeframe(this.label, this.timeframe, this.granularity);
}

/// Temporalidades soportadas
const List<SspTimeframe> kSspTimeframes = [
  SspTimeframe('M1', 'M1', 60),
  SspTimeframe('M2', 'M2', 120),
  SspTimeframe('M3', 'M3', 180),
  SspTimeframe('M5', 'M5', 300),
  SspTimeframe('M10', 'M10', 600),
  SspTimeframe('M15', 'M15', 900),
  SspTimeframe('M30', 'M30', 1800),
  SspTimeframe('H1', 'H1', 3600),
  SspTimeframe('H2', 'H2', 7200),
  SspTimeframe('H4', 'H4', 14400),
  SspTimeframe('H8', 'H8', 28800),
  SspTimeframe('D1', 'D1', 86400),
];

/// Símbolo sintético disponible en Deriv
class DerivSymbol {
  final String symbol;
  final String displayName;
  final String market;
  final String submarket;
  final String exchange;
  final bool isBoom;
  final bool isCrash;

  DerivSymbol({
    required this.symbol,
    required this.displayName,
    this.market = '',
    this.submarket = '',
    this.exchange = '',
    this.isBoom = false,
    this.isCrash = false,
  });

  factory DerivSymbol.fromJson(Map<String, dynamic> json) {
    final symbol = (json['underlying_symbol'] ?? json['symbol'] ?? '').toString();
    final name =
        (json['underlying_symbol_name'] ?? json['display_name'] ?? json['name'] ?? symbol)
            .toString();
    final upper = symbol.toUpperCase();
    return DerivSymbol(
      symbol: symbol,
      displayName: name,
      market: (json['market'] ?? '').toString(),
      submarket: (json['submarket'] ?? json['subgroup'] ?? '').toString(),
      exchange: (json['exchange'] ?? '').toString(),
      isBoom: upper.startsWith('BOOM'),
      isCrash: upper.startsWith('CRASH'),
    );
  }

  bool get isSyntheticBoomCrash => isBoom || isCrash;
}

/// Estado del motor SSP Engine
class SspEngineState {
  /// Última señal generada (modelo SSP_Signal)
  final dynamic lastSignal;

  /// Estado de conexión
  final FeedConnectionState connectionState;

  /// Símbolos suscritos
  final Set<String> subscribedSymbols;

  /// Última señal por símbolo
  final Map<String, dynamic>? lastSignalBySymbol;

  /// Contador de velas desde última señal
  final Map<String, int> barsSinceLastSignal;

  SspEngineState({
    this.lastSignal,
    this.connectionState = FeedConnectionState.disconnected,
    required this.subscribedSymbols,
    this.lastSignalBySymbol,
    Map<String, int>? barsSinceLastSignal,
  }) : barsSinceLastSignal = barsSinceLastSignal ?? {};

  SspEngineState copyWith({
    FeedConnectionState? connectionState,
    Set<String>? subscribedSymbols,
    dynamic lastSignal,
    Map<String, dynamic>? lastSignalBySymbol,
    Map<String, int>? barsSinceLastSignal,
  }) {
    return SspEngineState(
      lastSignal: lastSignal ?? this.lastSignal,
      connectionState: connectionState ?? this.connectionState,
      subscribedSymbols: subscribedSymbols ?? this.subscribedSymbols,
      lastSignalBySymbol: lastSignalBySymbol ?? this.lastSignalBySymbol,
      barsSinceLastSignal:
          barsSinceLastSignal ?? Map.from(this.barsSinceLastSignal),
    );
  }
}

/// Controlador principal del feed WebSocket (Deriv API v3, conexión real)
class DerivFeedController {
  final DerivFeedConfig config;

  /// URL del WebSocket público de Deriv API v3 (si no se pasa, se construye con [config.appId])
  final String? wsUrl;

  WebSocket? _ws;
  Timer? _keepaliveTimer;
  Timer? _reconnectTimer;
  int _reconnectAttempts = 0;
  bool _manuallyDisconnected = false;

  SspEngineState _state = SspEngineState(subscribedSymbols: {});

  final Map<String, List<Candle>> _symbolCandles = {};
  final List<Candle> _candleBuffer = <Candle>[];
  final Map<String, int> _openTimeBySymbol = {};
  final Map<String, Candle> _lastCandleBySymbol = {};
  String _lastProcessedSymbol = 'UNKNOWN';
  int _subscribedCount = 0;

  final StreamController<Candle> _closedCandleController =
      StreamController<Candle>.broadcast();
  final StreamController<Candle> _liveCandleController =
      StreamController<Candle>.broadcast();
  final StreamController<SspEngineState> _stateController =
      StreamController<SspEngineState>.broadcast();
  final StreamController<List<DerivSymbol>> _availableSymbolsController =
      StreamController<List<DerivSymbol>>.broadcast();
  final List<DerivSymbol> _availableSymbols = [];

  static const int maxBuffer = 1000;
  static const int maxSymbolCandles = 500;
  static const int maxClosedPerSymbol = 1000;
  static const Duration keepaliveInterval = Duration(seconds: 25);

  DerivFeedController({
    required this.config,
    this.wsUrl,
  });

  /// Estado actual del controlador
  SspEngineState get state => _state;

  /// Stream de cambios de estado de conexión
  Stream<SspEngineState> get stateStream => _stateController.stream;

  /// Stream de velas cerradas (para el motor de análisis)
  Stream<Candle> get closedCandleStream => _closedCandleController.stream;

  /// Stream de velas en formación (vivas, aún no cerradas)
  Stream<Candle> get liveCandleStream => _liveCandleController.stream;

  /// Símbolos Boom/Crash disponibles (Deriv active_symbols)
  List<DerivSymbol> get availableSymbols => List.unmodifiable(_availableSymbols);

  /// Stream de símbolos Boom/Crash disponibles
  Stream<List<DerivSymbol>> get availableSymbolsStream => _availableSymbolsController.stream;

  /// Conectar al WebSocket público de Deriv API v3
  Future<void> connect() async {
    _manuallyDisconnected = false;
    _reconnectTimer?.cancel();

    _setState(_state.copyWith(connectionState: FeedConnectionState.connecting));

    try {
      final socket = await WebSocket.connect(
        wsUrl ??
            'wss://api.derivws.com/trading/v1/options/ws/public?app_id=${config.appId}',
      );
      _ws = socket;
      _reconnectAttempts = 0;

      socket.listen(
        _onData,
        onError: _onWsError,
        onDone: _onWsDone,
        cancelOnError: false,
      );

      _setState(_state.copyWith(
        connectionState: FeedConnectionState.connected,
        subscribedSymbols: _subscribedSymbols(),
      ));
      _subscribedCount = 0;
      _requestActiveSymbols();
      await _subscribeSymbols();
      _startKeepalive();
    } catch (e) {
      _setState(_state.copyWith(connectionState: FeedConnectionState.error));
      _scheduleReconnect();
    }
  }

  Set<String> _subscribedSymbols() {
    return _symbolCandles.keys.toSet();
  }

  void _setState(SspEngineState newState) {
    _state = newState;
    if (!_stateController.isClosed) _stateController.add(_state);
  }

  void _onData(dynamic event) {
    try {
      final decoded = event is String ? jsonDecode(event) : event;
      if (decoded is Map) {
        handleMessage(decoded.cast<String, dynamic>());
      }
    } catch (_) {
      // Ignorar mensajes no JSON
    }
  }

  void _onWsError(Object error) {
    _setState(_state.copyWith(connectionState: FeedConnectionState.error));
    _scheduleReconnect();
  }

  void _onWsDone() {
    _ws = null;
    if (!_manuallyDisconnected) {
      _setState(_state.copyWith(connectionState: FeedConnectionState.reconnecting));
      _scheduleReconnect();
    } else {
      _setState(_state.copyWith(connectionState: FeedConnectionState.disconnected));
    }
  }

  /// Manejo de mensaje entrante desde el WebSocket
  void handleMessage(Map<String, dynamic> event) {
    final msgType = event['msg_type']?.toString();

    switch (msgType) {
      case 'ohlc':
        final ohlc = event['ohlc'];
        if (ohlc is Map) {
          _processOhlc(ohlc.cast<String, dynamic>());
        }
        break;
      case 'candles':
        _processCandlesHistory(event);
        break;
      case 'tick':
        _processTick(event);
        break;
      case 'history':
        // Respuesta de historial de ticks (style: ticks); no aplica para velas
        break;
      case 'success':
      case 'auth':
      case 'info':
        // Respuestas de control / autenticación: no requieren acción directa
        break;
      case 'pong':
        // keepalive ok
        break;
      case 'subscribe':
        // confirmación de suscripción
        break;
      case 'active_symbols':
        _processActiveSymbols(event);
        break;
      case 'error':
        _setState(_state.copyWith(connectionState: FeedConnectionState.error));
        break;
      default:
        // ignorar
        break;
    }
  }

  /// Resolver el símbolo a partir del mensaje, con fallback al último procesado.
  String _resolveSymbol(Map<String, dynamic> event, {String? fallback}) {
    String? sym;
    final direct = event['symbol'] ?? event['s'] ?? event['underlying_symbol'];
    sym = direct?.toString();
    if (sym == null || sym.isEmpty) {
      final ohlc = event['ohlc'];
      if (ohlc is Map) {
        sym = (ohlc['symbol'] ?? ohlc['s'] ?? ohlc['name'])?.toString();
      }
    }
    if (sym == null || sym.isEmpty) {
      final tick = event['tick'];
      if (tick is Map) {
        sym = (tick['symbol'] ?? tick['s'] ?? tick['name'])?.toString();
      }
    }
    if (sym == null || sym.isEmpty) {
      final echo = event['echo_req'];
      if (echo is Map) {
        final t = echo['ticks_history']?.toString();
        if (t != null && t.isNotEmpty) sym = t;
      }
    }
    final resolved = (sym == null || sym.isEmpty) ? (fallback ?? 'UNKNOWN') : sym;
    _lastProcessedSymbol = resolved;
    return resolved;
  }

  /// Procesar mensaje OHLC (vela)
  void _processOhlc(Map<String, dynamic> ohlc) {
    final symbol = _resolveSymbol(ohlc, fallback: _lastProcessedSymbol);
    final openTime = _toInt(ohlc['open_time'] ?? ohlc['epoch']);

    final candle = Candle.fromJson({
      ...ohlc,
      'symbol': symbol,
      'open_time': openTime,
      'close_time': _toInt(ohlc['close_time'] ?? ohlc['epoch'] ?? openTime),
    });

    // Vela viva
    _emitLive(candle.copyWith(isClosed: false, symbol: symbol));

    final prevOpen = _openTimeBySymbol[symbol];
    final prev = _lastCandleBySymbol[symbol];

    if (prevOpen != null && openTime != prevOpen && prev != null) {
      // La vela anterior se cerró al abrir una nueva
      final closed = prev.copyWith(
        isClosed: true,
        closeTime: openTime,
        symbol: symbol,
      );
      _appendClosed(symbol, closed);
    }

    _openTimeBySymbol[symbol] = openTime;
    _lastCandleBySymbol[symbol] = candle.copyWith(isClosed: false, symbol: symbol);
  }

  /// Procesar histórico inicial `candles`
  void _processCandlesHistory(Map<String, dynamic> event) {
    final symbol = _resolveSymbol(event, fallback: _lastProcessedSymbol);
    final list = event['candles'];
    if (list is! List) return;

    final candles = list
        .whereType<Map>()
        .map((e) => Candle.fromJson(e.cast<String, dynamic>()))
        .toList()
      ..sort((a, b) => a.openTime.compareTo(b.openTime));

    for (var i = 0; i < candles.length; i++) {
      final c = candles[i];
      final isLast = i == candles.length - 1;
      if (isLast) {
        // última vela puede estar en formación
        final live = c.copyWith(isClosed: false, symbol: symbol);
        _lastCandleBySymbol[symbol] = live;
        _openTimeBySymbol[symbol] = c.openTime;
        _emitLive(live);
        _addSymbolCandle(symbol, live);
      } else {
        _appendClosed(symbol, c.copyWith(isClosed: true, symbol: symbol));
      }
    }
  }

  /// Procesar tick para vela viva
  void _processTick(Map<String, dynamic> event) {
    final symbol = _resolveSymbol(event, fallback: _lastProcessedSymbol);
    final tick = event['tick'];
    if (tick is! Map) return;
    final quote = _toDouble(tick['quote']);
    final epoch = _toInt(tick['epoch']);

    final prev = _lastCandleBySymbol[symbol];
    final live = (prev ??
            Candle(
              open: quote,
              high: quote,
              low: quote,
              close: quote,
              openTime: epoch,
              closeTime: epoch,
              symbol: symbol,
            ))
        .copyWith(
      close: quote,
      high: max(prev?.high ?? quote, quote),
      low: min(prev?.low ?? quote, quote),
      closeTime: epoch,
      isClosed: false,
      symbol: symbol,
    );
    _lastCandleBySymbol[symbol] = live;
    _emitLive(live);
  }

  void _emitLive(Candle candle) {
    // actualizar buffer principal
    _candleBuffer.removeWhere((c) =>
        c.symbol == candle.symbol && c.openTime == candle.openTime && !c.isClosed);
    _candleBuffer.add(candle);
    if (_candleBuffer.length > maxBuffer) _candleBuffer.removeAt(0);
    if (!_liveCandleController.isClosed) _liveCandleController.add(candle);

    // Sincronizar también el historial por símbolo (reemplazo por openTime)
    final symKey = candle.symbol ?? '';
    if (symKey.isNotEmpty) {
      final list = _symbolCandles.putIfAbsent(symKey, () => []);
      final idx = list.indexWhere((c) => c.openTime == candle.openTime);
      if (idx >= 0) {
        list[idx] = candle;
      } else {
        list.add(candle);
      }
      final maxLen = candle.isClosed ? maxClosedPerSymbol : maxSymbolCandles;
      if (list.length > maxLen) list.removeAt(0);
    }
  }

  void _appendClosed(String symbol, Candle closed) {
    _candleBuffer.add(closed);
    if (_candleBuffer.length > maxBuffer) _candleBuffer.removeAt(0);
    _addSymbolCandle(symbol, closed);
    if (!_closedCandleController.isClosed) _closedCandleController.add(closed);
  }

  void _addSymbolCandle(String symbol, Candle candle) {
    final list = _symbolCandles.putIfAbsent(symbol, () => []);
    list.add(candle);
    final maxLen = candle.isClosed ? maxClosedPerSymbol : maxSymbolCandles;
    if (list.length > maxLen) list.removeAt(0);
    _subscribedCount = _symbolCandles.length;
  }

  /// Suscribirse a los símbolos configurados (sin límite 2)
  Future<void> _subscribeSymbols() async {
    await _unsubscribeAll();

    final targets = config.symbols.isEmpty ? const ['BOOM1000'] : config.symbols.toList();

    for (final symbol in targets) {
      final subscribeMsg = {
        'ticks_history': symbol,
        'adjust_start_time': 1,
        'count': 1500,
        'end': 'latest',
        'style': 'candles',
        'granularity': config.granularity,
        'subscribe': 1,
      };
      _send(subscribeMsg);
      _symbolCandles.putIfAbsent(symbol, () => []);
      _subscribedCount++;
    }

    _setState(_state.copyWith(subscribedSymbols: _subscribedSymbols()));
  }

  void _requestActiveSymbols() {
    _send({'active_symbols': 'full'});
  }

  void _processActiveSymbols(Map<String, dynamic> event) {
    final list = event['active_symbols'];
    if (list is! List) return;
    _availableSymbols.clear();
    for (final e in list.whereType<Map>()) {
      final s = DerivSymbol.fromJson(e.cast<String, dynamic>());
      if (s.symbol.isEmpty) continue;
      // mostrar Boom/Crash sintéticos
      if (s.isSyntheticBoomCrash) _availableSymbols.add(s);
    }
    _availableSymbols.sort((a, b) => a.symbol.compareTo(b.symbol));
    if (!_availableSymbolsController.isClosed) {
      _availableSymbolsController.add(List.unmodifiable(_availableSymbols));
    }
  }

  /// Desuscribir todos los símbolos
  Future<void> _unsubscribeAll() async {
    _send({'forget_all': 'candles'});
    _send({'forget_all': 'ticks'});
    _symbolCandles.clear();
    _openTimeBySymbol.clear();
    _lastCandleBySymbol.clear();
    _subscribedCount = 0;
  }

  void _send(Map<String, dynamic> msg) {
    final ws = _ws;
    if (ws != null && ws.readyState == WebSocket.open) {
      ws.add(jsonEncode(msg));
    }
  }

  /// Mantener la conexión viva enviando ping
  void _startKeepalive() {
    _keepaliveTimer?.cancel();
    _keepaliveTimer = Timer.periodic(keepaliveInterval, (_) {
      _send({'ping': 1});
    });
  }

  void _scheduleReconnect() {
    if (_manuallyDisconnected) return;
    _reconnectTimer?.cancel();
    final attempt = _reconnectAttempts++;
    final seconds = min(pow2(attempt), 30);
    _setState(_state.copyWith(connectionState: FeedConnectionState.reconnecting));
    _reconnectTimer = Timer(Duration(seconds: seconds), () async {
      await _ws?.close();
      _ws = null;
      await connect();
    });
  }

  int pow2(int n) {
    if (n <= 0) return 1;
    var v = 1;
    for (var i = 0; i < n; i++) {
      v *= 2;
    }
    return v;
  }

  /// Cambiar símbolos activos (multi-selección Boom/Crash) y re-suscribir
  Future<void> setSymbols(List<String> symbols) async {
    config.symbols = symbols.where((s) => s.isNotEmpty).toSet().toList();
    await _subscribeSymbols();
  }

  /// Cambiar temporalidad (granularidad) y re-suscribir
  Future<void> setTimeframe(String timeframe, int granularity) async {
    config.timeframe = timeframe;
    config.granularity = granularity;
    _candleBuffer.clear();
    await _subscribeSymbols();
  }

  /// Suscribirse a un símbolo específico (después de la conexión inicial)
  Future<void> subscribeSymbol(String symbol) async {
    _send({
      'ticks_history': symbol,
      'adjust_start_time': 1,
      'count': 1500,
      'end': 'latest',
      'style': 'candles',
      'granularity': config.granularity,
      'subscribe': 1,
    });
    _symbolCandles.putIfAbsent(symbol, () => []);
    _subscribedCount++;
    _setState(_state.copyWith(subscribedSymbols: _subscribedSymbols()));
  }

  /// Desuscribirse de un símbolo
  Future<void> unsubscribeSymbol(String symbol) async {
    _symbolCandles.remove(symbol);
    _openTimeBySymbol.remove(symbol);
    _lastCandleBySymbol.remove(symbol);
    if (_subscribedCount > 0) _subscribedCount--;
    _setState(_state.copyWith(subscribedSymbols: _subscribedSymbols()));
  }

  /// Obtener las últimas N velas cerradas para un símbolo
  List<Candle> getClosedCandles(String symbol, {int count = 100}) {
    final candles = _symbolCandles[symbol] ?? [];
    final closed = candles.where((c) => c.isClosed).toList();
    return closed.length > count
        ? closed.sublist(closed.length - count)
        : closed;
  }

  /// Obtener la última vela cerrada para un símbolo
  Candle? getLastClosedCandle(String symbol) {
    final candles = _symbolCandles[symbol] ?? [];
    for (int i = candles.length - 1; i >= 0; i--) {
      if (candles[i].isClosed) return candles[i];
    }
    return null;
  }

  /// Obtener la última vela en formación (viva) para un símbolo
  Candle? getLastLiveCandle(String symbol) {
    final candles = _symbolCandles[symbol] ?? [];
    for (int i = candles.length - 1; i >= 0; i--) {
      if (!candles[i].isClosed) return candles[i];
    }
    return null;
  }

  /// Verificar si estamos suscritos a un símbolo
  bool isSubscribed(String symbol) => _symbolCandles.containsKey(symbol);

  /// Obtener cantidad de símbolos suscritos
  int get subscribedCount => _subscribedCount;

  /// Obtener todas las velas (cerradas + vivas) para un símbolo
  List<Candle> getAllCandles(String symbol) => _symbolCandles[symbol] ?? [];

  /// Reconectar
  Future<void> reConnect() async {
    await _ws?.close();
    _ws = null;
    await connect();
  }

  /// Desconectar limpiamente el WebSocket
  Future<void> disconnect() async {
    _manuallyDisconnected = true;
    _keepaliveTimer?.cancel();
    _reconnectTimer?.cancel();
    await _unsubscribeAll();
    await _ws?.close();
    _ws = null;
    _candleBuffer.clear();
    _symbolCandles.clear();
    _subscribedCount = 0;
    _setState(_state.copyWith(
      connectionState: FeedConnectionState.disconnected,
      subscribedSymbols: {},
    ));
  }

  /// Liberar recursos
  Future<void> dispose() async {
    await disconnect();
    await _closedCandleController.close();
    await _liveCandleController.close();
    await _stateController.close();
    await _availableSymbolsController.close();
  }
}

double _toDouble(dynamic v) {
  if (v == null) return 0.0;
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v) ?? 0.0;
  return 0.0;
}

int _toInt(dynamic v) {
  if (v == null) return 0;
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v) ?? 0;
  return 0;
}
