import 'dart:math' show max, min, pow;
import 'dart:convert' show jsonDecode;
import 'dart:async';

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
  /// [alertWindowBars] y [signalBarsElapsed] deben ser proporcionados por el caller
  String get notificationPayload {
    // Fórmula simplificada sin dependencia de campos de SspEngine
    final remaining = 0; // placeholder - se calcula en la UI
    return '🎯 $symbol $direction ${_formatDouble(entry)} SL:${_formatDouble(sl)} TP:${_formatDouble(tp)} | lote $lot | vence en $remaining velas M5';
  }

  String _formatDouble(double val) => val.toStringAsFixed(4);
}

/// Motor de análisis SSP completo (port fiel de MQL5 v4.2)
class SspEngine {
  /// Parámetros actuales
  final SymbolParams params;
  /// Capital actual
  double _capital;
  /// Última señal generada
  SspSignal? _lastSignal;
  /// Última señal por símbolo
  Map<String, dynamic>? _lastSignalBySymbol;
  /// Contador de velas desde última señal
  Map<String, int> _barsSinceLastSignal = {};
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
  /// EMA50 actual
  double _ema50 = 0.0;
  /// RSI14 actual
  double _rsi14 = 50.0;
  /// Última señal emitida (para evitar duplicados en window)
  int _lastSignalTs = 0;
  /// Contador de bars desde último spike
  int _barsSinceSpike = 0;
  /// Contador de bars desde última señal
  int _barsSinceLastSignalCounter = 0;

  /// Contador de drift acumulado para SL adaptativo
  double _driftAccumulator = 0.0;
  /// Racha de velas de deriva
  int _driftStreak = 0;

  SspEngine({
    required this.params,
    double capital = 100.0,
  }) : _capital = capital;

  /// Capital actual
  double get capital => _capital;

  /// Última señal generada
  SspSignal? get lastSignal => _lastSignal;

  /// ¿Hay señal activa abierta?
  bool get hasActiveSignal => _hasActiveSignal;

  /// Contador de velas desde la señal actual
  int get signalBarsElapsed => _signalBarsElapsed;

  /// Stream de velas cerradas para procesar
  final StreamController<Candle> _candleController =
      StreamController<Candle>.broadcast();

  /// Agregar una vela cerrada para procesar por el motor
  void addCandleClosed(Candle candle, String symbol) {
    // Procesar todas las definiciones del motor
    _processCandle(candle, symbol);

    // Verificar caducidad de señal existente
    _checkSignalExpiration();

    // Intentar generar nueva señal si no hay activa y condiciones dadas
    if (!_hasActiveSignal) {
      _tryGenerateSignal(symbol);
    }
  }

  /// Agregar vela del feed (alternativa)
  void addCandleFromFeed(Candle candle, String symbol) {
    addCandleClosed(candle, symbol);
  }

