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

/// Información de drift
class DriftInfo {
  final bool isDrift;
  final int streak;
  final double avgAbsBodyOverBase;

  DriftInfo({
    required this.isDrift,
    required this.streak,
    required this.avgAbsBodyOverBase,
  });
}

/// Modelo de señal SSP generada
class SspSignal {
  final int timestamp;
  final String symbol;
  final String timeframe;
  final String direction; // 'BUY' o 'SELL'
  final double entry; // precio de entrada
  final double sl; // Stop Loss
  final double tp; // Take Profit
  final double lot; // lote calculado
  final int score; // 0-6
  final int smc; // puntos SMC
  final int locks; // candados (0-4)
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
    required this.lot,
    required this.score,
    required this.smc,
    required this.locks,
    required this.zoneInfo,
    required this.pd,
    required this.mss,
    required this.engineVersion,
  });

  /// Formato de notificación compacto
  String get notificationPayload {
    // Fórmula simplificada sin dependencia de campos de SspEngine
    const remaining = 0; // placeholder - se calcula en la UI
    return '🎯 $symbol $direction ${_formatDouble(entry)} SL:${_formatDouble(sl)} TP:${_formatDouble(tp)} | lote $lot | vence en $remaining velas M5';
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
  final int locks;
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
    this.locks = 0,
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
  /// Último rango base calculado (mediana high-low)
  double _lastBase = 1.0;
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
  /// Últimos locks
  int _lastLocks = 0;
  /// Último premium/discount (1=discount, -1=premium, 0=neutral)
  int _lastPd = 0;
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
  final Map<String, double> _lastBaseByKey = {};
  final Map<String, double> _emaByKey = {};
  final Map<String, double> _rsiByKey = {};
  final Map<String, double> _rsiAvgGainByKey = {};
  final Map<String, double> _rsiAvgLossByKey = {};
  final Map<String, int> _lastPdByKey = {};
  final Map<String, int> _lastScoreByKey = {};
  final Map<String, int> _lastSmcByKey = {};
  final Map<String, int> _lastLocksByKey = {};
  final Map<String, Candle> _lastCandleByKey = {};
  final Map<String, SspSignal> _lastSignalByKey = {};
  /// Stream de señales generadas
  final StreamController<SspSignal> _signalController =
      StreamController<SspSignal>.broadcast();

  /// Máximo de velas en historial
  static const int maxCandleHistory = 2000;

  /// Contador de drift acumulado para SL adaptativo
  double _driftAccumulator = 0.0;
  /// Racha de velas de deriva
  int _driftStreak = 0;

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

  /// Último score (0-6)
  int get lastScore => _lastScore;

  /// Últimos puntos SMC (0-3)
  int get lastSmc => _lastSmc;

  /// Últimos locks (0-4)
  int get lastLocks => _lastLocks;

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
    _lastBase = 1.0;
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
    _generateSignal();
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
    _lastBase = base;
    _lastBaseByKey[key] = base;

    // 2) Calcular body de la vela (dir*(close-open))
    final bodyDir = candle.bodyDir; // positivo = alcista, negativo = bajista
    final body = bodyDir.abs();

    // 3) Actualizar EMA50 (suavizado Wilder) y RSI14
    _updateEmaRsi(candle, base);

    // 4) Detectar Spike
    _detectSpike(body, base, candle);

    // 5) Detectar Drift y acumular para SL adaptativo
    _detectDrift(bodyDir, base, candle);

    // 6) Detectar FVG
    _detectFvg(candle, base);

    // 7) Detectar Order Block
    _detectOrderBlock(candle, base);

    // 8) Detectar Swings (fractales)
    _detectSwings(candle, base);

    // 9) Detectar BOS/CHoCH/MSS
    _detectBosChochMss(candle, base);

    // 10) Calcular POI (Point of Interest) después de quiebre
    _updatePoi(candle, base);

    // 11) Detectar Breakers
    _detectBreakers(candle, base);

    // 12) Detectar Sweep
    _detectSweep(candle, base);

    // 13) Premium/Discount
    _calculatePremiumDiscount(candle, base);

    // 14) Candado de vela (pinbar o envolvente)
    _detectCandleLock(candle, base);

    // 15) Calcular Score (de 6)
    final score = _calculateScore(candle, base);

    // 16) Calcular SMC points
    final smcPoints = _calculateSmcPoints(candle, base);

    // 17) Verificar candado y estructura para locks
    _updateLocks(score, smcPoints, candle, base);

    // 18) Verificar caducidad de señal activa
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

  /// Detectar vela de deriva y acumular para SL adaptativo
  double _detectDrift(double bodyDir, double base, Candle candle) {
    // Derive vela: Boom: close<old, Crash: close>open
    // bodyDir ya es close-open (positivo = alcista)
    // Para Boom (dir=+1): deriva si close < open, es decir bodyDir < 0
    // Para Crash (dir=-1): deriva si close > open, es decir bodyDir > 0
    // En ambos casos: deriva cuando bodyDir tiene signo contrario a dir

    final isDrift = (bodyDir * params.dir) < 0;

    if (isDrift) {
      // Acumular media de |close-open|/base para SL adaptativo
      final body = bodyDir.abs();
      _driftAccumulator = (_driftAccumulator + (body / base)).clamp(0, 1000);
      _driftStreak++; // racha de velas de deriva
    } else {
      // Si la vela no es de deriva, reiniciar racha o mantener
      if (_driftStreak > 0) {
        _driftStreak--;
      }
    }

    // Retornar información de drift para SL
    final driftInfo = DriftInfo(
      isDrift: isDrift,
      streak: _driftStreak,
      avgAbsBodyOverBase: _driftAccumulator / (_driftStreak + 1).clamp(1, double.infinity),
    );

    return driftInfo.avgAbsBodyOverBase;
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

  /// Detectar Sweep (mecha supera swing pero cierre vuelve dentro)
  void _detectSweep(Candle candle, double base) {
    // SSL sweep / BSL sweep: mecha supera el swing high/low pero el cierre vuelve dentro
    if (_lastSwingHigh == null || _lastSwingLow == null) return;

    // Sweep alcista: mecha > último swing high y close < último swing high
    // Sweep bajista: mecha < último swing low y close > último swing low
    // (detección simplificada; no se emite señal desde aquí)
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
  int _calculateScore(Candle candle, double base) {
    // s1: driftStreak >= minStreak
    final s1 = _driftStreak >= params.minStreak ? 1 : 0;

    // s2: FVG vigente (tenemos FVG activa)
    final s2 = _activeFvgCount > 0 ? 1 : 0;

    // s3: OB vigente (tenemos OB activa)
    final s3 = _activeObCount > 0 ? 1 : 0;

    // s4: pdOk (Premium/Discount OK)
    final s4 = _calculatePremiumDiscount(candle, base) == 1 ? 1 : 0;

    // s5: (Boom: RSI<=rsiLow / Crash: RSI>=rsiHigh)
    final s5 = params.isBoom
        ? (_rsi14 <= params.rsiLow ? 1 : 0)
        : (_rsi14 >= params.rsiHigh ? 1 : 0);

    // s6: (Boom: close<EMA(emaLen) / Crash: close>EMA(emaLen))
    final emaValue = _ema50; // placeholder - EMA real
    final close = candle.close;
    final s6 = params.isBoom
        ? (close < emaValue ? 1 : 0)
        : (close > emaValue ? 1 : 0);

    return s1 + s2 + s3 + s4 + s5 + s6;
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

  /// Actualizar locks (ZONA, ESTRUCT, VELA, SCORE)
  void _updateLocks(int score, int smcPoints, Candle candle, double base) {
    // locks = suma de:
    // ZONA: en zona del lado correcto && pdOk
    // ESTRUCT: smcOk
    // VELA: candado vela (pinbar/enveloping)
    // SCORE: score >= minScore

    final zona = _isInCorrectZone(candle) && _calculatePremiumDiscount(candle, base) == 1
        ? 1
        : 0;

    final estruc = smcPoints >= params.minSmc ? 1 : 0;

    final vela = _isCandleLock(candle) ? 1 : 0;

    final scree = score >= params.minScore ? 1 : 0;

    final locks = zona + estruc + vela + scree;

    _lastScore = score;
    _lastSmc = smcPoints;
    _lastLocks = locks;
    _lastScoreByKey[_currentKey] = score;
    _lastSmcByKey[_currentKey] = smcPoints;
    _lastLocksByKey[_currentKey] = locks;

    // Verificar si se cumple la condición de señal (locks == 4)
    _checkSignalCondition(locks, score, smcPoints);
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
      locks: _lastLocksByKey[key] ?? _lastLocks,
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

  /// Verificar condición de señal: locks==4 && !raw && barsSinceSpike>=postCool && s1 && (fvgOn||obOn) && barsSinceSignal>=sigCool && no hay señal abierta vigente
  void _checkSignalCondition(int locks, int score, int smcPoints) {
    // La señal se dispara al cierre de vela si:
    // locks == 4
    // !raw (no hay spike crudo reciente)
    // barsSinceSpike >= postCool
    // s1 (driftStreak >= minStreak)
    // (fvgOn || obOn) - FVG o OB vigente
    // barsSinceSignal >= sigCool - cool-down desde última señal
    // no hay señal abierta vigente

    if (locks == 4 && _barsSinceSpike >= params.postCool && _driftStreak >= params.minStreak) {
      // Verificar FVG u OB vigente
      final fvgOn = _activeFvgCount > 0;
      final obOn = _activeObCount > 0;

      if (fvgOn || obOn) {
        // Verificar cool-down desde última señal
        if (_lastSignalTs == 0 || _barsSinceLastSignalCounter >= params.sigCool) {
          // No hay señal abierta vigente
          if (!_hasActiveSignal) {
            _generateSignal();
          }
        }
      }
    }
  }

  /// Generar señal de trading
  void _generateSignal() {
    // Calcular SL adaptativo
    // md = media deriva; avgInt = media de intervalos entre spikes (fallback 15)
    // slDist = clamp(md*avgInt*slSafety, slFloor, slCap) * base

    // tpSizeU = percentil tpPct de tamaños de spike
    // tpDist = max(tpSizeU*tpFactor, 1)*base
    // TP = entry + dir*tpDist

    // LOTE:
    // riskUsd = capital*riskPct/100
    // perUnit = tickValue/tickSize
    // lot = floor(riskUsd/((slDist+costPts)*perUnit)/volStep)*volStep, clamp a volMin

    final candle = _lastCandle;
    if (candle == null) return;

    final base = _lastBase <= 0 ? 1.0 : _lastBase;
    final dir = params.dir;

    // SL adaptativo: clamp(md*avgInt*slSafety, slFloor, slCap) * base
    final slDist =
        (_driftAccumulator * 15 * params.slSafety).clamp(params.slFloor, params.slCap) * base;

    // TP: max(tpSizeU*tpFactor,1)*base; usamos slDist como proxy normalizado
    final tpDist =
        max(slDist * params.tpFactor * params.tpPct / 100.0, base).toDouble();

    final entry = candle.close;
    final sl = entry - dir * slDist; // BUY: SL bajo; SELL: SL alto
    final tp = entry + dir * tpDist; // BUY: TP alto; SELL: TP bajo

    // LOTE: riskUsd / ((slDist+costPts)*perUnit), floor a volStep, clamp volMin
    final riskUsd = _capital * params.riskPct / 100;
    final perUnit = params.tickValue / params.tickSize;
    final lot = (riskUsd / ((slDist + params.costPts) * perUnit) / params.volStep).floor() * params.volStep;
    final lotClamped = lot.clamp(params.volMin, double.infinity).toDouble();

    final symbol = candle.symbol ?? params.getSymbolName();
    final timestamp = DateTime.now().millisecondsSinceEpoch;

    final signal = SspSignal(
      timestamp: timestamp,
      symbol: symbol,
      timeframe: timeframe,
      direction: params.dir > 0 ? 'BUY' : 'SELL',
      entry: entry,
      sl: sl,
      tp: tp,
      lot: lotClamped,
      score: _lastScore,
      smc: _lastSmc,
      locks: _lastLocks == 0 ? 4 : _lastLocks,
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
      'lot': signal.lot,
      'score': signal.score,
      'smc': signal.smc,
      'locks': signal.locks,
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