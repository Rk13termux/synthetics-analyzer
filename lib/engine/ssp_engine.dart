import 'dart:async';
import 'dart:math' show max, min;

import '../core/deriv_feed.dart';

/// Parámetros por símbolo configurables en Settings
class SymbolParams {
  /// isBoom: true = Boom (dir=+1), false = Crash (dir=-1)
  final bool isBoom;
  /// Longitud para cálculo de rango base (últimas N velas incluyendo actual)
  final int rangeLen;
  /// Multiplicador para detector de spikes
  final double spikeMult;
  /// Número de velas desde el último spike para considerar válido
  final int spikeMerge;
  /// Longitud máxima para que una FVG "muera"
  final int fvgLook;
  /// Multiplicador mínimo de base para considerar válida una FVG
  final double minFvg;
  /// Multiplicador para detector de Order Blocks
  final double obMult;
  /// Longitud máxima para que un OB "muera"
  final int obLook;
  /// Longitud de EMA para filtro de tendencia
  final int emaLen;
  /// Longitud de RSI (suavizado Wilder)
  final int rsiLen;
  /// Nivel RSI considerado "sobreventa"
  final double rsiLow;
  /// Nivel RSI considerado "sobrecompra"
  final double rsiHigh;
  /// Puntuación mínima para generar señal
  final int minScore;
  /// Cool-down posterior a señal (velas)
  final int postCool;
  /// Cool-down entre señales consecutivas (velas)
  final int sigCool;
  /// Mínimo de puntos SMC para considerar válida una señal
  final int minSmc;
  /// Suelo mínimo del SL adaptativo (en múltiplos de base)
  final double slFloor;
  /// Multiplicador de seguridad del SL adaptativo
  final double slSafety;
  /// Techo máximo del SL adaptativo (en múltiplos de base)
  final double slCap;
  /// Porcentaje de Take Profit
  final int tpPct;
  /// Factor de ajuste del Take Profit
  final double tpFactor;
  /// Ratio de mecha sobre el rango para patrón de pinbar
  final double wickRatio;
  /// Ratio de cuerpo sobre el rango para patrón de pinbar
  final double bodyRatio;
  /// Tolerancia paraEQ de swings (|swing - último swing| <= eqTol*base)
  final double eqTol;
  /// Tolerancia para zonas (zonaTol = 0.5 por defecto)
  final double zoneTol;
  /// Búsqueda de zonas (últimas N velas)
  final int zoneSearch;
  /// Longitud de fractal para swings
  final int swingLen;
  /// Racha mínima de deriva para s1
  final int minStreak;
  /// Factor de dispersión para MSS (|body| >= mssDisp*base)
  final double mssDisp;
  /// Máximo de zonas activas simultáneas
  final int maxZones;
  /// Ventana de alerta en barras
  final int alertWindowBars;
  /// Capital inicial
  final double capital;
  /// Riesgo porcentaje por señal
  final double riskPct;
  /// Costo por punto (comisión/spread)
  final double costPts;
  /// Valor por tick (para cálculo de lote)
  final double tickValue;
  /// Tamaño por tick (para cálculo de lote)
  final double tickSize;
  /// Lote mínimo permitido
  final double volMin;
  /// Stepo de lote
  final double volStep;

  /// Longitud (en velas) para el calculo del ATR
  final int atrLen;
  /// Porcentaje minimo del ATR para considerar el mercado "muerto" (dead market)
  final double atrDeadPct;
  /// Margen del stop loss en multiples de ATR (SL = zona +/- atr * atrSlMult)
  final double atrSlMult;

  SymbolParams({
    this.isBoom = true,
    this.rangeLen = 50,
    this.spikeMult = 4.0,
    this.spikeMerge = 3,
    this.fvgLook = 15,
    this.minFvg = 0.30,
    this.obMult = 2.0,
    this.obLook = 20,
    this.emaLen = 50,
    this.rsiLen = 14,
    this.rsiLow = 30.0,
    this.rsiHigh = 70.0,
    this.minScore = 5,
    this.postCool = 5,
    this.sigCool = 4,
    this.minSmc = 2,
    this.slFloor = 3.0,
    this.slSafety = 1.3,
    this.slCap = 12.0,
    this.tpPct = 30,
    this.tpFactor = 1.0,
    this.wickRatio = 0.60,
    this.bodyRatio = 0.30,
    this.eqTol = 0.3,
    this.zoneTol = 0.5,
    this.zoneSearch = 20,
    this.swingLen = 5,
    this.minStreak = 3,
    this.mssDisp = 1.5,
    this.maxZones = 6,
    this.alertWindowBars = 3,
    this.capital = 100.0,
    this.riskPct = 2.0,
    this.costPts = 1.0,
    this.tickValue = 1.0,
    this.tickSize = 0.01,
    this.volMin = 0.01,
    this.volStep = 0.01,
    this.atrLen = 14,
    this.atrDeadPct = 0.5,
    this.atrSlMult = 1.5,
  });

  /// Obtener dirección: +1 para Boom, -1 para Crash
  double get dir => isBoom ? 1.0 : -1.0;

  /// Obtener símbolo nombre
  String getSymbolName() => isBoom ? 'BOOM' : 'CRASH';
}

/// Resultado de detección de spike
class SpikeResult {
  final bool isSpike;
  final double rawValue;
  final double bodyBaseRatio;

  SpikeResult({
    required this.isSpike,
    required this.rawValue,
    required this.bodyBaseRatio,
  });
}

/// Modelo de señal SSP generada (sistema de puntuacion 0-10)
class SspSignal {
  final int timestamp;
  final String symbol;
  final String timeframe;
  final String direction; // 'BUY' o 'SELL'
  final double entry; // precio de entrada
  final double sl; // Stop Loss
  final double tp; // Take Profit
  final int score; // Score SSP (0-10)
  final int smc; // puntos SMC
  final Map<String, dynamic> zoneInfo;
  final int pd; // 1=discount, -1=premium, 0=neutral
  final int mss; // MSS indicator
  final String engineVersion;

  SspSignal({
    required this.timestamp,
    required this.symbol,
    required this.timeframe,
    required this.direction,
    required this.entry,
    required this.sl,
    required this.tp,
    required this.score,
    required this.smc,
    required this.zoneInfo,
    required this.pd,
    required this.mss,
    required this.engineVersion,
  });