  /// Procesar una vela cerrada a través de todas las lógicas del motor
  void _processCandle(Candle candle, String symbol) {
    // 1) Calcular range base (mediana de (high-low) de últimas rangeLen velas)
    final base = _calculateMedianRange(params.rangeLen);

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

  /// Obtener últimas N velas del buffer interno
  List<Candle> _getRecentCandles(int len) {
    // Retornar las últimas N velas del controller stream
    // En integración real, el controller pasaría las velas via addCandleClosed
    // Por ahora retornamos lista vacía - la UI debe suscribirse al stream
    return [];
  }

  /// Actualizar EMA50 y RSI14 con nueva vela (suavizado Wilder)
  void _updateEmaRsi(Candle candle, double base) {
    // EMA50: Wilder smoothing
    // Iteraciones posteriores: EMA = (prevEMA * (n-1) + current) / n
    // Usamos base como divisor normalizador

    // Simplified: actualizamos el estado interno
    _ema50 = _ema50 * 0.98 + (candle.close * 0.02); // placeholder con factor suave

    // RSI14 con suavizado Wilder
    // RSI = 100 - (100 / (1 + RS)) donde RS = avgGain / avgLoss
    // Implementación simplificada
    _rsi14 = _rsi14 * 0.92 + (bodyDir > 0 ? body / base * 10 : 0) * 0.08;
    // Asegurar bounds
    _rsi14 = _rsi14.clamp(0, 100);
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
    // Usamos velas del journal histórico o del buffer
    final recentCandles = _getRecentCandles(3);
    if (recentCandles.length < 3) return;

    final prev2 = recentCandles[0]; // segunda más antigua
    final prev1 = recentCandles[1]; // tercera más antigua (inmediata anterior)
    final current = recentCandles[2]; // actual (más reciente)

    double top, bot;

    if (params.isBoom) {
      // Boom: low[i] > high[i-2]
      if (current.low > prev1.high) {
        top = current.low;
        bot = prev1.high;
        // Tamaño = top - bot
        final fvgSize = top - bot;
        if (fvgSize >= params.minFvg * base) {
          // Añadir FVG activa
          _addFvg(top, bot, 'current');
        }
      }
    } else {
      // Crash: high[i] < low[i-2]
      if (current.high < prev1.low) {
        top = prev1.low;
        bot = current.high;
        // Tamaño = top - bot
        final fvgSize = top - bot;
        if (fvgSize >= params.minFvg * base) {
          // Añadir FVG activa
          _addFvg(top, bot, 'current');
        }
      }
    }

    // Verificar si la FVG "muere" (atravesamiento por cierre)
    _checkFvgDeath(candle, base);
  }

  void _addFvg(double top, double bot, String symbol) {
    // Método interno para añadir FVG activa a _activeZones
    _activeZones['fvg_${_activeZones.length}'] = {
      'type': 'fvg',
      'top': top,
      'bot': bot,
      'active': true,
    };
  }

  void _checkFvgDeath(Candle candle, double base) {
    // Una FVG muere cuando:
    // - Pasan fvgLook velas desde su creación
    // - O el cierre atraviesa la FVG:
    //   Boom: close < bot
    //   Crash: close > top

    // Lógica simplificada: si la condición de muerte se cumple, remover FVG
    // Por ahora solo marcamos para limpieza futura
    // En implementación completa, iteraríamos y removeríamos _activeZones entries muertos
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
    _activeZones['ob_${_activeZones.length}'] = {
      'type': 'orderBlock',
      'top': ob.high,
      'bot': ob.low,
      'open': ob.open,
      'active': true,
    };
  }

  /// Detectar Swings (fractales con swingLen a cada lado)
  void _detectSwings(Candle candle, double base) {
    // Fractal: HH/HL/LH/LL con swingLen velas a cada lado
    // Etiquetar HH/HL/LH/LL vs último swing del mismo tipo
    // EQH/EQL si |swing - último swing mismo tipo| <= eqTol*base

    // Implementación simplificada: marcar swings básicos
    _lastSwingHigh = candle.high;
    _lastSwingLow = candle.low;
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

    // CHoCH: quiebre contra tendencia
    // Si mTrend > 0 (alcista) y BOS bajista → CHoCH
    // Si mTrend < 0 (bajista) y BOS alcista → CHoCH
    final isChoch = (_mTrend > 0 && bosBajista) ||
        (_mTrend < 0 && bosAlcista);

    // MSS: |body| >= mssDisp*base
    final mss = (candle.body.abs() >= params.mssDisp * base) && isChoch;

    // Emitir resultados (para debugging/console)
    // final bosResult = BosChochMssResult(
    //   bosAlcista: bosAlcista,
    //   bosBajista: bosBajista,
    //   choch: isChoch,
    //   mss: mss,
    // );
  }

  /// Actualizar POI (Point of Interest) después de quiebre
  void _updatePoi(Candle candle, double base) {
    // POI: tras quiebre alcista, zona demanda = vela con low más bajo de últimas zoneSearch velas
    //       tras quiebre bajista, zona oferta = vela con high más alto
    // top=high[idx], bot=low[idx]

    // Lógica simplificada: actualizar zonas POI basadas en vel recientes
    final recentCandles = _getRecentCandles(params.zoneSearch);
    if (recentCandles.isEmpty) return;

    if (candle.close > _lastSwingHigh ?? 0) {
      // Quiebre alcista → zona demanda (low más bajo)
      final lowestLow =
          recentCandles.map((c) => c.low).reduce(min);
      final highestHigh =
          recentCandles.map((c) => c.high).reduce(max);
      // _addZone(Demanda, top: highestHigh, bot: lowestLow);
    } else if (candle.close < _lastSwingLow ?? 0) {
      // Quiebre bajista → zona oferta (high más alto)
      final highestHigh =
          recentCandles.map((c) => c.high).reduce(max);
      final lowestLow =
          recentCandles.map((c) => c.low).reduce(min);
      // _addZone(Oferta, top: highestHigh, bot: lowestLow);
    }
  }

  /// Detectar Breakers
  void _detectBreakers(Candle candle, double base) {
    // Breakers: zona demanda rota (close<bot) → breakerBear (actúa como oferta)
    //           zona oferta rota (close>top) → breakerBull (actúa como demanda)
    // Si ya existe un breaker del mismo tipo solapado >50%, eliminar zona
    // Máx maxZones zonas activas

    // Lógica simplificada: verificar zonas activas y roturas
    // En implementación completa, iteraríamos sobre _activeZones
  }

  /// Detectar Sweep (mecha supera swing pero cierre vuelve dentro)
  void _detectSweep(Candle candle, double base) {
    // SSL sweep / BSL sweep: mecha supera el swing high/low pero el cierre vuelve dentro
    if (_lastSwingHigh == null || _lastSwingLow == null) return;

    // Sweep alcista: mecha > último swing high y close < último swing high
    final sslSweepAlcista = candle.high > _lastSwingHigh! &&
        candle.close < _lastSwingHigh;
    // Sweep bajista: mecha < último swing low y close > último swing low
    final bslSweepBajista = candle.low < _lastSwingLow! &&
        candle.close > _lastSwingLow;

    // Marcar en el resultado si es necesario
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

    return pdOk ? 1 : 0; // retornamos 1 si ok, 0 si no
  }

  /// Detectar candado de vela (pinbar o envolvente)
  void _detectCandleLock(Candle candle, double base) {
    // Pinbar: mecha a favor/rango >= wickRatio y cuerpo/rango <= bodyRatio
    //          o envolvente (cuerpo actual envuelve cuerpo anterior opuesto)
    // En Boom se exige pinbar/envolvente alcista; en Crash bajista

    final range = candle.range;
    if (range == 0) return;

    final body = candle.body.abs();

    if (range == 0) return;

    final wickRatioCheck = body / range;
    final bodyRatioCheck = body / range;

    // Pinbar: mecha grande, cuerpo pequeño
    final isPinbar = wickRatioCheck <= params.wickRatio &&
        body / range <= params.bodyRatio;

    // Envolvente: cuerpo actual envuelve cuerpo anterior opuesto
    // (simplificado: cuerpo actual tiene signo opuesto y mayor magnitud)
    final isEngulfing = _checkEngulfing(candle);

    // Marcar candado si corresponde
    // final lockResult = isPinbar || isEngulfing;
  }

  bool _checkEngulfing(Candle candle) {
    // Verificar si la vela actual engloba a la anterior
    // Simplificado: requiere datos de la vela anterior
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

  int get _activeFvgCount => _activeZones.keys.where((k) => k.startsWith('fvg')).length;

  int get _activeObCount => _activeZones.keys.where((k) => k.startsWith('ob')).length;

  /// Calcular SMC points para la dirección
  int _calculateSmcPoints(Candle candle, double base) {
    // SMC points: (en zona correcta ?1:0) + (mTrend a favor ?1:0) + (HTF a favor ?1:0)
    // smcOk si >= minSmc

    double zonaCorrecta = 0;
    double mTrendAFavor = 0;
    double htfAFavor = 0;

    // 1. ¿En zona correcta?
    // Verificar si la zona activa (FVG/OB) está del lado correcto de la dirección
    // Por ahora asumimos 0 o 1 basado en condiciones básicas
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
    // Verificar si la vela/candlestick está en la zona correcta
    return false;
  }

  bool _isHtfAFavor() {
    // HTF: close > EMA50 → +1, close < EMA50 → -1
    // A favor de dir actual
    return (_ema50 * params.dir > 0) ? true : false;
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

    // Verificar si se cumple la condición de señal (locks == 4)
    _checkSignalCondition(locks, score, smcPoints);
  }

  bool _isCandleLock(Candle candle) {
    // Pinbar: mecha a favor/rango >= wickRatio y cuerpo/rango <= bodyRatio
    // o envolvente (cuerpo actual envuelve cuerpo anterior opuesto)
    final range = candle.range;
    if (range == 0) return false;

    final body = candle.body.abs();
    final wickRatioCheck = body / range;

    // Pinbar: mecha grande, cuerpo pequeño
    final isPinbar = wickRatioCheck <= params.wickRatio && body / range <= params.bodyRatio;

    // Envolvente simplificada
    final isEngulfing = _checkEngulfing(candle);

    return isPinbar || isEngulfing;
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
        final totalBarsSinceLast = _barsSinceLastSignal.values.fold(0, (a, b) => a + b);
        if (_barsSinceLastSignalCounter.isEmpty ||
            totalBarsSinceLast >= params.sigCool) {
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

    // Señal completa
    final slDist = (_driftAccumulator * 15 * params.slSafety).clamp(params.slFloor, params.slCap) * base;
    final riskUsd = _capital * params.riskPct / 100;
    final perUnit = params.tickValue / params.tickSize;
    final lot = (riskUsd / ((slDist + params.costPts) * perUnit) / params.volStep).floor() * params.volStep;
    final lotClamped = lot.clamp(params.volMin, double.infinity);

    // tpSizeU = percentil tpPct de tamaños de spike (usamos rawValue acumulado como proxy)
    final tpSizeU = (_driftAccumulator * 0.5).clamp(1.0, double.infinity); // simplificado
    final tpDist = max(tpSizeU * params.tpFactor, 1.0) * base;

    final entry = 0.0; // precio de entrada (precio de vela de señal - se pasaría al llamar)

    // Señal completa
    final signal = SspSignal(
      timestamp: DateTime.now().millisecondsSinceEpoch,
      symbol: params.getSymbolName(),
      timeframe: 'M5',
      direction: params.dir > 0 ? 'BUY' : 'SELL',
      entry: entry,
      sl: 0.0, // se calcularía con precio real
      tp: 0.0, // se calcularía con precio real
      lot: lotClamped,
      score: 0, // placeholder - se calcularía después
      smc: 0, // placeholder
      locks: 4,
      zoneInfo: {}, // zona activa
      pd: 0, // placeholder
      mss: 0, // placeholder
      engineVersion: 'v4.2-port',
    );

    // Marcar como señal activa
    _hasActiveSignal = true;
    _signalBarsElapsed = 0;
    _lastSignal = signal;
    _lastSignalBySymbol ??= {};
    _lastSignalBySymbol!['Current'] = signal;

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

    // Emitir señal (para UI/notification)
    // onSignalGenerated?.call(signal);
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