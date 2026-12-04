import 'package:flutter/material.dart';

import '../../core/deriv_feed.dart';
import '../../engine/ssp_engine.dart';
import '../../services/sss_service.dart';

/// Página de gráfico con velas reales, símbolos Boom/Crash, temporalidades y overlays SSP
class ChartPage extends StatefulWidget {
  final DerivFeedController feedController;
  final SspEngine engine;
  final SspForegroundTask foregroundTask;

  const ChartPage({
    super.key,
    required this.feedController,
    required this.engine,
    required this.foregroundTask,
  });

  @override
  State<ChartPage> createState() => _ChartPageState();
}

class _ChartPageState extends State<ChartPage> with SingleTickerProviderStateMixin {
  late PageController _pageController;
  late TabController _tabController;
  final List<Candle> _recentCandles = [];
  Candle? _liveCandle;
  final Set<OverlayType> _activeOverlays = {
    OverlayType.fvg,
    OverlayType.orderBlock,
    OverlayType.breaker,
    OverlayType.bos,
    OverlayType.choch,
    OverlayType.mss,
    OverlayType.sweep,
    OverlayType.pd,
    OverlayType.swing,
    OverlayType.pinbar,
    OverlayType.engulfing,
    OverlayType.slTp,
  };
  final List<String> _symbols = [];
  final Set<String> _selectedSymbols = {};
  String _selectedSymbol = 'BOOM1000';
  SspTimeframe _selectedTimeframe = kSspTimeframes.firstWhere((t) => t.timeframe == 'M5');
  SspSignal? _lastSignal;
  SspEngineSnapshot _snapshot = SspEngineSnapshot();
  List<DerivSymbol> _availableSymbols = [];

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _tabController = TabController(vsync: this, length: 2);

    _symbols.addAll(widget.engine.monitoredSymbols);
    if (_symbols.isEmpty) _symbols.addAll(const ['BOOM1000', 'CRASH1000']);
    _selectedSymbols.addAll(_symbols);
    _selectedSymbol = _symbols.first;
    _snapshot = widget.engine.snapshot(symbol: _selectedSymbol, timeframe: _selectedTimeframe.timeframe);

    _availableSymbols = widget.feedController.availableSymbols;

