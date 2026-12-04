# SSP Cockpit - Android App para Análisis de Índices Sintéticos Deriv

## Visión General

**SSP Cockpit** es una aplicación Android de un solo dispositivo (offline/online mode) para analizar índices sintéticos de Deriv (BOOM/Crash). Toda la lógica de análisis corre determinísticamente en el teléfono — **no hay LLM dentro de la app**, todo es Dart puro.

**Arquitectura:** Sin backend, sin VPS, sin servidor propio. Toda la ejecución es manual en MT5 Android. La app provee análisis técnico en tiempo real con señalización automática basada en el motor SSP portado de MQL5 v4.2.

---

## MÓDULOS ENTREGADOS

### M1: deriv_feed.dart
WebSocket público de Deriv API v3 con:
- Conexión al WebSocket público de Deriv (`wss://api.derivws.com/trading/v1/options/ws/public?app_id={APP_ID}`)
- app_id configurable (1089 por defecto para pruebas)
- Suscripción por símbolo con candles history (count=1500, style=candles)
- Máximo 2 símbolos suscritos simultáneamente
- Keepalive: ping cada 25s
- Reconexión con backoff exponencial (1,2,4,8,16,30s máx)
- Lógica de detección de velas cerradas vs en formación
- Stream de velas cerradas y en vivo

### M2: ssp_engine.dart
Motor de análisis SSP completo (port fiel de MQL5 v4.2) con:
- **Spike detection:** body >= spikeMult*base, barsSinceRaw >= spikeMerge
- **Drift detection:** racha de velas de deriva, SL adaptativo
- **FVG detection:** Fair Value Gap (Boom: low[i]>high[i-2], Crash: high[i]<low[i-2])
- **Order Block detection:** impulso body>=obMult*base, máximo/mínimo de i-1..i-5
- **Swings:** fractales swingLen a cada lado, etiquetado HH/HL/LH/LL
- **BOS/CHoCH/MSS:** quiebre vs último swing, contra tendencia
- **POI:** zona demanda/oferta tras quiebre
- **Breakers:** zona rota → inverter tipo
- **Sweep:** mecha supera swing pero cierre vuelve dentro
- **Premium/Discount:** EQ=(HH+HL)/2, pd=1 si close<EQ
- **HTF:** sesgo H1 cerca de EMA50
- **Score (de 6):** s1..s6 definidos exactamente
- **SMC points:** zona + mTrend + HTF, smcOk si >= minSmc
- **Candado vela:** pinbar o envolvente
- **Locks (4):** ZONA/ESTRUCT/VELA/SCORE
- **Señal:** locks==4 && !raw && barsSinceSpike>=postCool && s1 && (fvgOn||obOn) && barsSinceSignal>=sigCool && !señal vigente
- **SL adaptativo:** md*avgInt*slSafety clampado [slFloor,slCap] * base
- **TP:** percentil tpPct de tamaños de spike * tpFactor * base
- **LOTE:** riskUsd = capital*riskPct/100; perUnit = tickValue/tickSize
- **Caducidad:** alertWindowBars velas

### M3: sss_service.dart
Foreground task, notificaciones y journal:
- Foreground task con notificación persistente "🎯 Centinela SSP activo"
- Permisos: INTERNET, POST_NOTIFICATIONS, FOREGROUND_SERVICE, WAKE_LOCK
- Notificaciones: vibración solo, sin sonido, payload auto-suficiente
- JSONL journal con: ts, symbol, tf, dir, entry, sl, tp, lot, score, smc, locks, resultado_manual, engine_version:"v4.2-port"
- shared_preferences para settings (app_id, símbolos, capital, riesgo, parámetros)
- Exportar/journal compartir

### M4: UI completa
- **Home Page:** SEMÁFORO - locks X/4, score/6, smc/3, PD, HTF, estado centinela
  - PROHIBIDO mostrar precio tickeando en home
  - Solo muestra estadísticas agregadas
- **Chart Page:** k_chart M5 + overlays
  - Zonas demanda verde / oferta rojo ladrillo
  - Breakers morado, FVG aqua, OB amarillo
  - Etiquetas HH/HL/LH/LL, líneas BOS/CHoCH/MSS
  - Marcadores de sweep y spike
  - Vela en formación en vivo
