# Càlcul de velocitat màxima i desnivells acumulats (`STrack Rec`)

Documentació tècnica de com es calculen la **velocitat màxima** i els **diferents tipus de desnivell acumulat (pujada i baixada)** a l'aplicació.

---

## 1. Velocitat màxima

El càlcul passa per **tres fases** i comparteix el mateix acumulador (`MaxSpeedAccumulator`) tant en gravació en viu, com en seguiment en viu, recuperació de caché i importació GPX.

### Paràmetres de configuració
- `TrackThresholds.speedSmoothingWindow = 5` (mostres per a la mitjana mòbil) — `lib/notifiers/helpers/thresholds.dart`
- `TrackThresholds.speedMinAccuracyMeters = 5.0` (els primers 4 punts) i `speedEstablishedMinAccuracyMeters = 10.0` (a partir del 5è punt)
- `TrackThresholds.speedMaxAccelerationKmhPerSecond = 10.8` (límit d'acceleració física plausible)
- `TrackThresholds.maxSustainedSpeedWindowSeconds = 30` (finestra de velocitat sostinguda)
- `TrackThresholds.maxPeakSpeedWindowSeconds = 6` (finestra mínima per validar un pic ràpid)
- `TrackSettings.maxSpeedThresholdKmh = 10.0` (configurable entre `1` i `100 km/h`) — `lib/models/track_settings.dart`

### Fase 1 · Velocitat suavitzada punt a punt
- **Importació GPX** (`Track.computeSmoothedSpeeds` a `lib/models/track.dart`):
  1. Per a cada parell de punts consecutius calcula `speedKmh = (metres / dtSeconds) * 3.6`.
  2. Descarta el segment si la precisió d'algun dels dos punts supera el límit (`5 m` inicialment, `10 m` un cop establert) o si l'acceleració implícita supera `lastValidSpeedKmh + 10.8 * dtSeconds` (evita teletransports GPS).
  3. Calcula la **mitjana mòbil** dels últims **5 segments vàlids**.
- **Gravació en viu** (`RecordingNotifier._addProcessedPoint` a `lib/notifiers/recording_notifier.dart`):
  - Descarta salts anòmals (`step >= 200 m` o `rawSpeedKmh > 130 km/h`, buidant la finestra de mostres) i aplica la mitjana mòbil dels últims **5 segments vàlids** (`step > 0.2 m`).
- **Seguiment en viu** (`LiveFollowStatsNotifier` a `lib/notifiers/live_follow_stats_notifier.dart`):
  - Aplica els mateixos filtres de precisió, acceleració màxima i mitjana mòbil de 5 mostres.

### Fase 2 · Acumulador de doble finestra (`MaxSpeedAccumulator`)
Implementat a `lib/utils/max_speed.dart`. A cada lectura `(time, speed)` manté dues mètriques independents usant el **mínim dins una finestra temporal mòbil** (`_minimumOverWindow`):

1. **`sustained` (`maxSustainedSpeed`) — Finestra de `30 s`**  
   Velocitat més alta que s'ha mantingut **continuadament durant 30 segons** (el màxim del mínim de cada finestra `[t - 30s, t]`).
2. **`smoothed` (`maxSmoothedSpeed`) — Finestra de `6 s`**  
   Pic de velocitat suavitzada mantingut **com a mínim 6 segons** (`[t - 6s, t]`). Això elimina tant rebots GPS en arrencar un track com pics aïllats de 1–4 segons en sortir d'un túnel o bosc, però captura ràpidament acceleracions reals (p. ex. en bicicleta).

Detalls de robustesa de `_minimumOverWindow`:
- Si no hi ha cap mostra anterior o igual a `t - finestra`, retorna `null` (no emet màxim fins completar la durada mínima).
- Si la mostra exacta al límit `t - finestra` cau entre dos punts GPS irregulars, **interpola linealment** la velocitat en el segon exacte del límit.
- Si arriba un valor invàlid (`NaN`, `< 0`) o un timestamp fora d'ordre, la finestra es reinicia (`_recent.clear()`) perquè una dada corrupta no pugui fer pont.

### Fase 3 · Selecció final segons el llindar (`selectMaxSpeed`)
```dart
smoothed > threshold ? smoothed : sustained
```
- **Ritme lent / senderisme** (`smoothed <= maxSpeedThresholdKmh`, per defecte `<= 10 km/h`): es mostra **`sustained`** (30 s).
- **Ritme ràpid / bicicleta** (`smoothed > maxSpeedThresholdKmh`): es mostra **`smoothed`** (6 s).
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