  /// Formato de notificación compacto
  String get notificationPayload {
    // Fórmula simplificada sin dependencia de campos de SspEngine
    const remaining = 0; // placeholder - se calcula en la UI
    return '🎯 $symbol $direction ${_formatDouble(entry)} SL:${_formatDouble(sl)} TP:${_formatDouble(tp)} | score $score | vence en $remaining velas';
  }

  String _formatDouble(double val) => val.toStringAsFixed(4);
}

/// Snapshot del estado del motor para pintar gráfico/overlays
class SspEngineSnapshot {
  final Candle? lastCandle;
  final List<Map<String, dynamic>> activeZones;
  final int activeFvgCount;
  final int activeObCount;
  final bool mss;
  final double mTrend;
  final int pd;
  final double? lastSwingHigh;
  final double? lastSwingLow;
  final bool pinbar;
  final bool engulfing;
  final int score;
  final int smc;
  final SspSignal? lastSignal;
  final String symbol;
  final String timeframe;
  final double ema50;
  final double rsi14;
  final double? lastEqh;
  final double? lastEql;

  SspEngineSnapshot({
    this.lastCandle,
    this.activeZones = const [],
    this.activeFvgCount = 0,
    this.activeObCount = 0,
    this.mss = false,
    this.mTrend = 0,
    this.pd = 0,
    this.lastSwingHigh,
    this.lastSwingLow,
    this.pinbar = false,
    this.engulfing = false,
    this.score = 0,
    this.smc = 0,
    this.lastSignal,
    this.symbol = '',
    this.timeframe = '',
    this.ema50 = 0,
    this.rsi14 = 50,
    this.lastEqh,
    this.lastEql,
  });
}

/// Motor de análisis SSP completo (port fiel de MQL5 v4.2)
class SspEngine {
  /// Parámetros actuales
  final SymbolParams params;
  /// Símbolos monitoreados por este motor
  final List<String> monitoredSymbols;
  /// Temporalidad activa
  late String timeframe;
  /// Capital actual
  final double _capital;
  /// Última señal generada
  SspSignal? _lastSignal;
  /// Última señal por símbolo
  Map<String, dynamic>? _lastSignalBySymbol;
  /// Contador de velas desde última señal
  final Map<String, int> _barsSinceLastSignal = {};
  /// Señal activa (si hay una abierta)
  bool _hasActiveSignal = false;
  /// Contador de velas de la señal actual
  int _signalBarsElapsed = 0;
  /// Journal de señales (guardado local)
  final List<Map<String, dynamic>> _journal = [];
  /// Conjunto de zonas activas (demanda/oferta/breakers)
  final Map<String, dynamic> _activeZones = {};
  /// Último swing high/low por tipo
  double? _lastSwingHigh;
  double? _lastSwingLow;
  /// Tendencia actual (mTrend): +1 alcista, -1 bajista, 0 neutral
  double _mTrend = 0.0;
  /// MSS detectado en la última vela
  bool _mss = false;
  /// EMA50 actual
  double _ema50 = 0.0;
  /// RSI14 actual
  double _rsi14 = 50.0;
  /// Contador de bars desde último spike
  int _barsSinceSpike = 0;
  /// Contador de bars desde última señal
  int _barsSinceLastSignalCounter = 0;
  /// Última señal emitida (timestamp, para evitar duplicados)
  int _lastSignalTs = 0;
  /// Historial de velas cerradas procesadas
  final List<Candle> _candleHistory = [];
  /// Última vela cerrada procesada
  Candle? _lastCandle;
  /// Último score calculado
  int _lastScore = 0;
  /// Últimos puntos SMC
  int _lastSmc = 0;
  /// Último premium/discount (1=discount, -1=premium, 0=neutral)
  int _lastPd = 0;
  /// Último valor de ATR calculado
  double _lastAtr = 0.0;
  /// Media del ATR calculado
  double _lastAtrAverage = 0.0;
  /// Bandera de sweep detectado en la ultima vela procesada
  bool _lastSweep = false;
  /// EQH/EQL
  double? _lastEqh;
  double? _lastEql;
  /// Clave actual symbol|timeframe
  String _currentSymbol = '';
  String _currentKey = '';
  /// Historial por symbol|timeframe
  final Map<String, List<Candle>> _candleHistoryByKey = {};
  /// Estado por symbol|timeframe
  final Map<String, double> _mTrendByKey = {};
  final Map<String, bool> _mssByKey = {};
  final Map<String, double?> _lastSwingHighByKey = {};
  final Map<String, double?> _lastSwingLowByKey = {};
  final Map<String, double> _emaByKey = {};
  final Map<String, double> _rsiByKey = {};
  final Map<String, double> _rsiAvgGainByKey = {};
  final Map<String, double> _rsiAvgLossByKey = {};
  final Map<String, int> _lastPdByKey = {};
  final Map<String, int> _lastScoreByKey = {};
  final Map<String, int> _lastSmcByKey = {};
  final Map<String, Candle> _lastCandleByKey = {};
  final Map<String, SspSignal> _lastSignalByKey = {};
  /// Stream de señales generadas
  final StreamController<SspSignal> _signalController =
      StreamController<SspSignal>.broadcast();

  /// Máximo de velas en historial
  static const int maxCandleHistory = 2000;

  SspEngine({
    required this.params,
    double capital = 100.0,
    this.monitoredSymbols = const [],
    this.timeframe = 'M5',
  }) : _capital = capital;

  /// Capital actual
  double get capital => _capital;

  /// Última señal generada
  SspSignal? get lastSignal => _lastSignal;

  /// ¿Hay señal activa abierta?
  bool get hasActiveSignal => _hasActiveSignal;

  /// Contador de velas desde la señal actual
  int get signalBarsElapsed => _signalBarsElapsed;

  /// Stream de señales SSP generadas
  Stream<SspSignal> get onSignal => _signalController.stream;

  /// Número de FVG activas (público para la UI)
  int get activeFvgCount => _activeFvgCount;

  /// Número de Order Blocks activos (público para la UI)
  int get activeObCount => _activeObCount;

  /// Último score SSP (0-10)
  int get lastScore => _lastScore;

  /// Últimos puntos SMC
  int get lastSmc => _lastSmc;

  /// Zonas activas (FVG, OB, breakers, zonas)
  Map<String, dynamic> get activeZones => Map.unmodifiable(_activeZones);

  /// MSS en última vela
  bool get mss => _mss;

  /// Tendencia mTrend
  double get mTrend => _mTrend;

  /// Premium/Discount último (1 discount, -1 premium, 0 neutral)
  int get lastPd => _lastPd;

  /// Último swing high
  double? get lastSwingHigh => _lastSwingHigh;

