# SSP Cockpit — Documento de arquitectura y lógica

Este documento resume la lógica y la estructura de la aplicación Android **SSP Cockpit** (paquete `apksintetico`, versión `1.0.0+1`) para entrega a un desarrollador que deba continuar, auditar o mantener el proyecto.

---

## 1. Propósito

La aplicación analiza en tiempo real los **índices sintéticos de Deriv (Boom / Crash)** y, sobre esa información, genera **señales de trading** mediante un motor de análisis portado del indicador SSP (TradingView / MQL5, versión `v4.2-port`).

Regla de diseño: **no hay LLM dentro de la aplicación**. Toda la lógica técnica está implementada en Dart puro y ejecuta en el dispositivo.

---

## 2. Mapa de la arquitectura

La app se organiza en cinco bloques lógicos:

| Bloque | Archivo | Responsabilidad |
|---|---|---|
| Entrada | `lib/main.dart` | Creación de instancias, cableado feed → engine → UI, `runZonedGuarded`, foreground task. |
| Datos | `lib/core/deriv_feed.dart` | Controlador WebSocket de Deriv, modelos (`Candle`, `DerivSymbol`, `SspTimeframe`, `SspEngineState`) y streams. |
| Análisis | `lib/engine/ssp_engine.dart` | Motor SSP completo: indicadores, zonas, score, locks y generación de señales. |
| Servicios | `lib/services/sss_service.dart` | Foreground task, journal JSONL, settings y notificaciones. |
| Presentación | `lib/ui/home_page.dart`, `lib/ui/chart_page.dart`, `lib/ui/settings_page.dart` | Pantallas y pintado del gráfico. |

Flujo general de datos:

```
DerivFeedController (WebSocket)
    │
    ├── Stream closedCandle ──▶ engine.addCandleClosed ──▶ SspEngine ──▶ onSignal
    │
    ├── Stream liveCandle  ──▶ UI (chart + panel de mercado)
    │
    └── Stream state ──▶ HomePage (centinela / conexión)
```

---

## 3. Flujo de datos completo

1. `main()` crea `SspSettings`, `DerivFeedConfig`, `DerivFeedController`, `SspEngine`, `SspJournal` y `SspForegroundTask`.
2. Se suscribe `feedController.closedCandleStream` a `engine.addCandleClosed`. Se hace **antes** de conectar para no perder el historial inicial.
3. `feedController.connect()` abre el WebSocket y suscribe los símbolos configurados.
4. El motor procesa cada vela cerrada y, cuando las condiciones se cumplen, genera `SspSignal` y la emite por `engine.onSignal`.
5. `SspForegroundTask` recibe la señal, la guarda en el journal y dispara la notificación (sonido + vibración).
6. Las streams de velas y de estado alimentan a las pantallas.

---

## 4. DerivFeedController (`lib/core/deriv_feed.dart`)

### 4.1 Endpoint y conexión

- Endpoint activo: `wss://api.derivws.com/trading/v1/options/ws/public?app_id=${config.appId}`
- El campo `apiToken` existe en la config pero **no se envía**: el canal público no lo requiere y el mensaje `authorize` fue rechazado con `UnknownMethod`.
- Reconexión con backoff exponencial: intervalos 1, 2, 4, 8, 16, 30 segundos (máximo 30 s).
- Keepalive: ping cada 25 segundos.

### 4.2 Suscripciones

Por cada símbolo de `config.symbols` (por defecto `BOOM1000` si está vacío):

```json
{
  "ticks_history": "BOOM1000",
  "adjust_start_time": 1,
  "count": 150,
  "end": "latest",
  "style": "candles",
  "granularity": 300,
  "subscribe": 1
}
```

- `count` fue reducido de 1500 a **150** como mitigación de memoria.
- Se solicita `active_symbols: full` para descubrir los sintéticos.

### 4.3 Mensajes entrantes (`handleMessage`)

| `msg_type` | Acción |
|---|---|
| `ohlc` | `_processOhlc` |
| `candles` | `_processCandlesHistory` |
| `tick` | `_processTick` |
| `active_symbols` | `_processActiveSymbols` |
| `error` | Cambia el estado a `error` |
| `pong` / `subscribe` / `success` / `auth` / `info` / resto | Ignorados |

### 4.4 Lógica de velas

- `_processOhlc`: emite la vela como **viva**, y si el `openTime` cambia respecto a la vela anterior, cierra la anterior.
- `_processCandlesHistory`: ordena por `openTime`; la última vela puede estar en formación; el resto se agregan como cerradas.
- `_processTick`: actualiza la vela viva con el quote del tick (high/low/close).
- `_emitLive`: mantiene `_candleBuffer` (máx. 1000) y `_symbolCandles` (máx. 500 en formación, 1000 cerradas por símbolo).

### 4.5 Streams públicos

- `stateStream`: `SspEngineState` (conexión, símbolos suscritos, última señal).
- `closedCandleStream`: velas cerradas para el motor.
- `liveCandleStream`: vela en formación para la UI.
- `availableSymbolsStream`: símbolos Boom/Crash descubiertos.

