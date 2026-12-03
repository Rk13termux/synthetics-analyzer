import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../engine/ssp_engine.dart';
import '../../core/deriv_feed.dart';

/// Página de gráfico con velas M5 y overlays de análisis SSP
class ChartPage extends StatefulWidget {
  final DerivFeedController feedController;
  final SspEngine engine;
  final SspForegroundTask foregroundTask;

  const ChartPage({
    Key? key,
    required this.feedController,
    required this.engine,
    required this.foregroundTask,
  }) : super(key: key);

  @override
  State<ChartPage> createState() => _ChartPageState();
}

class _ChartPageState extends State<ChartPage>
    with SingleTickerProviderStateMixin {
  late PageController _pageController;
  late TabController _tabController;
  late List<Candle> _recentCandles = [];
  late Candle? _liveCandle;
  late double _lastSwingHigh = 0;
  late double _lastSwingLow = 0;
  late Set<OverlayType> _activeOverlays = {};
  int _selectedSymbolIndex = 0;
  final List<String> _symbols = [];

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _tabController = TabController(vsync: this, length: 2);
    _symbols = List.from(widget.engine.monitoredSymbols);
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
    // Escuchar actualizaciones del engine
    // _engine.lastSignal.listen((signal) {
    //   setState(() {});
    // });
  }

  void _listenToFeed() {
    // Escuchar velas cerradas del feed
    _feedController.closedCandleStream.listen((Candle candle) {
      setState(() {
        _recentCandles.add(candle);
        // Mantener solo últimas 200 velas cerradas
        if (_recentCandles.length > 200) _recentCandles.removeAt(0);
      });
    });

    // Escuchar velas en formación (vivas)
    _feedController.liveCandleStream.listen((Candle candle) {
      setState(() => _liveCandle = candle);
    });
  }

  /// Determinar tipos de overlay basados en el estado actual del engine
  Set<OverlayType> _calcularOverlays() {
    final overlays = <OverlayType>{};

    // 1. FVG vigentes
    if (widget.engine is SspEngine) {
      final sspEngine = widget.engine as SspEngine;
      // Verificar FVG activos - acceso simplificado
      if (sspEngine._activeFvgCount > 0) {
        overlays.add(OverlayType.fvg);
      }
    }

    // 2. Order Blocks vigentes
    if (widget.engine is SspEngine) {
      final sspEngine = widget.engine as SspEngine;
      if (sspEngine._activeObCount > 0) {
        overlays.add(OverlayType.orderBlock);
      }
    }

    // 3. Swing labels (últimos HH/HL)
    // Se añaden en el builder basado en _lastSwingHigh/Low

    return overlays;
  }

  @override
  Widget build(BuildContext context) {
    final base = 1.0; // cálculo real vendría del engine

    final overlays = _calcularOverlays();

    return Scaffold(
      appBar: AppBar(
        title: const Text('SSP Chart'),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'M5'),
            Tab(text: 'H1'),
          ],
        ),
        actions: [
          // Botón de símbolos
          PopupMenuButton<String>(
            onSelected: (String selected) {
              // Suscribirse al símbolo seleccionado (máx 2)
              // if (!_feedController.isSubscribed(selected)) {
              //   widget.feedController.subscribeSymbol(selected);
              // }
            },
            itemBuilder: (BuildContext context) {
              return _symbols.map((String symbol) {
                return PopupMenuItem<String>(
                  value: symbol,
                  child: Text(symbol),
                );
              }).toList();
            },
          ),
        ],
      ),
      body: Column(
        children: [
          // Gráfico de velas
          Expanded(
            child: _buildCandleChart(overlays),
          ),
          // Panel de estado de overlays
          _buildOverlaysPanel(_activeOverlays),
        ],
      ),
      floatingActionButton: _buildFloatingActionButton(),
    );
  }

  /// Construir el gráfico de velas con overlays
  Widget _buildCandleChart(Set<OverlayType> overlays) {
    return Stack(
      children: [
        // Gráfico de velas
        _buildCandlesGrid(overlays),
        // Capa de superposiciones (zonas, líneas, labels)
        _buildOverlaysLayer(overlays),
      ],
    );
  }

  /// Construir grid de velas
  Widget _buildCandlesGrid(Set<OverlayType> overlays) {
    final recent = _recentCandles.reversed.toList();
    if (recent.isEmpty) {
      return const Center(child: Text('Sin datos de mercado - esperando conexión WS'));
    }

    return ListView.builder(
      padding: const EdgeInsets.all(4),
      itemCount: recent.length > 100 ? 100 : recent.length,
      itemBuilder: (context, index) {
        final candle = recent[index];
        return _buildCandleCard(candle, overlays);
      },
    );
  }

  /// Tarjeta individual de vela
  Widget _buildCandleCard(Candle candle, Set<OverlayType> overlays) {
    final isClosed = candle.isClosed;
    final isAlcista = candle.body > 0;
    final color = isAlcista ? Colors.green : Colors.red;

    return Card(
      color: isClosed ? color.withOpacity(0.1) : Colors.transparent,
      margin: const EdgeInsets.symmetric(vertical: 2, horizontal: 4),
      child: ListTile(
        title: Text(
          '${candle.openTime.toInt()}',
          style: TextStyle(
            color: color,
            fontSize: 10,
            fontWeight: isClosed ? FontWeight.bold : FontWeight.normal,
          ),
        ),
        subtitle: Text(
          'O: ${candle.open.toStringAsFixed(2)} C: ${candle.close.toStringAsFixed(2)}',
          style: const TextStyle(fontSize: 8),
        ),
        trailing: _buildCandleIndicators(candle, color),
      ),
    );
  }

  /// Indicadores en la tarjeta de vela
  Widget _buildCandleIndicators(Candle candle, Color color) {
    final range = candle.range;
    if (range == 0) return const SizedBox.shrink();

    final body = candle.body.abs();
    final wickRatio = range > 0 ? body / range : 0.0;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Cuerpo
        Container(
          width: body * 2,
          height: 6,
          color: color,
        ),
        const SizedBox(width: 4),
        // Mecha superior (flecha hacia arriba)
        Tooltip(
          message: 'Mecha: ${candle.upperWick.toStringAsFixed(2)}',
          child: const Icon(Icons.arrow_upward, size: 12, color: Colors.grey),
        ),
        const SizedBox(width: 4),
        // Mecha inferior
        Tooltip(
          message: 'Mecha: ${candle.lowerWick.toStringAsFixed(2)}',
          child: const Icon(Icons.arrow_downward, size: 12, color: Colors.grey),
        ),
      ],
    );
  }

  /// Panel de superposiciones activas
  Widget _buildOverlaysPanel(Set<OverlayType> overlays) {
    final active = overlays.where((t) => t.isActive).toList();

    if (active.isEmpty) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.all(4),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.black87.withOpacity(0.8),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Wrap(
        spacing: 4,
        children: active.map((overlay) => _buildOverlayChip(overlay)).toList(),
      ),
    );
  }

  /// Chip de overlay
  Widget _buildOverlayChip(OverlayType type) {
    final color = _getOverlayColor(type);
    final label = _getOverlayLabel(type);

    return FilterChip(
      label: Text(label),
      selected: true,
      backgroundColor: color,
      onSelected: (_) {},
    );
  }

  Color _getOverlayColor(OverlayType type) {
    switch (type) {
      case OverlayType.fvg:
        return Colors.cyan; // Colors.aqua no existe en Material design
      case OverlayType.orderBlock:
        return Colors.yellow;
      case OverlayType.zone:
        return Colors.purple;
      case OverlayType.breaker:
        return Colors.pink;
      default:
        return Colors.grey;
    }
  }

  String _getOverlayLabel(OverlayType type) {
    switch (type) {
      case OverlayType.fvg:
        return 'FVG';
      case OverlayType.orderBlock:
        return 'OB';
      case OverlayType.zone:
        return 'Zona';
      case OverlayType.breaker:
        return 'Breaker';
      default:
        return '?';
    }
  }

  /// Botón flotante de señal
  Widget _buildFloatingActionButton() {
    return FloatingActionButton(
      onPressed: () {
        // Verificar si hay señal disponible
        if (widget.engine.hasActiveSignal) {
          // Navegar a tarjeta de señal o mostrar snackbar
          // final signal = widget.engine.lastSignal;
          // TODO: Mostrar tarjeta de señal
        } else {
          // Buscar última señal exitosa en journal
          // TODO: Mostrar señal anterior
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
  sweep;

  /// Indica si este tipo tiene representación visual activa
  bool get isActive =>
      this == OverlayType.fvg ||
      this == OverlayType.orderBlock ||
      this == OverlayType.zone ||
      this == OverlayType.breaker;
}