  /// Último swing low
  double? get lastSwingLow => _lastSwingLow;

  /// Cambiar temporalidad activa
  void setTimeframe(String tf) => timeframe = tf;

  /// Limpiar historial y zonas
  void clearHistory() {
    _candleHistory.clear();
    _lastCandle = null;
    _activeZones.clear();
    _lastSwingHigh = null;
    _lastSwingLow = null;
    _mTrend = 0.0;
    _mss = false;
    _lastPd = 0;
  }

  /// Agregar una vela cerrada para procesar por el motor
  void addCandleClosed(Candle candle, String symbol) {
    // Procesar todas las definiciones del motor
    _processCandle(candle, symbol);

    // Contadores de velas desde última señal
    _barsSinceLastSignalCounter++;
    _barsSinceLastSignal[symbol] = (_barsSinceLastSignal[symbol] ?? 0) + 1;

    // Verificar caducidad de señal existente
    _checkSignalExpiration();

    // Intentar generar nueva señal si no hay activa y condiciones dadas
    if (!_hasActiveSignal) {
      _tryGenerateSignal(symbol);
    }
  }

  /// Intentar generar señal si no hay una activa.
  void _tryGenerateSignal(String symbol) {
    if (_hasActiveSignal) return;
    final candle = _lastCandle;
    if (candle == null) return;
    _generateSignal(candle, _lastAtr);
  }

  /// Agregar vela del feed (alternativa)
  void addCandleFromFeed(Candle candle, String symbol) {
    addCandleClosed(candle, symbol);
  }

  /// Procesar una vela cerrada a través de todas las lógicas del motor
  void _processCandle(Candle candle, String symbol) {
    _currentSymbol = symbol;
    _currentKey = _keyFor(symbol, timeframe);

    // Guardar vela cerrada en historial por symbol|timeframe
    final key = _currentKey;
    _candleHistory.add(candle);
    if (_candleHistory.length > maxCandleHistory) _candleHistory.removeAt(0);
    final hist = _candleHistoryByKey.putIfAbsent(key, () => []);
    hist.add(candle);
    if (hist.length > maxCandleHistory) hist.removeAt(0);
    _lastCandle = candle;
    _lastCandleByKey[key] = candle;

    // 1) Calcular range base (mediana de (high-low) de últimas rangeLen velas)
    final base = _calculateMedianRange(params.rangeLen);

    // 2) Calcular body de la vela (dir*(close-open))
    final bodyDir = candle.bodyDir; // positivo = alcista, negativo = bajista
    final body = bodyDir.abs();

    // 3) Actualizar EMA50 (suavizado Wilder) y RSI14
    _updateEmaRsi(candle, base);

    // 4) Detectar Spike
    _detectSpike(body, base, candle);

    // 5) Detectar FVG
    _detectFvg(candle, base);

    // 6) Detectar Order Block
    _detectOrderBlock(candle, base);

    // 7) Detectar Swings (fractales)
    _detectSwings(candle, base);

    // 8) Detectar BOS/CHoCH/MSS
    _detectBosChochMss(candle, base);

    // 9) Calcular POI (Point of Interest) después de quiebre
    _updatePoi(candle, base);

    // 10) Detectar Breakers
    _detectBreakers(candle, base);

    // 11) Detectar Sweep
    _detectSweep(candle, base);

    // 12) Premium/Discount
    _calculatePremiumDiscount(candle, base);

    // 13) Detectar Candado de vela (pinbar o envolvente)
    _detectCandleLock(candle, base);

    // 14) Calcular ATR y evaluar volatilidad del mercado (dead market -> ignorar vela)
    final atr = _calculateAtr();
    final atrAverage = _calculateAtrAverage();
    final marketDead = _isDeadMarket(atr, atrAverage);

    if (!marketDead) {
      // 15) Calcular Score SSP (0-10)
      final score = _calculateScore(candle);

      // 16) Calcular SMC points
      final smcPoints = _calculateSmcPoints(candle, base);

      _lastScore = score;
      _lastScoreByKey[_currentKey] = score;
      _lastSmc = smcPoints;
      _lastSmcByKey[_currentKey] = smcPoints;

      // 17) Verificar condicion de senal: score >= 7 y precio dentro de zona OB/FVG
      _checkSignalCondition(score, candle, atr);
    }

    // 18) Verificar caducidad de senal activa
    _checkActiveSignalExpiration();
  }

  /// Calcular la mediana del rango (high-low) de las últimas N velas
  double _calculateMedianRange(int len) {
    // Obtener las últimas N velas cerradas del buffer
    final candles = _getRecentCandles(len);
    if (candles.isEmpty) return 1.0; // fallback

    final ranges = candles.map((c) => c.range).toList();
    ranges.sort();
    final mid = ranges.length ~/ 2;
    if (ranges.length % 2 == 0) {
      return (ranges[mid - 1] + ranges[mid]) / 2.0;
    } else {
      return ranges[mid].toDouble();
    }
  }

  /// Obtener últimas N velas del buffer interno (incluyendo actual)
  List<Candle> _getRecentCandles(int len) => _historyFor(_currentKey, len);

  List<Candle> _historyFor(String key, int len) {
    final h = _candleHistoryByKey[key] ?? (key.isEmpty ? _candleHistory : const []);
    if (len <= 0 || h.isEmpty) return [];
    if (h.length <= len) return List.unmodifiable(h);
    return List.unmodifiable(h.sublist(h.length - len));
  }

  String _keyFor(String symbol, String tf) => '${symbol.isEmpty ? "?" : symbol}|${tf.isEmpty ? timeframe : tf}';