---

## 5. Motor SSP (`lib/engine/ssp_engine.dart`)

### 5.1 Parámetros (`SymbolParams`)

| Parámetro | Valor por defecto | Significado |
|---|---|---|
| `isBoom` | `true` | Dirección +1 (BUY); Crash usa -1 (SELL). |
| `rangeLen` | 50 | Ventana para mediana de rango base. |
| `spikeMult` | 4.0 | Body mínimo (en multiples de base) para considerar spike. |
| `spikeMerge` | 3 | Bars mínimas desde el spike para validarlo. |
| `fvgLook` | 15 | Ventana de vida de una FVG. |
| `minFvg` | 0.30 | Tamaño mínimo de FVG (en multiples de base). |
| `obMult` | 2.0 | Body mínimo para considerar Order Block. |
| `obLook` | 20 | Ventana de vida de un OB. |
| `emaLen` | 50 | EMA para tendencia. |
| `rsiLen` | 14 | RSI (suavizado Wilder). |
| `rsiLow` / `rsiHigh` | 30 / 70 | Umbrales RSI extremos. |
| `minScore` | 5 | Score mínimo (0-6) para contar el candado de score. |
| `postCool` | 5 | Bars desde el spike requeridas antes de evaluar señal. |
| `sigCool` | 4 | Cooldown (en bars) entre señales consecutivas. |
| `minSmc` | 2 | Puntos SMC mínimos para validar estructura. |
| `slFloor` / `slSafety` / `slCap` | 3.0 / 1.3 / 12.0 | Stop loss adaptativo (múltiplos de base). |
| `tpPct` / `tpFactor` | 30 / 1.0 | Take profit. |
| `wickRatio` / `bodyRatio` | 0.60 / 0.30 | Patrón pinbar. |
| `eqTol` | 0.3 | Tolerancia para EQH/EQL. |
| `zoneTol` | 0.5 | Tolerancia de zona. |
| `zoneSearch` | 20 | Ventana para POI. |
| `swingLen` | 5 | Fractales de swing. |
| `minStreak` | 3 | Racha mínima de deriva. |
| `mssDisp` | 1.5 | Body mínimo para MSS. |
| `maxZones` | 6 | Máximo de zonas activas. |
| `alertWindowBars` | 3 | Ventanas de vida de la señal. |
| `capital` | 100.0 | Capital inicial. |
| `riskPct` | 2.0 | Riesgo por operación (%). |
| `costPts` / `tickValue` / `tickSize` / `volMin` / `volStep` | 1.0 / 1.0 / 0.01 / 0.01 / 0.01 | Constantes de lote. |

### 5.2 Pipeline por vela cerrada

`_processCandle` ejecuta, en orden:

1. Mediana de rango (high − low) de las últimas `rangeLen` velas → `base`.
2. `bodyDir = close − open`; `body = abs(bodyDir)`.
3. Actualización de EMA50 (suavizado Wilder) y RSI14 (suavizado Wilder).
4. Detección de **spike**.
5. Detección de **drift** y acumulación para SL adaptativo.
6. Detección de **FVG**.
7. Detección de **Order Block**.
8. Detección de **swings** (fractales) y **EQH/EQL**.
9. Detección de **BOS / CHoCH / MSS**.
10. Actualización de **POI** (demanda / oferta tras quiebre).
11. Detección de **breakers**.
12. Detección de **sweep**.
13. Cálculo de **Premium / Discount**.
14. Detección de **candado** (pinbar o engulfing).
15. Cálculo de **score** (0–6).
16. Cálculo de **SMC points** (0–3).
17. Actualización de **locks** y verificación de condición de señal.

### 5.3 Detección de indicadores

- **Spike**: body ≥ `spikeMult × base`; válido si además hay `spikeMerge` bars transcurridas.
- **Drift**: para Boom (dir +1) se considera deriva si close < open; para Crash (dir −1) si close > open. Acumula |body| / base.
- **FVG**: Boom exige low[i] > high[i−2]; Crash exige high[i] < low[i−2]. Vive hasta `fvgLook` velas o hasta que el cierre la atraviese.
- **Order Block**: impulse con body ≥ `obMult × base`; Boom: high[i] supera el máximo de highs[i−1..i−5]; Crash: low[i] inferior al mínimo de lows. El OB es la primera vela de dirección contraria.
- **Swings**: fractales con `swingLen` velas a cada lado; se registran HH/HL/LH/LL y EQH/EQL dentro de la tolerancia `eqTol`.
- **BOS / CHoCH / MSS**: BOS = cierre contra el último swing; CHoCH = quiebre en contra de la tendencia; MSS = CHoCH con |body| ≥ `mssDisp × base`.
- **POI**: tras quiebre alcista (demanda) o bajista (oferta), se fija la zona relevante en las últimas `zoneSearch` velas.
- **Breakers**: una zona rota se convierte en breaker (bear/bull).
- **Sweep**: mecha que supera el swing y el cierre vuelve dentro — implementado, sin emisión de señal todavía.
- **Premium / Discount**: EQ = (swingHigh + swingLow) / 2; PD = 1 si close < EQ (discount), −1 si premium.

