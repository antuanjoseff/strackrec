# Càlcul de velocitat màxima i desnivells acumulats (`STrack Rec`)

Documentació tècnica de com es calculen la **velocitat màxima** i els **diferents tipus de desnivell acumulat (pujada i baixada)** a l'aplicació.

---

## 1. Velocitat màxima

El càlcul passa per **tres fases** i comparteix exactament el mateix filtre (`SpeedSmoother`) i el mateix acumulador (`MaxSpeedAccumulator`) tant en gravació en viu, com en seguiment en viu, recuperació de caché i importació GPX.

### Paràmetres de configuració
- `TrackThresholds.speedSmoothingWindow = 5` (mostres per a la **mediana mòbil**) — `lib/notifiers/helpers/thresholds.dart`
- `TrackThresholds.speedMinAccuracyMeters = 5.0` (els primers 4 punts) i `speedEstablishedMinAccuracyMeters = 10.0` (a partir del 5è punt)
- `TrackThresholds.speedMaxAccelerationKmhPerSecond = 10.8` (límit d'acceleració física plausible)
- `TrackThresholds.maxSustainedSpeedWindowSeconds = 30` (finestra de velocitat sostinguda / topall a velocitats baixes)
- `TrackThresholds.maxPeakSpeedWindowSeconds = 6` (temps mínim de la finestra adaptativa)
- `TrackThresholds.maxSpeedMinWindowDistanceMeters = 50.0` (distància mínima de la finestra adaptativa)
- `TrackThresholds.maxSpeedMinNetDisplacementRatio = 0.6` (ràtio mínima línia recta / distància recorreguda per descartar rebots GPS)
- `TrackSettings.maxSpeedThresholdKmh = 10.0` (configurable entre `1` i `100 km/h`) — `lib/models/track_settings.dart`

### Fase 1 · Velocitat suavitzada punt a punt (`SpeedSmoother`)
Unificat a `lib/utils/max_speed.dart` i utilitzat per `Track.computeSmoothedSpeeds` (importació GPX), `RecordingNotifier` (gravació en viu) i `LiveFollowStatsNotifier` (seguiment en viu):
1. Per a cada parell de punts consecutius calcula `speedKmh = (metres / dtSeconds) * 3.6`.
2. Descarta el segment si la precisió d'algun dels dos punts supera el límit (`5 m` inicialment, `10 m` un cop establert), si és un salt anòmal (`>= 200 m` o `> 130 km/h`, que a més reinicia la finestra) o si l'acceleració implícita supera `lastValidSpeedKmh + 10.8 * dtSeconds`.
3. Calcula la **mediana mòbil** dels últims **5 segments vàlids** (un salt aïllat queda descartat sense contaminar les lectures següents).

### Fase 2 · Acumulador de doble finestra (`MaxSpeedAccumulator`)
Implementat a `lib/utils/max_speed.dart`. A cada lectura `(time, speed, position)` manté dues mètriques independents usant el **mínim dins la finestra**:

1. **`sustained` (`maxSustainedSpeed`) — Finestra de `30 s`**  
   Velocitat més alta que s'ha mantingut **continuadament durant 30 segons** (`[t - 30s, t]`).
2. **`smoothed` (`maxSmoothedSpeed`) — Finestra adaptativa (`≥ 6 s` i `≥ 50 m`, topall `30 s`)**  
   S'adapta automàticament al ritme de cada activitat:
   - **Senderisme (~6 km/h):** per fer `50 m` necessita uns **30 s** sostinguts.
   - **Running (~12 km/h):** per fer `50 m` necessita uns **15 s** sostinguts.
   - **Bicicleta (~30 km/h) / Cotxe (~90 km/h):** en **6 s** ja supera els `50 m` → aplica el mínim de **6 s** sostinguts.
   - **Control anti-rebot (zig-zag GPS):** si la distància en línia recta entre l'inici i el final de la finestra és inferior al **60%** de la distància recorreguda (`netDistance / windowDistance < 0.6`), la finestra es descarta.

Detalls de robustesa:
- Si no s'ha completat la durada/distància mínima, retorna `null` (no emet màxim fins completar la finestra).
- Si la mostra exacta al límit cau entre dos punts GPS irregulars, **interpola linealment** la velocitat en el segon exacte del límit.
- Si arriba un valor invàlid (`NaN`, `< 0`) o un timestamp fora d'ordre, la finestra es reinicia (`_recent.clear()`) perquè una dada corrupta no pugui fer pont.

### Fase 3 · Selecció final segons el llindar (`selectMaxSpeed`)
```dart
smoothed > threshold ? smoothed : sustained
```
- **Ritme lent / senderisme** (`smoothed <= maxSpeedThresholdKmh`, per defecte `<= 10 km/h`): es mostra **`sustained`** (30 s).
- **Ritme ràpid / running, bicicleta, cotxe** (`smoothed > maxSpeedThresholdKmh`): es mostra **`smoothed`** (finestra adaptativa `≥ 6 s` i `≥ 50 m` amb control anti-rebot).
- Com que `TrackStats` desa tant `maxSustainedSpeed` com `maxSmoothedSpeed`, canviar el llindar als ajustos recalcula `maxSpeed` a l'instant sense esperar noves lectures GPS.

---

## 2. Desnivell acumulat de pujada i de baixada

L'aplicació utilitza **quatre variants** adaptades a cada context (track complet, selecció de tram, temps real i alarmes). Totes comparteixen l'objectiu d'evitar que el soroll vertical del GPS o del DEM s'acumuli artificialment.

### Constants base (`lib/notifiers/helpers/thresholds.dart`)
- `elevationSmoothingWindowMeters = 80.0` m
- `elevationSmoothingWindowPoints = 15` punts (fallback si no hi ha distàncies)
- `elevationGainThresholdMeters = 4.0` m (histèresi / llindar mínim de canvi)

### Tipus 1 · Track complet / Batch (`ElevationUtils.computeGain`)
**Fitxer**: `lib/utils/calculations.dart`  
**On s'usa**: importació GPX (`GpxImportService`), perfil d'elevació (`ElevationProfileScreen`, `HeaderLegendWidget`).

1. **Suavitzat (`ElevationUtils.smooth`)**:
   - Si es passen distàncies (`distances`), fa una **mitjana mòbil centrada en distància** de `80 m` (`[d - 40m, d + 40m]`).
   - Si no hi ha distàncies, fa una mitjana mòbil centrada de `15` punts (`i - 7 .. i + 7`).
2. **Filtratge per llindar (`ElevationUtils.robustGain`)**:
   - Manté una referència `lastValid = alts.first`.
   - Recorre les altituds suavitzades; només quan `|alts[i] - lastValid| >= 4.0 m`:
     - Si `diff > 0` → suma `diff` a **`ascent`** (pujada).
     - Si `diff < 0` → suma `|diff|` a **`descent`** (baixada).
     - Actualitza `lastValid = alts[i]`.

### Tipus 2 · Selecció de tram (`SegmentStatsNotifier`)
**Fitxer**: `lib/notifiers/segment_stats_notifier.dart`  
**On s'usa**: selecció de tram al mapa (tisores) o al gràfic d'elevacions.

- Aplica `ElevationUtils.smooth` sobre **tot el track complet** (amb distàncies de 80 m) per evitar distorsions als extrems del tram, i després executa `ElevationUtils.robustGain` només sobre el subrang `sublist(start, end + 1)`.

### Tipus 3 · Temps real / Incremental (`IncrementalElevationGain`)
**Fitxer**: `lib/utils/calculations.dart`  
**On s'usa**: gravació en viu (`RecordingNotifier`) i seguiment en viu (`LiveFollowStatsNotifier`).

- Pensat per anar sumant punt a punt sense recalcular tot el track ni dependre de punts futurs:
  1. Manté una **mitjana mòbil causal dels últims `10` punts** (`smoothingPoints = 10`).
  2. Compara l'altitud suavitzada actual amb `_lastAcceptedAltitude`: quan `|smoothed - _lastAcceptedAltitude| >= 4.0 m`, suma la diferència a `_ascent` (si és positiva) o a `_descent` (si és negativa) i actualitza `_lastAcceptedAltitude = smoothed`.

### Tipus 4 · Alarmes de desnivell acumulat (`AlarmEngine`)
**Fitxer**: `lib/notifiers/helpers/alarm_engine.dart` (`_processAltitudeLogics`)  
**On s'usa**: alarmes independents de **Desnivell ↑** (`accEnabled`, `accMeters`) i **Desnivell ↓** (`accDownEnabled`, `accDownMeters`).

1. Suavitza l'altitud en temps real amb un **filtre exponencial (EMA)** d'`alpha = 0.15`:
   ```text
   smoothedAlt = smoothedAlt * 0.85 + currentAlt * 0.15
   ```
2. Calcula `delta = smoothedAlt - altAnterior`:
   - **Pujada (`_accUp`)**: si `delta > 0.05 m`, acumula `_accUp += delta`. Quan `_accUp >= accMeters`, dispara el so d'ascens, incrementa el comptador i reinicia `_accUp = 0`.
   - **Baixada (`_accDown`)**: si `delta < -0.05 m`, acumula `_accDown += |delta|`. Quan `_accDown >= accDownMeters`, dispara el so de descens, incrementa el comptador i reinicia `_accDown = 0`.

---

### Resum comparatiu dels desnivells

| Tipus | Classe / Mètode | Suavitzat | Llindar | Ús principal |
|---|---|---|---|---|
| **Batch (track complet)** | `ElevationUtils.computeGain` | Finestra centrada de `80 m` (o `15` punts) | `4.0 m` (histèresi) | Importació GPX i gràfic d'elevacions |
| **Selecció de tram** | `SegmentStatsNotifier` | `ElevationUtils.smooth` sobre tot el track | `4.0 m` sobre el subtram | Estadístiques de tram seleccionat |
| **Temps real (stats)** | `IncrementalElevationGain` | Mitjana mòbil causal dels últims `10` punts | `4.0 m` (histèresi) | Gravació i seguiment en viu |
| **Alarmes (± desnivell)** | `AlarmEngine._processAltitudeLogics` | EMA (`alpha = 0.15`) | `|delta| > 0.05 m` | Avís cada `N` metres pujats o baixats |