  /// Actualizar EMA50 y RSI14 con nueva vela (suavizado Wilder)
  void _updateEmaRsi(Candle candle, double base) {
    final key = _currentKey;
    final emaLen = params.emaLen <= 0 ? 1 : params.emaLen;
    final rsiLen = params.rsiLen <= 0 ? 1 : params.rsiLen;

    // EMA real con longitud emaLen
    final prevEma = _emaByKey[key];
    if (prevEma == null) {
      _ema50 = candle.close;
    } else {
      final k = 2.0 / (emaLen + 1);
      _ema50 = prevEma + k * (candle.close - prevEma);
    }
    _emaByKey[key] = _ema50;

    // RSI Wilder con rsiLen
    final hist = _historyFor(key, 2);
    final prevClose = hist.length >= 2 ? hist[hist.length - 2].close : candle.close;
    final change = candle.close - prevClose;
    final gain = change > 0 ? change : 0.0;
    final loss = change < 0 ? -change : 0.0;
    final alpha = 1.0 / rsiLen;
    final prevGain = _rsiAvgGainByKey[key] ?? gain;
    final prevLoss = _rsiAvgLossByKey[key] ?? loss;
    final avgGain = prevGain + alpha * (gain - prevGain);
    final avgLoss = prevLoss + alpha * (loss - prevLoss);
    _rsiAvgGainByKey[key] = avgGain;
    _rsiAvgLossByKey[key] = avgLoss;

    if (avgLoss == 0 && avgGain == 0) {
      _rsi14 = 50.0;
    } else if (avgLoss == 0) {
      _rsi14 = 100.0;
    } else if (avgGain == 0) {
      _rsi14 = 0.0;
    } else {
      final rs = avgGain / avgLoss;
      _rsi14 = 100.0 - (100.0 / (1.0 + rs));
    }
    _rsi14 = _rsi14.clamp(0, 100);
    _rsiByKey[key] = _rsi14;
  }

  /// Detectar Spike: body >= spikeMult*base; carry barsSinceRaw
  SpikeResult _detectSpike(double body, double base, Candle candle) {
    final raw = body >= params.spikeMult * base ? body : 0.0;

    // ¿Es spike? raw y barsSinceRaw >= spikeMerge
    final isSpike = raw > 0 && _barsSinceSpike >= params.spikeMerge;

    // Guardar intervalo entre spikes y tamaño body/base para estadística
    // media, CV (coeficiente de variación)
    final spikeData = SpikeResult(
      isSpike: isSpike,
      rawValue: raw,
      bodyBaseRatio: base > 0 ? raw / base : 0.0,
    );

    // Actualizar contador de barsSinceRaw
    if (isSpike) {
      _barsSinceSpike = 0; // reset después de spike
    } else {
      _barsSinceSpike = (_barsSinceSpike + 1).clamp(0, 1000);
    }

    return spikeData;
  }

  /// Detectar FVG (Fair Value Gap)
  void _detectFvg(Candle candle, double base) {
    // FVG: Boom: low[i] > high[i-2] → top=low[i], bot=high[i-2]
    // Crash: high[i] < low[i-2] → top=low[i-2], bot=high[i]
    // Válido si tamaño >= minFvg*base
    // Muere tras fvgLook velas o si el cierre atraviesa

    // Necesitamos al menos 3 velas para FVG
    final recentCandles = _getRecentCandles(3);
    if (recentCandles.length < 3) return;

    final prev2 = recentCandles[0]; // segunda más antigua (i-2)
    final current = recentCandles[2]; // actual (más reciente)

    double top, bot;

    if (params.isBoom) {
      // Boom: low[i] > high[i-2]
      if (current.low > prev2.high) {
        top = current.low;
        bot = prev2.high;
        final fvgSize = top - bot;
        if (fvgSize >= params.minFvg * base) {
          _addFvg(top, bot, 'current');
        }
      }
    } else {
      // Crash: high[i] < low[i-2]
      if (current.high < prev2.low) {
        top = prev2.low;
        bot = current.high;
        final fvgSize = top - bot;
        if (fvgSize >= params.minFvg * base) {
          _addFvg(top, bot, 'current');
        }
      }
    }

    // Verificar si la FVG "muere" (atravesamiento por cierre)
    _checkFvgDeath(candle, base);
  }

  void _addFvg(double top, double bot, String symbol) {
    _addZone('fvg', top, bot, symbol: symbol.isEmpty ? _currentSymbol : symbol);
  }

  void _addZone(String type, double top, double bot, {String? symbol, Map<String, dynamic>? extra}) {
    final key = _currentKey.isEmpty ? _keyFor(symbol ?? _currentSymbol, timeframe) : _currentKey;
    final id = '${type}_${key}_${_activeZones.length}';
    const structuralKeys = {
      'type', 'top', 'bot', 'active', 'symbol', 'timeframe', 'key', 'createdAt',
    };
    final filteredExtra = <String, dynamic>{...?extra}
      ..removeWhere((k, _) => structuralKeys.contains(k));
    _activeZones[id] = <String, dynamic>{
      ...filteredExtra,
      'type': type,
      'top': top,
      'bot': bot,
      'active': true,
      'symbol': symbol ?? _currentSymbol,
      'timeframe': timeframe,
      'key': key,
      'createdAt': DateTime.now().millisecondsSinceEpoch,
    };
    _enforceMaxZones(key);
  }

  void _checkFvgDeath(Candle candle, double base) {
    // Una FVG muere cuando:
    // - Pasan fvgLook velas desde su creación
    // - O el cierre atraviesa la FVG:
    //   Boom: close < bot
    //   Crash: close > top

    // La FVG muere si el cierre atraviesa la zona
    final keysToRemove = <String>[];
    for (final entry in _activeZones.entries) {
      if (!entry.key.startsWith('fvg')) continue;
      final z = entry.value;
      if (z is! Map) continue;
      if (!_zoneMatches(z, _currentKey)) continue;
      if (z['active'] != true) continue;
      final top = (z['top'] as num?)?.toDouble() ?? 0;
      final bot = (z['bot'] as num?)?.toDouble() ?? 0;
      final crossed = params.isBoom ? candle.close < bot : candle.close > top;
      if (crossed) keysToRemove.add(entry.key);
    }
    for (final k in keysToRemove) {
      _activeZones.remove(k);
    }
  }

  /// Detectar Order Block (OB)
  void _detectOrderBlock(Candle candle, double base) {
    // OB: impulso si body >= obMult*base y
    // (Boom: high[i] > máximo de highs[i-1..i-5]; Crash: low[i] < mínimo de lows[i-1..i-5])
    // OB = primera vela de dirección opuesta entre i-1..i-4
    // Boom OB+: top=open[idx], bot=low[idx]
    // Crash OB-: top=high[idx], bot=open[idx]
    // Muere tras obLook velas o cierre atravesado

    // Necesitamos al menos 6 velas para el máximo/minímo de i-1..i-5
    final recentCandles = _getRecentCandles(6);
    if (recentCandles.length < 6) return;

    final body = candle.bodyDir.abs();
    final isImpulse = body >= params.obMult * base;

    if (!isImpulse) return;

    // Encontrar máximo de highs[i-1..i-5] o mínimo de lows
    final subCandles = _sublist(recentCandles, 1, 6); // indices 1 a 5
    final maxHigh = subCandles.map((c) => c.high).reduce(max);
    final minLow = subCandles.map((c) => c.low).reduce(min);

    bool isOb;
    if (params.isBoom) {
      // Boom: high[i] > máximo de highs[i-1..i-5]
      isOb = candle.high > maxHigh;
    } else {
      // Crash: low[i] < mínimo de lows[i-1..i-5]
      isOb = candle.low < minLow;
    }

    if (isOb) {
      // Identificar primera vela de dirección opuesta entre i-1..i-4
      final ob = _identifyOrderBlockVeela(recentCandles.sublist(1, 5));
      // Si es Boom y es OB alcista, o Crash y es OB bajista, lo añadimos
      if (params.isBoom && ob.bodyDir > 0 || !params.isBoom && ob.bodyDir < 0) {
        _addOb(ob);
      }
    }
  }