### 5.4 Score, SMC y locks

- **Score (máx. 6)**: drift reciente + FVG activa + OB activa + PD en zona + RSI extremo + cierre contra EMA.
- **SMC points (máx. 3)**: zona correcta + tendencia (mTrend) a favor + HTF a favor. Válido si ≥ `minSmc`.
- **Locks (máx. 4)**: ZONA + ESTRUCTURA + VELA + SCORE.

### 5.5 Condición de señal

Se genera señal cuando:

```
locks == 4
AND _barsSinceSpike >= postCool
AND _driftStreak >= minStreak
AND (FVG activa OR OB activa)
AND _barsSinceLastSignal >= sigCool
AND no hay señal activa vigente
```

### 5.6 Cálculo de la operación

```
SL = entry − dir × clamp(driftAcc × 15 × slSafety, slFloor, slCap) × base
TP = entry + dir × max(SL × tpFactor × tpPct / 100, base)
Lote = floor((capital × riskPct / 100) / ((SL + costPts) × perUnit) / volStep) × volStep
```

Donde `entry = candle.close`, `dir = +1` para Boom y `−1` para Crash.

### 5.7 Ciclo de vida de la señal

- Al generarse: se activa (`_hasActiveSignal`), se registra en el journal, se emite por stream.
- Expira cuando `_signalBarsElapsed >= alertWindowBars`.
- Cooldowns: `postCool` desde spike y `sigCool` entre señales.

---

## 6. Interfaz

### 6.1 HomePage (`lib/ui/home_page.dart`)

Elementos visibles en orden:

1. Panel de mercado: último precio, Apertura / Máximo / Mínimo / Cierre de la última vela y símbolo.
2. Semáforo SSP: color por locks (verde ≥ 4, ámbar ≥ 3, rojo < 3), con score y SMC.
3. Estado del centinela: conexión y task en foreground.
4. Botón «Descartar señal» solo si locks ≥ 4.
5. `BottomBar`: exportar journal y modo discreto.

### 6.2 ChartPage (`lib/ui/chart_page.dart`)

- Selector de símbolo (sintéticos Boom/Crash) y temporalidad (M1…D1).
- Multi-símbolo seleccionado.
- Controles de overlays (FVG, OB, breaker, BOS, CHoCH, MSS, sweep, PD, swing, pinbar, engulfing, SL/TP).
- Gráfico: `CustomPaint` con `CandlestickChartPainter` sobre `InteractiveViewer`.
- Panel de análisis con chips (locks, score, SMC, FVG, OB, mTrend, MSS, PD, EMA, RSI, EQH, EQL).
- Panel de zonas activas y overlay de última vela.

### 6.3 SettingsPage (`lib/ui/settings_page.dart`)

- App ID y API token de Deriv; guardado en `SharedPreferences`; reconexión al aplicar.

---

## 7. Servicios (`lib/services/sss_service.dart`)

- `SspForegroundTask`: escucha señales del motor, persiste en journal y emite alerta (sonido + vibración).
- `SspJournal`: JSONL persistido en `SharedPreferences` (`ssp_journal_jsonl`). Métodos: `addSignal`, `getAllSignals`, `searchBySymbol`, `getExpiredSignals`, `exportJournal`.
- `SspSettings`: appId, apiToken, symbols, timeframe, capital, riskPct.

---

## 8. Estado actual del repositorio

- Último commit: `44608b0` — `feat: mostrar datos de mercado (ultimo precio/ultima vela)`.
- Último run de GitHub Actions: **exitoso** (run 23, head `7c93d96`), artefacto `ssp-cockpit-apk`.
- Fixes acumulados relevantes:
  - Endpoint público de Deriv corregido.
  - Eliminación de `authorize`.
  - Zona protegida (`runZonedGuarded`).
  - Historial inicial de velas reducido (150 candles).
  - Journal de señales limitado a 100 entradas.
  - Panel de mercado con OHLC en la pantalla principal.

---

## 9. Limitaciones conocidas y trabajo pendiente

1. El gráfico puede presentar solo una línea en algunos dispositivos/builds; requiere verificación de renderizado.
2. El overlay sweep no emite señales.
3. `notificationPayload` del motor contiene un placeholder.
4. Algunos indicadores usan proxies (por ejemplo HTF con EMA50).
5. Botones de la tarjeta de señal y del FAB quedan sin implementación completa.

---

## 10. Verificación sugerida para el siguiente desarrollador

1. `flutter analyze lib/` — sin errores.
2. `flutter test` — suite de humo debe pasar.
3. `flutter build apk --release -t lib/main.dart`.
4. Instalar vía GitHub Actions y probar con app id `1089`.
5. Revisar logcat en dispositivos con poca RAM.
