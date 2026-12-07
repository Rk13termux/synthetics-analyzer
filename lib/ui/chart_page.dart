import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';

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

    // Consumir las velas cerradas (closedCandles) para el grafico
    final closedCandles = candles.where((c) => c.isClosed).toList();
    final spots = <CandlestickSpot>[
      for (var i = 0; i < closedCandles.length; i++)
        CandlestickSpot(
          x: (closedCandles[i].openTime / 1000).toDouble(),
          open: closedCandles[i].open,
          high: closedCandles[i].high,
          low: closedCandles[i].low,
          close: closedCandles[i].close,
        ),
    ];

    return Stack(
      children: [
        Positioned.fill(
          child: CandlestickChart(
            CandlestickChartData(
              candlestickSpots: spots,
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
          Chip(label: Text('Score ${s.score}/10')),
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