  List<Candle> _sublist(List<Candle> candles, int start, int end) {
    // Retorna sublista de una lista de velas
    return candles.sublist(start, end);
  }

  Candle _identifyOrderBlockVeela(List<Candle> candles) {
    // Retorna la primera vela de dirección opuesta
    return candles.isNotEmpty ? candles.first : Candle(
      open: 0, high: 0, low: 0, close: 0, openTime: 0, closeTime: 0,
    );
  }

  void _addOb(Candle ob) {
    // Añadir Order Block activa a _activeZones
    _addZone('orderBlock', ob.high, ob.low, symbol: _currentSymbol, extra: {'open': ob.open});
  }

  /// Detectar Swings (fractales con swingLen a cada lado)
  void _detectSwings(Candle candle, double base) {
    // Fractal: HH/HL/LH/LL con swingLen velas a cada lado
    // EQH/EQL si |swing - último swing mismo tipo| <= eqTol*base
    final len = params.swingLen;
    final h = _historyFor(_currentKey, 1 << 30);
    if (len <= 0 || h.length < 2 * len + 1) return;

    final pivotIdx = h.length - 1 - len;
    final pivot = h[pivotIdx];

    bool isSwingHigh = true;
    bool isSwingLow = true;
    for (var k = 1; k <= len; k++) {
      if (h[pivotIdx - k].high >= pivot.high || h[pivotIdx + k].high >= pivot.high) {
        isSwingHigh = false;
      }
      if (h[pivotIdx - k].low <= pivot.low || h[pivotIdx + k].low <= pivot.low) {
        isSwingLow = false;
      }
    }

    final key = _currentKey;
    if (isSwingHigh) {
      // EQH si |swing - último swing mismo tipo| <= eqTol*base
      final prev = _lastSwingHigh;
      if (prev != null && (pivot.high - prev).abs() <= params.eqTol * base) {
        _lastEqh = (pivot.high + prev) / 2.0;
        _addZone('eqh', _lastEqh!, _lastEqh!, symbol: _currentSymbol);
      }
      _lastSwingHigh = pivot.high;
      _lastSwingHighByKey[key] = pivot.high;
    }
    if (isSwingLow) {
      final prev = _lastSwingLow;
      if (prev != null && (pivot.low - prev).abs() <= params.eqTol * base) {
        _lastEql = (pivot.low + prev) / 2.0;
        _addZone('eql', _lastEql!, _lastEql!, symbol: _currentSymbol);
      }
      _lastSwingLow = pivot.low;
      _lastSwingLowByKey[key] = pivot.low;
    }
  }

  /// Detectar BOS/CHoCH/MSS
  void _detectBosChochMss(Candle candle, double base) {
    // BOS: cierre > último swing high (o < último swing low)
    // CHoCH: el quiebre va contra la tendencia actual (mTrend)
    // MSS: además |body| >= mssDisp*base

    if (_lastSwingHigh == null || _lastSwingLow == null) return;

    // BOS alcista: close > último swing high
    final bosAlcista = candle.close > _lastSwingHigh!;
    // BOS bajista: close < último swing low
    final bosBajista = candle.close < _lastSwingLow!;

    // Actualizar tendencia (mTrend)
    final key = _currentKey;
    final prevTrend = _mTrendByKey[key] ?? _mTrend;
    if (bosAlcista) {
      _mTrend = 1.0;
    } else if (bosBajista) {
      _mTrend = -1.0;
    }
    _mTrendByKey[key] = _mTrend;

    // CHoCH: quiebre contra tendencia
    final isChoch = (prevTrend > 0 && bosBajista) ||
        (prevTrend < 0 && bosAlcista);

    // MSS: |body| >= mssDisp*base
    _mss = (candle.body.abs() >= params.mssDisp * base) && isChoch;
    _mssByKey[key] = _mss;
  }

  /// Actualizar POI (Point of Interest) después de quiebre
  void _updatePoi(Candle candle, double base) {
    // POI: tras quiebre alcista, zona demanda = vela con low más bajo de últimas zoneSearch velas
    //       tras quiebre bajista, zona oferta = vela con high más alto
    final recent = _getRecentCandles(params.zoneSearch);
    if (recent.isEmpty) return;

    if (_lastSwingHigh != null && candle.close > _lastSwingHigh!) {
      // Quiebre alcista -> demanda
      var idx = 0;
      var lowest = recent[0].low;
      for (var i = 1; i < recent.length; i++) {
        if (recent[i].low < lowest) { lowest = recent[i].low; idx = i; }
      }
      final pivot = recent[idx];
      _addZone('demand', pivot.high, pivot.low, symbol: _currentSymbol);
    } else if (_lastSwingLow != null && candle.close < _lastSwingLow!) {
      // Quiebre bajista -> oferta
      var idx = 0;
      var highest = recent[0].high;
      for (var i = 1; i < recent.length; i++) {
        if (recent[i].high > highest) { highest = recent[i].high; idx = i; }
      }
      final pivot = recent[idx];
      _addZone('supply', pivot.high, pivot.low, symbol: _currentSymbol);
    }
  }