- **Tarjeta de Señal:** dirección, entry, SL, TP, lote, snapshot candados
- **Botones:** [Copiar entry/SL/TP] al portapapeles, [Ver en TradingView], [Descartar]
- **Diálogo de Corroboración:** niveles exactos (top/bot zona, EQ, último swing) para verificar en TradingView <=60s
- **Settings:** app_id, símbolos (máx 2), tf, todos los parámetros SSP, constantes de lote, capital/riesgo, modo discreto
- **Sin conexión:** último estado con badge "SIN CONEXIÓN", nunca pantalla en blanco

### M5: README (este archivo)
- Instalación, permisos OEM
- Cómo obtener app_id en developers.deriv.com
- Cómo llenar constantes de lote desde MT5
- Protocolo de auditoría semanal

---

## ESTRUCTURA DE CARPETAS

```
lib/
├── core/
│   └── deriv_feed.dart     # M1: WebSocket feed
├── engine/
│   └── ssp_engine.dart     # M2: Motor análisis SSP
├── services/
│   └── sss_service.dart    # M3: Foreground task + journal + settings
└── ui/
    ├── home_page.dart      # Página principal semáforo
    └── chart_page.dart     # Página gráfico con overlays
```

---

## INSTALACIÓN Y CONFIGURACIÓN

### Requisitos previos