    _listenToEngine();
    _listenToFeed();
  }

  @override
  void dispose() {
    _pageController.dispose();
    _tabController.dispose();
    super.dispose();
  }

  void _listenToEngine() {
    widget.engine.onSignal.listen((signal) {
      if (!mounted) return;
      setState(() {
        _lastSignal = signal;
        _snapshot = widget.engine.snapshot(symbol: _selectedSymbol, timeframe: _selectedTimeframe.timeframe);
      });
    });
  }

  void _listenToFeed() {
    // Símbolos Boom/Crash dinámicos desde Deriv active_symbols
    widget.feedController.availableSymbolsStream.listen((symbols) {
      if (!mounted) return;
      setState(() {
        _availableSymbols = symbols;
        for (final s in symbols) {
          if (!_symbols.contains(s.symbol)) _symbols.add(s.symbol);
        }
      });
    });

    // Velas cerradas
    widget.feedController.closedCandleStream.listen((Candle candle) {
      if (!mounted) return;
      setState(() {
        if (candle.symbol == null || candle.symbol == _selectedSymbol || _selectedSymbols.contains(candle.symbol)) {
          _recentCandles.add(candle);
          if (_recentCandles.length > 200) _recentCandles.removeAt(0);
        }
        _refreshSnapshot();
      });
    });

    // Vela en formación (viva)
    widget.feedController.liveCandleStream.listen((Candle candle) {
      if (!mounted) return;
      setState(() {
        if (candle.symbol == null || candle.symbol == _selectedSymbol || _selectedSymbols.contains(candle.symbol)) {
          _liveCandle = candle;
        }
        _refreshSnapshot();
      });
    });
  }

  void _refreshSnapshot() {
    _snapshot = widget.engine.snapshot(symbol: _selectedSymbol, timeframe: _selectedTimeframe.timeframe);
  }

  List<Candle> get _candlesForSelected {
    final all = widget.feedController.getAllCandles(_selectedSymbol);
    final filtered = all.where((c) => c.symbol == null || c.symbol == _selectedSymbol).toList();
    if (filtered.isNotEmpty) return filtered;
    return _recentCandles.where((c) => c.symbol == null || c.symbol == _selectedSymbol).toList();
  }

  // --- Selección ---

  Future<void> _onSymbolSelected(String symbol) async {
    setState(() {
      _selectedSymbol = symbol;
      _selectedSymbols.add(symbol);
      _recentCandles.clear();
      _liveCandle = null;
    });
    await _applySymbolSelection();
  }

  Future<void> _applySymbolSelection() async {
    await widget.feedController.setSymbols(_selectedSymbols.toList());
    widget.engine.clearHistory();
    if (!mounted) return;
    setState(() => _refreshSnapshot());
  }

  Future<void> _onTimeframeSelected(SspTimeframe tf) async {
    setState(() {
      _selectedTimeframe = tf;
      _recentCandles.clear();
      _liveCandle = null;
    });
    await widget.feedController.setTimeframe(tf.timeframe, tf.granularity);
    widget.engine.setTimeframe(tf.timeframe);
    widget.engine.clearHistory();
    if (!mounted) return;
    setState(() => _refreshSnapshot());
  }

  void _onOverlayToggled(OverlayType type) {
    setState(() {
      if (_activeOverlays.contains(type)) {
        _activeOverlays.remove(type);
      } else {
        _activeOverlays.add(type);
      }
    });
  }

  void _showSymbolSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) {
        final symbols = <String>{
          ..._symbols,
          ..._availableSymbols.map((s) => s.symbol),
          'BOOM1000', 'BOOM900', 'BOOM600', 'BOOM500', 'BOOM300', 'BOOM150', 'BOOM50',
          'CRASH1000', 'CRASH900', 'CRASH600', 'CRASH500', 'CRASH300', 'CRASH150', 'CRASH50',
        }.toList()..sort();

        return StatefulBuilder(
          builder: (context, setSheetState) {
            return DraggableScrollableSheet(
              expand: false,
              builder: (_, controller) => ListView(
                controller: controller,
                children: [
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: Text('Símbolos Boom/Crash', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: symbols.map((symbol) {
                        final selected = _selectedSymbols.contains(symbol);
                        return FilterChip(
                          label: Text(symbol),
                          selected: selected,
                          onSelected: (_) {
                            setSheetState(() {});
                            setState(() {
                              if (selected) {
                                _selectedSymbols.remove(symbol);
                              } else {
                                _selectedSymbols.add(symbol);
                                _selectedSymbol = symbol;
                              }
                            });
                            _applySymbolSelection();
                          },
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // --- UI ---

  @override
  Widget build(BuildContext context) {
    final overlays = _activeOverlays;
    final candles = _candlesForSelected;
    final live = _liveCandle;
    final allCandles = [...candles.where((c) => c.isClosed), if (live != null) live];

    return Scaffold(
      appBar: AppBar(
        title: const Text('SSP Chart'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(96),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.candlestick_chart),
                        label: Text(_selectedSymbol),
                        onPressed: _showSymbolSheet,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<SspTimeframe>(
                        value: _selectedTimeframe,
                        items: kSspTimeframes
                            .map((t) => DropdownMenuItem(value: t, child: Text(t.label)))
                            .toList(),
                        onChanged: (t) { if (t != null) _onTimeframeSelected(t); },
                        decoration: const InputDecoration(labelText: 'Temporalidad', isDense: true),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 4,
                  children: _selectedSymbols.take(4).map((s) {
                    return InputChip(
                      label: Text(s),
                      selected: s == _selectedSymbol,
                      onSelected: (_) => _onSymbolSelected(s),
                      onDeleted: _selectedSymbols.length > 1
                          ? () {
                              setState(() => _selectedSymbols.remove(s));
                              _applySymbolSelection();
                            }
                          : null,
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        ),
        actions: [
          IconButton(icon: const Icon(Icons.tune), onPressed: _showOverlaySheet, tooltip: 'Overlays'),
          IconButton(
            icon: const Icon(Icons.tag),
            onPressed: _showSymbolSheet,
            tooltip: 'Símbolos',
          ),
        ],
      ),
      body: Column(
        children: [
          // Controles de overlays rápidos
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Wrap(
              spacing: 4,
              children: OverlayType.values.map((t) {
                return FilterChip(
                  label: Text(_getOverlayLabel(t)),
                  selected: _activeOverlays.contains(t),
                  onSelected: (_) => _onOverlayToggled(t),
                );
              }).toList(),
            ),
          ),
          // Gráfico de velas + overlays
          Expanded(child: _buildCandlestickChart(allCandles, overlays)),
          // Panel de análisis SSP
          _buildAnalysisPanel(),
          // Panel de overlays activos
          _buildOverlaysPanel(overlays),
          // Zonas activas OB/FVG/breakers
          _buildZonesPanel(),
        ],
      ),
      floatingActionButton: _buildFloatingActionButton(),
    );
  }

  void _showOverlaySheet() {
    showModalBottomSheet<void>(
      context: context,
      builder: (_) => ListView(
        children: OverlayType.values.map((t) {
          return CheckboxListTile(
            title: Text(_getOverlayLabel(t)),
            value: _activeOverlays.contains(t),
            onChanged: (_) => _onOverlayToggled(t),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildCandlestickChart(List<Candle> candles, Set<OverlayType> overlays) {
    if (candles.isEmpty) {
      return const Center(child: Text('Sin datos de mercado - esperando conexión WS'));
    }
    return Stack(
      children: [
        Positioned.fill(
          child: InteractiveViewer(
            child: CustomPaint(
              painter: CandlestickChartPainter(
                candles: candles,
                snapshot: _snapshot,
                activeOverlays: overlays,
                lastSignal: _lastSignal,
              ),
              child: const SizedBox.expand(),
            ),
          ),
        ),
        // Capa de superposiciones
        _buildOverlaysLayer(overlays),
      ],
    );
  }

  /// Capa de superposiciones (zonas, líneas, labels)
  Widget _buildOverlaysLayer(Set<OverlayType> overlays) {
    if (overlays.isEmpty) return const SizedBox.shrink();
    return Positioned(
      top: 4,
      right: 4,
      child: Row(
        children: [
          if (overlays.contains(OverlayType.fvg)) const Icon(Icons.layers, size: 14, color: Colors.cyan),
          if (overlays.contains(OverlayType.orderBlock)) const Icon(Icons.crop_square, size: 14, color: Colors.amber),
          if (overlays.contains(OverlayType.bos)) const Icon(Icons.horizontal_rule, size: 14, color: Colors.blue),
          if (overlays.contains(OverlayType.sweep)) const Icon(Icons.swap_vert, size: 14, color: Colors.orange),
        ],
      ),
    );
  }

  Widget _buildAnalysisPanel() {
    final s = _snapshot;
    return Container(
      padding: const EdgeInsets.all(8),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          Chip(label: Text('locks ${s.locks}/4')),
          Chip(label: Text('Score ${s.score}/6')),
          Chip(label: Text('SMC ${s.smc}/3')),
          Chip(label: Text('FVG ${s.activeFvgCount}')),
          Chip(label: Text('OB ${s.activeObCount}')),
          Chip(label: Text('mTrend ${s.mTrend.toInt()}')),
          Chip(label: Text('MSS ${s.mss ? "on" : "off"}')),
          Chip(label: Text('PD ${s.pd == 1 ? "discount" : s.pd == -1 ? "premium" : "neutral"}')),
          Chip(label: Text('Pinbar ${s.pinbar ? "sí" : "no"}')),
          Chip(label: Text('Engulfing ${s.engulfing ? "sí" : "no"}')),
          Chip(label: Text('EMA ${s.ema50.toStringAsFixed(2)}')),
          Chip(label: Text('RSI ${s.rsi14.toStringAsFixed(1)}')),
          Chip(label: Text('EQH ${s.lastEqh?.toStringAsFixed(4) ?? "-"}')),
          Chip(label: Text('EQL ${s.lastEql?.toStringAsFixed(4) ?? "-"}')),
        ],
      ),
    );
  }

  Widget _buildOverlaysPanel(Set<OverlayType> overlays) {
    final active = overlays.where((t) => t.isActive).toList();
    if (active.isEmpty) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.all(4),
      padding: const EdgeInsets.all(4),
      child: Wrap(
        spacing: 4,
        children: active.map((overlay) => _buildOverlayChip(overlay)).toList(),
      ),
    );
  }

  Widget _buildOverlayChip(OverlayType type) {
    return FilterChip(
      label: Text(_getOverlayLabel(type)),
      selected: true,
      backgroundColor: _getOverlayColor(type),
      onSelected: (_) => _onOverlayToggled(type),
    );
  }

  Widget _buildZonesPanel() {
    final zones = _snapshot.activeZones.where((z) => z['active'] != false).toList();
    if (zones.isEmpty) return const SizedBox.shrink();
    return Container(
      height: 120,
      padding: const EdgeInsets.all(4),
      child: ListView.builder(
        itemCount: zones.length,
        itemBuilder: (_, i) {
          final z = zones[i];
          return ListTile(
            dense: true,
            title: Text(z['type']?.toString() ?? 'zona'),
            subtitle: Text('top ${(z['top'] as num?)?.toStringAsFixed(4) ?? "-"} bot ${(z['bot'] as num?)?.toStringAsFixed(4) ?? "-"}'),
          );
        },
      ),
    );
  }

  Color _getOverlayColor(OverlayType type) {
    switch (type) {
      case OverlayType.fvg: return Colors.cyan;
      case OverlayType.orderBlock: return Colors.amber;
      case OverlayType.zone: return Colors.purple;
      case OverlayType.breaker: return Colors.pink;
      case OverlayType.bos: return Colors.blue;
      case OverlayType.choch: return Colors.deepOrange;
      case OverlayType.mss: return Colors.red;
      case OverlayType.sweep: return Colors.orange;
      case OverlayType.pd: return Colors.teal;
      case OverlayType.swing: return Colors.green;
      case OverlayType.pinbar: return Colors.lightGreen;
      case OverlayType.engulfing: return Colors.lime;
      case OverlayType.slTp: return Colors.white;
      case OverlayType.ema: return Colors.indigo;
      case OverlayType.rsi: return Colors.brown;
    }
  }

  String _getOverlayLabel(OverlayType type) {
    switch (type) {
      case OverlayType.fvg: return 'FVG';
      case OverlayType.orderBlock: return 'OB';
      case OverlayType.zone: return 'Zona';
      case OverlayType.breaker: return 'Breaker';
      case OverlayType.bos: return 'BOS';
      case OverlayType.choch: return 'CHoCH';
      case OverlayType.mss: return 'MSS';
      case OverlayType.sweep: return 'Sweep';
      case OverlayType.pd: return 'PD';
      case OverlayType.swing: return 'Swing';
      case OverlayType.pinbar: return 'Pinbar';
      case OverlayType.engulfing: return 'Engulfing';
      case OverlayType.slTp: return 'SL/TP';
      case OverlayType.ema: return 'EMA';
      case OverlayType.rsi: return 'RSI';
    }
  }

  Widget _buildFloatingActionButton() {
    return FloatingActionButton(
      onPressed: () {
        if (widget.engine.hasActiveSignal) {
          // Navegar a tarjeta de señal o mostrar snackbar
        } else {
          // Buscar última señal exitosa en journal
        }
      },
      child: const Icon(Icons.trending_up),
    );
  }
}

/// Tipos de superposiciones para el gráfico
enum OverlayType {
  fvg,
  orderBlock,
  zone,
  breaker,
  bos,
  choch,
  mss,
  sweep,
  pd,
  swing,
  pinbar,
  engulfing,
  slTp,
  ema,
  rsi;

  bool get isActive =>
      this == OverlayType.fvg ||
      this == OverlayType.orderBlock ||
      this == OverlayType.zone ||
      this == OverlayType.breaker ||
      this == OverlayType.bos ||
      this == OverlayType.choch ||
      this == OverlayType.mss ||
      this == OverlayType.sweep ||
      this == OverlayType.slTp;
}

/// Painter de velas OHLC + overlays SSP
class CandlestickChartPainter extends CustomPainter {
  final List<Candle> candles;
  final SspEngineSnapshot snapshot;
  final Set<OverlayType> activeOverlays;
  final SspSignal? lastSignal;

  CandlestickChartPainter({
    required this.candles,
    required this.snapshot,
    required this.activeOverlays,
    this.lastSignal,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (candles.isEmpty) return;

    final data = candles.length > 100 ? candles.sublist(candles.length - 100) : candles;
    const pad = 8.0;
    final w = size.width;
    final h = size.height;

    var minLow = data.map((c) => c.low).reduce((a, b) => a < b ? a : b);
    var maxHigh = data.map((c) => c.high).reduce((a, b) => a > b ? a : b);
    // incluir zonas OB/FVG en escala
    if (activeOverlays.contains(OverlayType.fvg) || activeOverlays.contains(OverlayType.orderBlock) || activeOverlays.contains(OverlayType.breaker)) {
      for (final z in snapshot.activeZones) {
        final top = _znum(z['top']);
        final bot = _znum(z['bot']);
        if (top > maxHigh) maxHigh = top;
        if (bot < minLow) minLow = bot;
      }
    }
    if (activeOverlays.contains(OverlayType.swing)) {
      if (snapshot.lastSwingHigh != null && snapshot.lastSwingHigh! > maxHigh) maxHigh = snapshot.lastSwingHigh!;
      if (snapshot.lastSwingLow != null && snapshot.lastSwingLow! < minLow) minLow = snapshot.lastSwingLow!;
    }
    if (activeOverlays.contains(OverlayType.slTp) && lastSignal != null) {
      final sig = lastSignal!;
      if (sig.tp > maxHigh) maxHigh = sig.tp;
      if (sig.sl > maxHigh) maxHigh = sig.sl;
      if (sig.tp < minLow) minLow = sig.tp;
      if (sig.sl < minLow) minLow = sig.sl;
      if (sig.entry > maxHigh) maxHigh = sig.entry;
      if (sig.entry < minLow) minLow = sig.entry;
    }

    final span = (maxHigh - minLow).abs() < 1e-9 ? 1.0 : (maxHigh - minLow);
    double y(double price) => h - pad - ((price - minLow) / span) * (h - 2 * pad);
    final candleWidth = (w - 2 * pad) / data.length;
    final bodyWidth = (candleWidth * 0.7).clamp(1.0, 14.0);

    double x(int i) => pad + i * candleWidth + candleWidth / 2;

    // Fondo de zonas FVG/OB/Breaker
    if (activeOverlays.contains(OverlayType.fvg) || activeOverlays.contains(OverlayType.orderBlock) || activeOverlays.contains(OverlayType.breaker) || activeOverlays.contains(OverlayType.zone)) {
      for (final z in snapshot.activeZones) {
        if (z['active'] == false) continue;
        final type = z['type']?.toString() ?? '';
        final isFvg = type == 'fvg';
        final isOb = type == 'orderBlock';
        final isBreaker = type.toLowerCase().contains('breaker');
        final allow =
            (isFvg && activeOverlays.contains(OverlayType.fvg)) ||
            (isOb && activeOverlays.contains(OverlayType.orderBlock)) ||
            (isBreaker && activeOverlays.contains(OverlayType.breaker)) ||
            (!isFvg && !isOb && !isBreaker && activeOverlays.contains(OverlayType.zone));
        if (!allow) continue;
        final top = _znum(z['top']);
        final bot = _znum(z['bot']);
        final paint = Paint()
          ..color = (isFvg ? Colors.cyan : isOb ? Colors.amber : Colors.pink).withValues(alpha: 0.12);
        canvas.drawRect(Rect.fromLTRB(pad, y(top), w - pad, y(bot)), paint);
      }
    }

    // Swing lines
    if (activeOverlays.contains(OverlayType.swing)) {
      final swingPaint = Paint()..color = Colors.green..strokeWidth = 1;
      if (snapshot.lastSwingHigh != null) {
        canvas.drawLine(Offset(pad, y(snapshot.lastSwingHigh!)), Offset(w - pad, y(snapshot.lastSwingHigh!)), swingPaint);
      }
      if (snapshot.lastSwingLow != null) {
        canvas.drawLine(Offset(pad, y(snapshot.lastSwingLow!)), Offset(w - pad, y(snapshot.lastSwingLow!)), swingPaint);
      }
    }

    // Premium/Discount mid
    if (activeOverlays.contains(OverlayType.pd) && snapshot.lastSwingHigh != null && snapshot.lastSwingLow != null) {
      final eq = (snapshot.lastSwingHigh! + snapshot.lastSwingLow!) / 2;
      final paint = Paint()..color = Colors.teal..strokeWidth = 1;
      canvas.drawLine(Offset(pad, y(eq)), Offset(w - pad, y(eq)), paint);
    }

    // Velas
    for (var i = 0; i < data.length; i++) {
      final c = data[i];
      final up = c.close >= c.open;
      final color = up ? Colors.green : Colors.red;
      final cx = x(i);
      // mecha
      canvas.drawLine(Offset(cx, y(c.high)), Offset(cx, y(c.low)), Paint()..color = color..strokeWidth = 1);
      // cuerpo
      final top = y(up ? c.close : c.open);
      final bot = y(up ? c.open : c.close);
      final bodyHeight = (bot - top).abs() < 1 ? 1.0 : (bot - top);
      canvas.drawRect(
        Rect.fromCenter(center: Offset(cx, (top + bot) / 2), width: bodyWidth, height: bodyHeight),
        Paint()..color = color,
      );
    }

    // BOS / CHoCH / MSS approximations on last candle
    if (data.isNotEmpty) {
      final last = data.last;
      final lastX = x(data.length - 1);
      if (activeOverlays.contains(OverlayType.bos)) {
        canvas.drawLine(Offset(lastX - bodyWidth, y(last.close)), Offset(lastX + bodyWidth, y(last.close)), Paint()..color = Colors.blue..strokeWidth = 1);
      }
      if (activeOverlays.contains(OverlayType.choch) && snapshot.mTrend != 0) {
        canvas.drawCircle(Offset(lastX, y(last.close)), 3, Paint()..color = Colors.deepOrange);
      }
      if (activeOverlays.contains(OverlayType.mss) && snapshot.mss) {
        canvas.drawCircle(Offset(lastX, y(last.close) - 4), 3, Paint()..color = Colors.red);
      }
      if (activeOverlays.contains(OverlayType.sweep)) {
        // sweep simplificado si mecha supera cierre
        if (last.upperWick > last.body.abs() || last.lowerWick > last.body.abs()) {
          canvas.drawLine(Offset(lastX, y(last.high)), Offset(lastX, y(last.low)), Paint()..color = Colors.orange..strokeWidth = 2);
        }
      }
      if (activeOverlays.contains(OverlayType.pinbar) && snapshot.pinbar) {
        canvas.drawCircle(Offset(lastX, y(last.close) + 4), 3, Paint()..color = Colors.lightGreen);
      }
      if (activeOverlays.contains(OverlayType.engulfing) && snapshot.engulfing) {
        canvas.drawCircle(Offset(lastX, y(last.close) + 6), 3, Paint()..color = Colors.lime);
      }
    }

    // SL/TP/Entry
    if (activeOverlays.contains(OverlayType.slTp) && lastSignal != null) {
      final sig = lastSignal!;
      void line(double price, Color color) {
        final paint = Paint()..color = color..strokeWidth = 1;
        canvas.drawLine(Offset(pad, y(price)), Offset(w - pad, y(price)), paint);
      }
      line(sig.entry, Colors.white);
      line(sig.sl, Colors.red);
      line(sig.tp, Colors.green);
    }
  }

  double _znum(dynamic v) => v is num ? v.toDouble() : (v is String ? double.tryParse(v) ?? 0 : 0);

  @override
  bool shouldRepaint(covariant CandlestickChartPainter old) =>
      old.candles != candles ||
      old.snapshot != snapshot ||
      old.activeOverlays != activeOverlays ||
      old.lastSignal != lastSignal;
}