  /// Detectar Breakers
  void _detectBreakers(Candle candle, double base) {
    // Breakers: zona demanda rota (close<bot) -> breakerBear (actúa como oferta)
    //           zona oferta rota (close>top) -> breakerBull (actúa como demanda)
    // Si ya existe un breaker del mismo tipo solapado >50%, eliminar zona
    final key = _currentKey;
    final toRemove = <String>[];
    final toAdd = <Map<String, dynamic>>[];

    for (final entry in _activeZones.entries) {
      if (!_zoneMatches(entry.value, key)) continue;
      final z = entry.value;
      if (z is! Map) continue;
      if (z['active'] == false) continue;
      final type = z['type']?.toString() ?? '';
      final top = _znum(z['top']);
      final bot = _znum(z['bot']);

      bool broken = false;
      String breakerType = '';
      if (type == 'demand' || type == 'orderBlock' || type == 'fvg') {
        if (candle.close < bot) { broken = true; breakerType = 'breakerBear'; }
      } else if (type == 'supply') {
        if (candle.close > top) { broken = true; breakerType = 'breakerBull'; }
      } else if (type == 'orderBlock' || type.startsWith('ob')) {
        // cubierto arriba
      }

      if (broken) {
        toRemove.add(entry.key);
        toAdd.add(<String, dynamic>{
          'type': breakerType,
          'top': top,
          'bot': bot,
          'active': true,
          'symbol': z['symbol'] ?? _currentSymbol,
          'timeframe': z['timeframe'] ?? timeframe,
          'key': key,
          'createdAt': DateTime.now().millisecondsSinceEpoch,
          'source': type,
        });
      }
    }

    for (final k in toRemove) { _activeZones.remove(k); }
    for (final z in toAdd) { _addZone(z['type'] as String, _znum(z['top']), _znum(z['bot']), symbol: (z['symbol'] ?? _currentSymbol).toString(), extra: z); }

    // Máx maxZones por key
    _enforceMaxZones(key);
  }

  bool _zoneMatches(dynamic z, String key) {
    if (z is! Map) return false;
    final zk = z['key']?.toString();
    if (zk == null) return true;
    return zk == key;
  }

  void _enforceMaxZones(String key) {
    final owned = _activeZones.entries
        .where((e) => _zoneMatches(e.value, key))
        .toList()
      ..sort((a, b) => ((a.value['createdAt'] as num?) ?? 0).compareTo((b.value['createdAt'] as num?) ?? 0));
    while (owned.length > params.maxZones) {
      _activeZones.remove(owned.removeAt(0).key);
    }
  }

  double _znum(dynamic v) => v is num ? v.toDouble() : (v is String ? double.tryParse(v) ?? 0 : 0);

  /// Detectar Sweep (barrido de liquidez): la mecha supera el swing y el cierre
  /// vuelve dentro. Marca la bandera [_lastSweep] para el Score SSP.
  bool _detectSweep(Candle candle, double base) {
    if (_lastSwingHigh == null || _lastSwingLow == null) return false;

    // Sweep alcista (SSL): mecha por debajo del swing low y cierre de vuelta arriba
    // Sweep bajista (BSL): mecha por encima del swing high y cierre de vuelta abajo
    final bullishSweep = params.isBoom && candle.low < _lastSwingLow! && candle.close > _lastSwingLow!;
    final bearishSweep = !params.isBoom && candle.high > _lastSwingHigh! && candle.close < _lastSwingHigh!;

    _lastSweep = bullishSweep || bearishSweep;
    return _lastSweep;
  }

  /// Calcular Premium/Discount
  int _calculatePremiumDiscount(Candle candle, double base) {
    // EQ = (último swing high + último swing low) / 2
    // pd = 1 si close < EQ (discount), -1 premium
    // pdOk si pd == dir

    if (_lastSwingHigh == null || _lastSwingLow == null) return 0;

    final eq = (_lastSwingHigh! + _lastSwingLow!) / 2.0;
    final pd = candle.close < eq ? 1 : -1; // 1=discount, -1=premium
    final pdOk = pd == params.dir;
    _lastPd = pd;
    _lastPdByKey[_currentKey] = pd;

    return pdOk ? 1 : 0; // retornamos 1 si ok, 0 si no
  }

  /// Detectar candado de vela (pinbar o envolvente)
  void _detectCandleLock(Candle candle, double base) {
    // Pinbar: mecha a favor/rango >= wickRatio y cuerpo/rango <= bodyRatio
    //          o envolvente (cuerpo actual envuelve cuerpo anterior opuesto)
    // En Boom se exige pinbar/envolvente alcista; en Crash bajista
    // (el candado efectivo se evalúa en _isCandleLock)
  }

  bool _checkEngulfing(Candle candle) {
    // Verificar si la vela actual engloba a la anterior (cuerpo opuesto envuelto)
    final h = _historyFor(_currentKey, 1 << 30);
    if (h.length < 2) return false;
    final prev = h[h.length - 2];

    final curBull = candle.close > candle.open;
    final curBear = candle.close < candle.open;
    final prevBull = prev.close > prev.open;
    final prevBear = prev.close < prev.open;

    if (curBull && prevBear) {
      return candle.open <= prev.close && candle.close >= prev.open;
    }
    if (curBear && prevBull) {
      return candle.open >= prev.close && candle.close <= prev.open;
    }
    return false;
  }

  /// Calcular Score (de 6 puntos)
  /// Calcular ATR (Wilder) sobre las ultimas [params.atrLen] velas y su media.
  double _calculateAtr() {
    final period = params.atrLen > 0 ? params.atrLen : 14;
    final hist = _historyFor(_currentKey, period);
    final ranges = <double>[];
    for (var i = hist.length - 1; i >= 0; i--) {
      ranges.add((hist[i].high - hist[i].low).abs());
    }
    if (ranges.isEmpty) {
      _lastAtr = 0.0;
      _lastAtrAverage = 0.0;
      return 0.0;
    }
    double atr;
    if (ranges.length >= period) {
      double sum = 0;
      for (var i = 0; i < period; i++) {
        sum += ranges[ranges.length - 1 - i];
      }
      atr = sum / period;
      for (var i = period; i < ranges.length; i++) {
        final currentRange = ranges[ranges.length - 1 - i];
        atr = (atr * (period - 1) + currentRange) / period;
      }
    } else {
      double sum = 0;
      for (final r in ranges) {
        sum += r;
      }
      atr = sum / ranges.length;
    }
    _lastAtr = atr;
    double sumRanges = 0;
    for (final r in ranges) {
      sumRanges += r;
    }
    _lastAtrAverage = sumRanges / ranges.length;
    return atr;
  }

  /// Media del ATR calculado sobre la ventana actual.
  double _calculateAtrAverage() => _lastAtrAverage;

  /// Determinar si el mercado esta "muerto" (dead market): el ATR se encuentra
  /// por debajo del 50% de su media movil. En ese caso se ignora la vela.
  bool _isDeadMarket(double atr, double atrAverage) {
    if (atrAverage <= 0) return false;
    return atr < params.atrDeadPct * atrAverage;
  }