1. **Flutter SDK:** Ya instalado (verificado: Flutter 3.50.1)
2. **Android Studio:** Para generación de APK
3. **Cuenta Deriv:** Obtener app_id en [developers.deriv.com](https://developers.deriv.com)

### Pasos

1. **Clonar o crear proyecto Flutter:**
   ```bash
   flutter create APKSINTETICO
   ```

2. **Agregar dependencias al `pubspec.yaml`:**
   ```yaml
   dependencies:
     flutter:
       sdk: flutter
     web_socket_channel: ^2.4.0
     k_chart: ^1.0.0        # o el paquete de gráfico que uses
     flutter_foreground_task: ^2.0.0
     flutter_local_notifications: ^16.0.0
     url_launcher: ^6.2.0
     shared_preferences: ^2.2.0
     provider: ^6.0.0
     wakelock: ^0.3.0
   ```

3. **Configurar AndroidManifest.xml:**
   ```xml
   <manifest>
     <uses-permission android:name="android.permission.INTERNET"/>
     <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>
     <uses-permission android:name="android.permission.FOREGROUND_SERVICE"/>
     <uses-permission android:name="android.permission.WAKE_LOCK"/>
     
     <application>
       <!-- Foreground service -->
       <service
         android:name="com.dexterous.flutter.foregroundtask.FlutterForegroundService"
         android:foregroundServiceType="background"/>
     </application>
   </manifest>
   ```

4. **Configurar `settings.json` del proyecto:**
   ```json
   {
     "plugins": {
       "flutter_foreground_task": true
     }
   }
   ```

5. **Obtener app_id en Deriv:**
   - Ir a [developers.deriv.com](https://developers.deriv.com)
   - Registrarse / iniciar sesión
   - Crear una nueva aplicación
   - Obtener el `app_id` (número entero)
   - Configurar en la app: `flutter run -t main.dart --dart-define=APP_ID=1089`
   - O vía SharedPreferences en la pantalla Settings

6. **Configurar constantes de lote desde MT5:**
   - Abrir MT5 Android
   - Ir a Configuración > Cuenta o Símbolo
   - Anotar: `tickValue`, `tickSize`, `volMin`, `volStep`
   - Ingresar en la pantalla Settings de SSP Cockpit
   - Estos valores se usan para calcular lote: `lot = floor(riskUsd/((slDist+costPts)*perUnit)/volStep)*volStep, clamp a volMin`

7. **Permisos OEM (Xiaomi, Samsung, etc.):**
   - Después de instalar, ir a Ajustes > Aplicaciones > SSP Cockpit
   - **Xiaomi:** Ajustes > Aplicaciones > Manejo de batería > "Autorizar" > Exento de optimización
   - **Samsung:** Ajustes > Cuidado de la batería > Protección de aplicación > Exento de optimización
   - **General:** Ajustes > Aplicaciones > SSP Cockpit > Mostrar en pantalla de inicio > Activar automáticamente

---

## MODO DE OPERACIÓN

### 1. Iniciar la app
- Abrir SSP Cockpit
- La notificación "🎯 Centinela SSP activo" aparecerá en la barra de estado
- Si no aparece, verificar que el foreground task esté activo (pOEM permisos)

### 2. Configurar símbolos y parámetros
- Ir a la pestaña Settings
- Seleccionar hasta 2 símbolos (ej: BOOM1000 y CRASH1000)
- Ajustar tiempo real (M5 por defecto)
- Configurar parámetros SSP o usar defaults:
  - isBoom/ Crash (dir=+1/-1)
  - rangeLen, spikeMult, spikeMerge
  - fvgLook, minFvg, obMult, obLook
  - emaLen, rsiLen, rsiLow, rsiHigh
  - minScore, postCool, sigCool, minSmc
  - slFloor, slSafety, slCap
  - tpPct, tpFactor, wickRatio, bodyRatio
  - eqTol, zoneTol, zoneSearch, swingLen
  - mssDisp, maxZones, alertWindowBars
  - capital, riskPct, costPts, tickValue, tickSize, volMin, volStep

### 3. Monitoreo en tiempo real
- **Home:** Ver semáforo - locks X/4, score/6, smc/3, PD, HTF
  - Green (locks>=4): Señal completa
  - Amber (locks>=3): Casi completa
  - Red (locks<3): Insuficiente
- **Chart:** Ver velas M5 con overlays activos
  - Zonas verdes (demanda) / ladrillo rojo (oferta)
  - Purple (breakers), aqua (FVG), yellow (OB)
  - Etiquetas HH/HL/LH/LL
  - Línea BOS/CHoCH/MSS
  - Vela en formación en vivo

### 4. Señales de trading
Cuando se cumplan las condiciones (locks==4):
1. Se genera la señal automáticamente
2. Notificación: `"🎯 CRASH900 SELL 4/4 | E:17538.5 SL:17592.0 TP:17498.0 | lote 0.32 | vence en 3 velas M5"`
3. Tarjeta de señal muestra: dirección, entry, SL, TP, lote, countdown de caducidad
4. Botones disponibles:
   - [Copiar entry/SL/TP] → al portapapeles
   - [Ver en TradingView] → deep-link `https://www.tradingview.com/chart/?symbol=DERIV:{SYMBOL}`
   - [Descartar] → eliminar señal

### 5. Ver y gestionar señales pasadas
- Usar botón "Exportar journal" en la barra inferior
- El journal JSONL se guarda en: `/data/user/0/com.rk13.apksintentico/journal.jsonl`
- Cada señal tiene: ts, symbol, tf, dir, entry, sl, tp, lot, score, smc, locks, engine_version:"v4.2-port"
- Buscar señales expiradas vs señales manual cerradas

---

## AUDITORÍA SEMANAL

### Protocolo de comparación semanal

**Frecuencia:** Una vez por semana, preferiblemente al final de la sesión de trading.

**Propósito:** Comparar señales generadas por SSP Cockpit vs flechas del indicador MT5 desktop (MQL5 original v4.2).

**Pasos:**

1. **Exportar journal de SSP Cockpit:**
   - Ir a Settings > Exportar journal
   - El archivo JSONL se guardará en el teléfono
   - O usar botón "Exportar journal" en la barra inferior

2. **Recolectar flechas MT5:**
   - Abrir MT5 Android o Desktop
   - Período: última semana (últimos 7 días)
   - Anotar todas las flechas de señal (COMPRA/VENTA) del indicador SSP MQL5 v4.2
   - Capturar screenshots de cada señal con el precio y hora

3. **Comparar datos:**

   | Campo | SSP Cockpit | MT5 Desktop | Observación |
   |-------|-------------|-------------|-------------|
   | Dirección | (BUY/SELL) | (BUY/SELL) | ¿Coincide? |
   | Entry price | (precio) | (precio) | Diferenza < 0.1%? |
   | SL | (precio) | (precio) | ¿Igual o similar? |
   | TP | (precio) | (precio) | ¿Igual o similar? |
   | Lote | (valor) | (valor) | Posible diferencia por corretor |
   | Score | (0-6) | (no aplicable) | Confirmar componentes |
   | Locks | (4/4) | (no aplicable) | ¿Por qué se disparó/ no? |
   | Señal abierta | (activa/cerrada) | (activa/cerrada) | Estado actual |
   | Resultado manual | (GANÓ/PIERDIO/EXPIRADA) | (GANÓ/PIERDIO) | Si se cerró manualmente |

4. **Analizar discrepancias:**
   - Si dirección coincide pero precios diferencian: verificar spread/comisión
   - Si score difiere: revisar parámetros RSI/EMA en ambos lados
   - Si locks difieren: revisar condiciones de FVG/OB/vela
   - Si lote difiere: verificar tickValue/tickSize y configuración de MT5

5. **Documentar hallazgos:**
   - Crear un reporte simple (puede ser un archivo de texto)
   - Anotar qué parámetros necesitan ajuste
   - Actualizar defaults en Settings si es necesario
   - Guardar reporte en `/docs/audit_week_YYYYMMDD.txt`

6. **Actualizar configuración:**
   - Ajustar params en la pantalla Settings
   - Re-testear con datos históricos si es necesario
   - Anotar en el journal como "auditado: YYYYMMDD"

### Ejemplo de reporte semanal

```
AUDIT WEEK: 20261202
Total señales SSP: 24
Señales MT5 coincident: 20 (83.3%)
Precisión de entry: 95% (diferencia < 0.05%)
Principal discrepancia: SL ligeramente más ajustado en MT5
Recomendación: Ajustar slSafety de 1.3 a 1.25
Próximo audit: 20261209
```

---

## CONSTANTES DE LOTE DESDE MT5

Para calcular el lote correcto, necesitas obtener estos valores del símbolo en MT5 Android:

1. **tickValue:** Valor por tick (retorno por movimiento de un tick)
2. **tickSize:** Tamaño mínimo de movimiento (para pips/points)
3. **volMin:** Lote mínimo permitido por el corretor
4. **volStep:** Paso o incremento de lote (ej: 0.01, 0.1)

**Fórmula de cálculo (ya implementada en SspEngine):**

```
riskUsd = capital * riskPct / 100
        // ej: 100 * 2 / 100 = 2 USD risk por señal

perUnit = tickValue / tickSize
        // ej: 1.0 / 0.01 = 100 USD por unidad

slDist = ... # Stop Loss en puntos (calculado por el motor)

lot = floor(riskUsd / ((slDist + costPts) * perUnit) / volStep) * volStep
    // ej: floor(2 / ((15 + 1) * 100) / 0.01) * 0.01
    //     = floor(2 / 1600) / 0.01 * 0.01
    //     = 0 / 0.01 * 0.01 = 0.01 (mínimo)

clamp a volMin
    // Si el resultado < volMin, usar volMin
```

**Donde costPts es el costo por punto (spread o comisión aproximada).**

---

## PERFILES DE USUARIO RECOMENDADOS

### Trader Conservador
- minScore: 6 (máximo filtro)
- minSmc: 3 (requiere todas las condiciones SMC)
- alertWindowBars: 2 (caducidad rápida)
- riskPct: 1 (riesgo bajo 1% por señal)
- Filtrar solo Boom con FVG + OB + Score 6

### Trader Equilibrado (recomendado)
- minScore: 5 (balance riesgo/recompensa)
- minSmc: 2 (zona + tendencia + estructura)
- alertWindowBars: 3 (ventana estándar)
- riskPct: 2-3 (riesgo moderado)
- Monitorear ambos símbolos BOOM+CRASH

### Trader Agresivo
- minScore: 4 (más señales)
- minSmc: 1 (solo estructura básica)
- alertWindowBars: 4 (caducidad lenta)
- riskPct: 3-5 (riesgo alto)
- Revisar diariamente el semáforo home

---

## LIMITACIONES CONOCIDAS

1. **Sin auto-trading:** La ejecución es siempre manual en MT5 Android. La app solo genera análisis y señales.
2. **Máximo 2 símbolos:** Por límite de la API Deriv v3 (máximo 2 suscripciones simultáneas).
3. **Conectividad WS:** Requiere conexión a internet estable. Sin conexión: último estado con badge "SIN CONEXIÓN".
4. **Permisos OEM:** Algunos fabricantes (Huawei, OnePlus) requieren configuraciones adicionales de batería.
5. **No hay backtesting automático:** El journal permite análisis manual, pero no hay generador de reportes automático integrado.
6. **Parámetros por defecto conservadores:** Los defaults están pensados para evitar señales falsas; traders agresivos deberán ajustarlos.

---

## CONTATO Y SOPORTE

- **Issue reports:** GitHub repository
- **Deriv API docs:** [developers.deriv.com](https://developers.deriv.com)
- **MT5 settings:** Consultar documentación oficial MT5
- **Questions:** Revisar protocolo de auditoría semanal anterior

---

**SSP Cockpit v1.0** - Engine port from MQL5 v4.2 to Flutter Dart.
Todos los cálculos son deterministas y se ejecutan exclusivamente en el dispositivo móvil.