import 'package:web_socket_channel/web_socket_channel.dart';
import 'dart:convert';
import 'dart:async';

/// Configuración del WebSocket de Deriv API v3
class DerivFeedConfig {
  /// ID de aplicación configurable; 1089 por defecto para pruebas
  final int appId;
  /// Granularidad de las velas (60=M1, 300=M5, 3600=H1)
  final int granularity;
  /// Símbolos a suscribir (máximo 2)
  final List<String> symbols;
  /// Temporalidad activa
  final String timeframe;

  DerivFeedConfig({
    this.appId = 1089,
    this.granularity = 300, // M5 por defecto
    required this.symbols,
    this.timeframe = 'M5',
  });
}

/// Estado de conexión del feed
enum FeedConnectionState { disconnected, connecting, connected, reconnecting, error }

/// Modelo de mensaje entrante desde Deriv WS
class DerivMessage {
  final String? tick;
  final String? ohlc;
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
      tick: json['tick'] as String?,
      ohlc: json['ohlc'] as String?,
      raw: json['raw'] as String?,
      params: json['params'] as Map<String, dynamic>?,
      ts: json['ts'] as int?,
    );
  }
}

/// Modelo de vela (OHLC)
class Candle {
  final double open;
  final double high;
  final double low;
  final double close;
  final int openTime; // tiempo de apertura en segundos
  final int closeTime; // tiempo de cierre en segundos
  final bool isClosed;

  Candle({
    required this.open,
    required this.high,
    required this.low,
    required this.close,
    required this.openTime,
    required this.closeTime,
    this.isClosed = false,
  });

  factory Candle.fromJson(Map<String, dynamic> json) {
    final open = (json['o'] ?? json['open'] ?? 0.0).toDouble();
    final high = (json['h'] ?? json['high'] ?? 0.0).toDouble();
    final low = (json['l'] ?? json['low'] ?? 0.0).toDouble();
    final close = (json['c'] ?? json['close'] ?? 0.0).toDouble();
    final openTime = (json['open_time'] ?? json['ot'] ?? 0).toInt();
    final closeTime = (json['close_time'] ?? json['ct'] ?? 0).toInt();
    final isClosed = json['closed'] == 1 || json['status'] == 'closed';

    return Candle(
      open: open,
      high: high,
      low: low,
      close: close,
      openTime: openTime,
      closeTime: closeTime,
      isClosed: isClosed,
    );
  }