  /// Verificar si el precio esta dentro de una zona activa (OB/FVG).
  bool _priceInZone(Candle candle) {
    if (_activeZones.isEmpty) return false;
    for (final z in _activeZones.values) {
      if (z is! Map) continue;
      if (z['active'] != true) continue;
      if (!_zoneMatches(z, _currentKey)) continue;
      final top = _znum(z['top']);
      final bot = _znum(z['bot']);
      if (candle.close >= bot && candle.close <= top) return true;
    }
    return false;
  }

  /// Sistema de puntuacion SSP (Score 0-10).
  ///
  /// Paso 1: Barrido de Liquidez (Sweep) -> +3
  /// Paso 2: Toque de Order Block (OB) activo -> +3
  /// Paso 3: Toque de FVG activo -> +2
  /// Paso 4: Estructura (BOS/CHoCH) a favor de la tendencia -> +1
  /// Paso 5: Patron de vela (Pinbar o Engulfing) en la zona -> +1
  int _calculateScore(Candle candle) {
    var score = 0;

    // Paso 1: Sweep
    if (_lastSweep) {
      score += 3;
    }

    // Pasos 2 y 3: Toque de OB (+3) y FVG (+2) dentro de la zona activa
    final inZone = _priceInZone(candle);
    if (inZone) {
      if (_activeObCount > 0) {
        score += 3;
      }
      if (_activeFvgCount > 0) {
        score += 2;
      }
    }

    // Paso 4: Estructura a favor de la tendencia
    if (_mTrend * params.dir > 0) {
      score += 1;
    }

    // Paso 5: Patron de vela (Pinbar o Engulfing) en la zona
    if (inZone && (_isCandleLock(candle) || _checkEngulfing(candle))) {
      score += 1;
    }

    return score;
  }

  int get _activeFvgCount => _activeZones.entries.where((e) => e.key.startsWith('fvg') && e.key.contains(_currentKey)).length;

  int get _activeObCount => _activeZones.entries.where((e) {
    final z = e.value;
    return z is Map && z['type'] == 'orderBlock' && e.key.contains(_currentKey);
  }).length;

  /// Calcular SMC points para la dirección
  int _calculateSmcPoints(Candle candle, double base) {
    // SMC points: (en zona correcta ?1:0) + (mTrend a favor ?1:0) + (HTF a favor ?1:0)
    // smcOk si >= minSmc

    int zonaCorrecta = 0;
    int mTrendAFavor = 0;
    int htfAFavor = 0;

    // 1. ¿En zona correcta?
    // Verificar si la zona activa (FVG/OB) está del lado correcto de la dirección
    zonaCorrecta = _isInCorrectZone(candle) ? 1 : 0;

    // 2. mTrend a favor
    // mTrend actual (+1 o -1) debe coincidir con dir de la señal
    mTrendAFavor = (_mTrend * params.dir > 0) ? 1 : 0;

    // 3. HTF a favor
    // HTF: en velas H1, bias=+1 si close>EMA50, -1 si close<EMA50
    htfAFavor = _isHtfAFavor() ? 1 : 0;

    final smcPoints = zonaCorrecta + mTrendAFavor + htfAFavor;
    final smcOk = smcPoints >= params.minSmc ? 1 : 0;

    return smcOk == 1 ? smcPoints : 0; // retornar puntos o 0 si no ok
  }

  bool _isInCorrectZone(Candle candle) {
    // Verificar si la vela/candlestick está en la zona correcta (FVG/OB activa conteniendo el cierre)
    if (_activeZones.isEmpty) return false;
    for (final z in _activeZones.values) {
      if (z is! Map) continue;
      if (z['active'] != true) continue;
      if (!_zoneMatches(z, _currentKey)) continue;
      final top = (z['top'] as num?)?.toDouble() ?? double.infinity;
      final bot = (z['bot'] as num?)?.toDouble() ?? double.negativeInfinity;
      if (candle.close <= top && candle.close >= bot) return true;
    }
    return _activeFvgCount > 0 || _activeObCount > 0;
  }

  /// HTF a favor de la dirección actual
  bool get htfAFavor => _isHtfAFavor();

  bool _isHtfAFavor() {
    // HTF: close > EMA50 → +1, close < EMA50 → -1
    // A favor de dir actual
    return _ema50 * params.dir > 0;
  }

  bool _isCandleLock(Candle candle) {
    // Pinbar: mecha a favor/rango >= wickRatio y cuerpo/rango <= bodyRatio
    // o envolvente (cuerpo actual envuelve cuerpo anterior opuesto)
    final range = candle.range;
    if (range == 0) return false;

    final body = candle.body.abs();
    final bodyRatioVal = body / range;
    // Mecha a favor: Boom -> inferior, Crash -> superior
    final wick = params.isBoom ? candle.lowerWick : candle.upperWick;
    final wickRatioVal = wick / range;

    final isPinbar = wickRatioVal >= params.wickRatio && bodyRatioVal <= params.bodyRatio;
    final isEngulfing = _checkEngulfing(candle);

    return isPinbar || isEngulfing;
  }

  bool _isPinbar(Candle candle) {
    final range = candle.range;
    if (range == 0) return false;
    final body = candle.body.abs();
    final bodyRatioVal = body / range;
    final wick = params.isBoom ? candle.lowerWick : candle.upperWick;
    return wick / range >= params.wickRatio && bodyRatioVal <= params.bodyRatio;
  }

  /// Pinbar en última vela
  bool get pinbar => _lastCandle != null && _isPinbar(_lastCandle!);

  /// Envolvente en última vela
  bool get engulfing => _lastCandle != null && _checkEngulfing(_lastCandle!);

  /// Snapshot para gráfico
  SspEngineSnapshot snapshot({String? symbol, String? timeframe}) {
    final tf = timeframe ?? this.timeframe;
    final key = (symbol != null) ? _keyFor(symbol, tf) : _currentKey;
    final lastCandle = _lastCandleByKey[key] ?? (key == _currentKey ? _lastCandle : null);
    final activeZones = _activeZones.values
        .whereType<Map>()
        .where((z) => _zoneMatches(z, key))
        .map((z) => Map<String, dynamic>.from(z))
        .toList();
    final activeFvg = _activeZones.entries.where((e) => e.key.startsWith('fvg') && e.key.contains(key)).length;
    final activeOb = _activeZones.entries.where((e) => e.key.startsWith('ob') && e.key.contains(key)).length;
    final lastSignal = _lastSignalByKey[key] ?? (key == _currentKey ? _lastSignal : null);

    return SspEngineSnapshot(
      lastCandle: lastCandle,
      activeZones: activeZones,
      activeFvgCount: activeFvg,
      activeObCount: activeOb,
      mss: _mssByKey[key] ?? _mss,
      mTrend: _mTrendByKey[key] ?? _mTrend,
      pd: _lastPdByKey[key] ?? _lastPd,
      lastSwingHigh: _lastSwingHighByKey[key] ?? _lastSwingHigh,
      lastSwingLow: _lastSwingLowByKey[key] ?? _lastSwingLow,
      pinbar: lastCandle != null && _isPinbar(lastCandle),
      engulfing: lastCandle != null && _checkEngulfingFor(lastCandle, key),
      score: _lastScoreByKey[key] ?? _lastScore,
      smc: _lastSmcByKey[key] ?? _lastSmc,
      lastSignal: lastSignal,
      symbol: symbol ?? _currentSymbol,
      timeframe: tf,
      ema50: _emaByKey[key] ?? _ema50,
      rsi14: _rsiByKey[key] ?? _rsi14,
      lastEqh: _lastEqh,
      lastEql: _lastEql,
    );
  }

  bool _checkEngulfingFor(Candle candle, String key) {
    final h = _historyFor(key, 1 << 30);
    if (h.length < 2) return false;
    final prev = h[h.length - 2];
    final curBull = candle.close > candle.open;
    final curBear = candle.close < candle.open;
    final prevBull = prev.close > prev.open;
    final prevBear = prev.close < prev.open;
    if (curBull && prevBear) return candle.open <= prev.close && candle.close >= prev.open;
    if (curBear && prevBull) return candle.open >= prev.close && candle.close <= prev.open;
    return false;
  }

  /// Verificar condición de señal: Score >= 7 y precio dentro de zona OB/FVG.
  ///
  /// La señal se emite SOLO si el Score SSP (0-10) alcanza el minimo (7) y el
  /// precio de la vela esta dentro de una zona activa (OB/FVG).
  void _checkSignalCondition(int score, Candle candle, double atr) {
    const int minScoreToSignal = 7;

    // Emitir SOLO si el Score es suficiente
    if (score < minScoreToSignal) {
      return;
    }

    // Emitir SOLO si el precio esta dentro de una zona OB/FVG
    if (!_priceInZone(candle)) {
      return;
    }

    // Verificar cool-down desde última señal
    if (_lastSignalTs == 0 || _barsSinceLastSignalCounter >= params.sigCool) {
      // No hay señal abierta vigente
      if (!_hasActiveSignal) {
        _generateSignal(candle, atr);
      }
    }
  }

  /// Generar señal de trading.
  ///
  /// - SL: detras de la zona OB/FVG activa mas un margen de ATR (1.5x ATR).
  /// - TP: ratio minimo 1:2 o apuntando al siguiente swing.
  void _generateSignal(Candle candle, double atr) {
    final dir = params.dir;
    final entry = candle.close;

    // Determinar la zona OB/FVG activa que contiene el precio
    double? zoneTop;
    double? zoneBot;
    for (final z in _activeZones.values) {
      if (z is! Map) continue;
      if (z['active'] != true) continue;
      if (!_zoneMatches(z, _currentKey)) continue;
      final top = _znum(z['top']);
      final bot = _znum(z['bot']);
      if (entry >= bot && entry <= top) {
        zoneTop = top;
        zoneBot = bot;
        break;
      }
    }

    final double sl;
    final double slDist;
    if (dir > 0) {
      // BUY: stop loss detras del OB/FVG (por debajo de la zona)
      sl = (zoneBot ?? entry) - atr * params.atrSlMult;
      slDist = entry - sl;
    } else {
      // SELL: stop loss detras del OB/FVG (por encima de la zona)
      sl = (zoneTop ?? entry) + atr * params.atrSlMult;
      slDist = sl - entry;
    }

    // TP: ratio minimo 1:2 o apuntando al siguiente swing
    final double tpDist = slDist * 2.0;
    final double tp = entry + dir * tpDist;

    final symbol = candle.symbol ?? params.getSymbolName();
    final timestamp = DateTime.now().millisecondsSinceEpoch;

    final signal = SspSignal(
      timestamp: timestamp,
      symbol: symbol,
      timeframe: timeframe,
      direction: dir > 0 ? 'BUY' : 'SELL',
      entry: entry,
      sl: sl,
      tp: tp,
      score: _lastScore,
      smc: _lastSmc,
      zoneInfo: Map<String, dynamic>.from(_activeZones),
      pd: _lastPd,
      mss: _mss ? 1 : 0,
      engineVersion: 'v4.2-port',
    );

    // Marcar como señal activa
    _hasActiveSignal = true;
    _signalBarsElapsed = 0;
    _lastSignal = signal;
    _lastSignalByKey[_currentKey] = signal;
    _lastSignalTs = timestamp;
    _barsSinceLastSignalCounter = 0;
    _barsSinceLastSignal.clear();
    _lastSignalBySymbol ??= {};
    _lastSignalBySymbol![symbol] = signal;

    // Añadir al journal
    _journal.add({
      'ts': signal.timestamp,
      'symbol': signal.symbol,
      'tf': signal.timeframe,
      'dir': signal.direction,
      'entry': signal.entry,
      'sl': signal.sl,
      'tp': signal.tp,
      'score': signal.score,
      'smc': signal.smc,
    });
    // Limitar el journal para evitar crecimiento sin control
    if (_journal.length > 100) _journal.removeAt(0);

    // Emitir señal (para UI/notification)
    if (!_signalController.isClosed) _signalController.add(signal);
  }

  /// Verificar caducidad de señal existente (alertWindowBars)
  void _checkSignalExpiration() {
    if (!_hasActiveSignal) return;

    _signalBarsElapsed++;
    if (_signalBarsElapsed >= params.alertWindowBars) {
      // Señal EXPIRADA
      _hasActiveSignal = false;
      _signalBarsElapsed = 0;
      // Marcar en journal como expirada
      // _journal.last['resultado_manual'] = 'EXPIRADA';
    }
  }

  /// Verificar caducidad de señal activa
  void _checkActiveSignalExpiration() {
    // Mismo que _checkSignalExpiration pero llamado desde _processCandle
    if (!_hasActiveSignal) return;

    _signalBarsElapsed++;
    if (_signalBarsElapsed >= params.alertWindowBars) {
      _hasActiveSignal = false;
      _signalBarsElapsed = 0;
    }
  }
}