  double get body => close - open; // positivo = alcista, negativo = bajista
  double get bodyDir => close - open;
  double get range => high - low;
  double get upperWick => high - max(close, open);
  double get lowerWick => min(close, open) - low;
  double get wickRatio => range > 0 ? (upperWick + lowerWick) / range : 0.0;
  double get bodyRatio => range > 0 ? body / range : 0.0;
  bool get isAlcista => body > 0;
  bool get isBajista => body < 0;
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
    required Set<String> subscribedSymbols,
    this.lastSignalBySymbol,
    Map<String, int>? barsSinceLastSignal,
  }) : barsSinceLastSignal = barsSinceLastSignal ?? {};

  SspEngineState copyWith({
    FeedConnectionState? connectionState,
    Set<String>? subscribedSymbols,
    dynamic? lastSignal,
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

/// Controlador principal del feed WebSocket
class DerivFeedController {
  final DerivFeedConfig config;
  WebSocketChannel? _channel;
  SspEngineState _state = SspEngineState(
    subscribedSymbols: {},
  );
  Timer? _keepaliveTimer;
  Timer? _reconnectTimer;
  final List<Candle> _candleBuffer = {}; // buffer de velas recientes (últas N)
  final Map<String, List<Candle>> _symbolCandles = {};
  int _barsSinceLastClose = 0;
  bool _firstCandleReceived = false;
  int _subscribedCount = 0;

  DerivFeedController({
    required this.config,
  });

  /// Estado actual del controlador
  SspEngineState get state => _state;

  /// Stream de velas cerradas (para el motor de análisis)
  Stream<Candle> get closedCandleStream {
    // Retornamos velas del buffer que estén cerradas
    return Stream.periodic(const Duration(milliseconds: 100)).asyncMap(
      (_) async* {
        // Recorrer buffer en reverse para encontrar la primera cerrada
        for (int i = _candleBuffer.length - 1; i >= 0; i--) {
          final c = _candleBuffer[i];
          if (c.isClosed) {
            yield c;
            return;
          }
        }
        yield null; // ninguna cerrada aún
      },
    ).where((c) => c != null).map((c) => c!);
  }

  /// Stream de velas en formación (vivas, aún no cerradas)
  Stream<Candle> get liveCandleStream {
    return Stream.periodic(const Duration(milliseconds: 100)).asyncMap(
      (_) async* {
        for (int i = _candleBuffer.length - 1; i >= 0; i--) {
          final c = _candleBuffer[i];
          if (!c.isClosed) {
            yield c;
            return;
          }
        }
        yield null;
      },
    ).where((c) => c != null).map((c) => c!);
  }

  /// Conectar al WebSocket público de Deriv API v3
  Future<void> connect() async {
    // Deriv API v3 WebSocket pública (datos de mercado sin autenticación)
    final uri =
        'wss://ws.derivws.com/websockets/v3?app_id=${config.appId}';
    _state = _state.copyWith(connectionState: FeedConnectionState.connecting);

    try {
      _channel = WebSocketChannel.connect(Uri.parse(uri));
      await _channel?.ready;

      // Escuchar mensajes entrantes
      _channel!.stream.listen(_handleMessage,
          onError: _handleError, onDone: _handleDone);

      // Suscribirse a los símbolos configurados (máximo 2)
      await _subscribeSymbols();

      _state = _state.copyWith(connectionState: FeedConnectionState.connected);
      _firstCandleReceived = false;
      _barsSinceLastClose = 0;
      _subscribedCount = config.symbols.length;

      // Iniciar keepalive: ping cada 25s
      _startKeepalive();

      // ignore: avoid_print
      print('${DateTime.now().toIso8601String()} - DerivFeed: Conectado con app_id=${config.appId}';
    } catch (e) {
      _state =
          _state.copyWith(connectionState: FeedConnectionState.error);
      // ignore: avoid_print
      print('${DateTime.now().toIso8601String()} - DerivFeed: Error al conectar: $e';
      reConnect();
    }
  }

  /// Suscribirse a los símbolos configurados
  Future<void> _subscribeSymbols() async {
    if (_channel == null) return;

    // Limpiamos suscripciones previas primero
    await _unsubscribeAll();

    // Suscribirse a cada símbolo (máximo 2 por la regla de Deriv)
    for (int i = 0; i < config.symbols.length && i < 2; i++) {
      final symbol = config.symbols[i];
      final subscribeMsg = {
        'ticks_history': symbol,
        'adjust_start_time': 1,
        'count': 1500,
        'end': 'latest',
        'style': 'candles',
        'granularity': config.granularity,
        'subscribe': 1,
      };

      _channel!.sink.add(json.encode(subscribeMsg));
      // Inicializar buffer de velas por símbolo
      if (!_symbolCandles.containsKey(symbol)) {
        _symbolCandles[symbol] = [];
      }
      _subscribedCount++;
    }

    // Si no hay símbolos, suscrito al predeterminado
    if (config.symbols.isEmpty) {
      final defaultSymbol = 'BOOM1000'; // o CRASH1000 por defecto
      final subscribeMsg = {
        'ticks_history': defaultSymbol,
        'adjust_start_time': 1,
        'count': 1500,
        'end': 'latest',
        'style': 'candles',
        'granularity': config.granularity,
        'subscribe': 1,
      };
      _channel!.sink.add(json.encode(subscribeMsg));
      if (!_symbolCandles.containsKey(defaultSymbol)) {
        _symbolCandles[defaultSymbol] = [];
      }
      _subscribedCount++;
    }
  }

  /// Desuscribir todos los símbolos
  Future<void> _unsubscribeAll() async {
    if (_channel == null) return;

    for (final symbol in _symbolCandles.keys) {
      final unsubscribeMsg = {
        'ticks_history': symbol,
        'adjust_start_time': 1,
        'count': 0,
        'end': 'latest',
        'style': 'candles',
        'granularity': config.granularity,
        'subscribe': 0,
      };
      _channel!.sink.add(json.encode(unsubscribeMsg));
    }
    _symbolCandles.clear();
    _subscribedCount = 0;
  }

  /// Desuscribir un símbolo específico
  Future<void> unsubscribeSymbol(String symbol) async {
    if (_channel == null) return;

    final unsubscribeMsg = {
      'ticks_history': symbol,
      'adjust_start_time': 1,
      'count': 0,
      'end': 'latest',
      'style': 'candles',
      'granularity': config.granularity,
      'subscribe': 0,
    };
    _channel!.sink.add(json.encode(unsubscribeMsg));

    if (_symbolCandles.containsKey(symbol)) {
      _symbolCandles.remove(symbol);
    }
    _subscribedCount = _channel == null ? 0 : _subscribedCount - 1;
  }

  /// Manejo de mensaje entrante desde el WebSocket
  void _handleMessage(dynamic event) {
    final message = DerivMessage.fromJson(event as Map<String, dynamic>);

    // Manejar datos de tick (precio en tiempo real)
    if (message.tick != null) {
      _updateLiveTick(message.tick!);
    }

    // Manejar velas OHLC
    if (message.ohlc != null) {
      _processOhlcMessage(message.ohlc as Map<String, dynamic>);
    }

    // Manejar parámetros diversos (subscribe confirm, ping/pong, etc.)
    if (message.params != null) {
      _handleParams(message.params!);
    }
  }

  /// Procesar mensaje OHLC (vela)
  void _processOhlcMessage(Map<String, dynamic> ohlc) {
    final symbol = ohlc['s'] as String? ?? 'UNKNOWN';
    final candle = Candle.fromJson(ohlc);

    // Añadir al buffer principal
    _candleBuffer.add(candle);
    // Mantener solo las últimas N velas (para memoria finito)
    final maxBuffer = 1000;
    if (_candleBuffer.length > maxBuffer) {
      _candleBuffer.removeAt(0);
    }

    // Añadir al buffer por símbolo
    if (!_symbolCandles.containsKey(symbol)) {
      _symbolCandles[symbol] = [];
    }
    _symbolCandles[symbol]!.add(candle);
    final maxSymbolCandles = 500;
    if (_symbolCandles[symbol]!.length > maxSymbolCandles) {
      _symbolCandles[symbol]!.removeAt(0);
    }

    // Lógica de detección de cierre de vela
    _checkAndEmitClosedCandle(candle, symbol);
  }

  /// Verificar y emitir vela cerrada cuando corresponde
  void _checkAndEmitClosedCandle(Candle newCandle, String symbol) {
    // Caso 1: Si el open_time de la nueva vela es diferente al de la primera en buffer,
    // significa que la primera vela se cerró y abrió una nueva
    if (_candleBuffer.length >= 2) {
      final firstCandle = _candleBuffer.first;
      final secondCandle = _candleBuffer[1];

      // Si el open_time cambió, la vela anterior se cierra
      if (firstCandle.openTime != secondCandle.openTime &&
          !firstCandle.isClosed) {
        firstCandle.isClosed = true;
        _onCandleClosed(firstCandle, symbol);
      }
    }

    // Caso 2: Marcar la vela en formación como no cerrada por defecto
    // La vela recién llegada es "viva" hasta que llegue la siguiente
    newCandle.isClosed = false;

    // Señalizar que hay nueva vela (para UI)
    // newCandleAvailable?.call(newCandle);
  }

  /// Callback cuando una vela se cierra oficialmente
  void _onCandleClosed(Candle closedCandle, String symbol) {
    _barsSinceLastClose++;
    // _onCandleClosedStream?.call(closedCandle, symbol);

    // Mantener historial de velas cerradas por símbolo
    if (!_symbolCandles.containsKey(symbol)) {
      _symbolCandles[symbol] = [];
    }
    _symbolCandles[symbol]!.add(closedCandle);
    // Mantener solo velas cerradas relevantes (últimas 200)
    final maxClosed = 200;
    if (_symbolCandles[symbol]!.length > maxClosed) {
      _symbolCandles[symbol]!.removeAt(0);
    }

    // emitir al motor SSP: agregar esta vela al procesamiento
    // final result = sspEngine.onCandleClosed(closedCandle, symbol);
    // addCandleClosed?.call(result);
  }

  /// Manejar parámetros del mensaje (subscribe, ping, pong, connect, etc.)
  void _handleParams(Map<String, dynamic> params) {
    final type = params['type'] as String? ?? '';

    switch (type) {
      case 'send':
        // Confirmación de suscripción exitosa
        final subscribeId = params['id'] as int?;
        // ignore: avoid_print
        print('${DateTime.now().toIso8601String()} - DerivFeed: Suscripción confirmada (id=$subscribeId)';
        break;

      case 'pong':
        // Respuesta al ping - restablecer contador de reconexión
        _resetReconnectTimer();
        break;

      case 'connect':
        // Conexión establecida al nivel de WS
        break;

      case 'subscribed':
        // Ya estamos suscritos a este símbolo
        break;

      default:
        // ignore: avoid_print
        // print('${DateTime.now().toIso8601String()} - DerivFeed: Parámetro desconocido: $type';
        break;
    }
  }

  /// Mantener la conexión viva enviando ping cada 25 segundos
  void _startKeepalive() {
    _keepaliveTimer?.cancel();
    _keepaliveTimer = Timer.periodic(const Duration(seconds: 25), (_) {
      if (_channel != null && _channel!.ready) {
        _channel!.sink.add(json.encode({'ping': 1}));
        // ignore: avoid_print
        // print('${DateTime.now().toIso8601String()} - DerivFeed: Ping enviado';
      }
    });
  }

  /// Reiniciar el temporizador de reconexión exponencial
  void _resetReconnectTimer() {
    // La regla es backoff: 1, 2, 4, 8, 16, 30s máximo
    // Al recibir pong, reiniciamos el contador de intentos fallidos
  }

  /// Reconectar con backoff exponencial (1, 2, 4, 8, 16, 30s máx)
  void reConnect() {
    _reconnectTimer?.cancel();

    _reconnectTimer = Timer.periodic(const Duration(seconds: 1), (_) async {
      // Intentar reconectar después de 1 segundo
      // ignore: avoid_print
      // print('${DateTime.now().toIso8601String()} - DerivFeed: Intentando reconexión...';
      try {
        await connect();
        _reconnectTimer?.cancel();
      } catch (e) {
        // ignore: avoid_print
        // print('${DateTime.now().toIso8601String()} - DerivFeed: Reconexión fallida: $e';
      }
    });
  }

  /// Suscribirse a un símbolo específico (después de la conexión inicial)
  Future<void> subscribeSymbol(String symbol) async {
    if (_channel == null || !_channel!.ready) {
      // ignore: avoid_print
      print('${DateTime.now().toIso8601String()} - DerivFeed: WS no conectado, no se puede Suscribir a $symbol');
      return;
    }

    final subscribeMsg = {
      'ticks_history': symbol,
      'adjust_start_time': 1,
      'count': 1500,
      'end': 'latest',
      'style': 'candles',
      'granularity': config.granularity,
      'subscribe': 1,
    };

    _channel!.sink.add(json.encode(subscribeMsg));

    // Inicializar buffer si no existe
    if (!_symbolCandles.containsKey(symbol)) {
      _symbolCandles[symbol] = [];
    }
    _subscribedCount++;
  }

  /// Desuscribirse de un símbolo
  Future<void> unsubscribeSymbol(String symbol) async {
    if (_channel == null) return;

    final unsubscribeMsg = {
      'ticks_history': symbol,
      'adjust_start_time': 1,
      'count': 0,
      'end': 'latest',
      'style': 'candles',
      'granularity': config.granularity,
      'subscribe': 0,
    };
    _channel!.sink.add(json.encode(unsubscribeMsg));

    if (_symbolCandles.containsKey(symbol)) {
      _symbolCandles.remove(symbol);
    }
    if (_subscribedCount > 0) {
      _subscribedCount--;
    }
  }

  /// Obtener las últimas N velas cerradas para un símbolo
  List<Candle> getClosedCandles(String symbol, {int count = 100}) {
    final candles = _symbolCandles[symbol] ?? [];
    // Filtrar solo las cerradas y tomar las últimas N
    final closed = candles.where((c) => c.isClosed).toList();
    return closed.length > count
        ? closed.sublist(closed.length - count)
        : closed;
  }

  /// Obtener la última vela cerrada para un símbolo
  Candle? getLastClosedCandle(String symbol) {
    final candles = _symbolCandles[symbol] ?? [];
    // Buscar desde el final hacia el principio
    for (int i = candles.length - 1; i >= 0; i--) {
      if (candles[i].isClosed) {
        return candles[i];
      }
    }
    return null;
  }

  /// Obtener la última vela en formación (viva) para un símbolo
  Candle? getLastLiveCandle(String symbol) {
    final candles = _symbolCandles[symbol] ?? [];
    // Buscar desde el final hacia el principio
    for (int i = candles.length - 1; i >= 0; i--) {
      if (!candles[i].isClosed) {
        return candles[i];
      }
    }
    return null;
  }

  /// Verificar si estamos suscritos a un símbolo
  bool isSubscribed(String symbol) {
    return _symbolCandles.keys.contains(symbol);
  }

  /// Obtener cantidad de símbolos suscritos
  int get subscribedCount => _subscribedCount;

  /// Obtener todas las velas (cerradas + vivas) para un símbolo
  List<Candle> getAllCandles(String symbol) {
    return _symbolCandles[symbol] ?? [];
  }

  /// Desconectar limpiamente el WebSocket
  void disconnect() {
    _keepaliveTimer?.cancel();
    _reconnectTimer?.cancel();
    _channel?.sink.close();
    _channel = null;
    _state = _state.copyWith(connectionState: FeedConnectionState.disconnected);
    _symbolCandles.clear();
    _subscribedCount = 0;
    // ignore: avoid_print
    print('${DateTime.now().toIso8601String()} - DerivFeed: Desconectado limpiamente');
  }
}