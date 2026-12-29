# Ignition setup notes

Gateway-side configuration that is **not** captured by the project, tag and UDT exports in `ignition/`. Use this to rebuild the Gateway from scratch. No passwords are stored here.

Environment: Ignition Maker Edition 8.3.10, MariaDB 11.8.9, Mosquitto 2.x, Windows 11.

## 1. Database

| Item | Value |
|---|---|
| Connection name | `P1_MariaDB` |
| Driver | MariaDB (built into Ignition 8.3) |
| Connect URL | `jdbc:mariadb://localhost:3307/p1_scada` |
| Database / user | `p1_scada` / `ignition` (privileges on `p1_scada` only) |

The database and its user are created by [`database/create_database.sql`](../database/create_database.sql).

MariaDB listens on **3307**, not the default 3306, because 3306 was already taken on this PC.

## 2. History and alarm storage

| Item | Value |
|---|---|
| Historian | `P1_SQL_Historian` (SQL Historian on `P1_MariaDB`), default settings: monthly partitions, pruning off |
| Alarm journal | `P1_AlarmJournal` on `P1_MariaDB`, **Store and Forward ticked**, minimum priority Diagnostic |

Tables are created on first use: `sqlt_data_1_<year>_<month>` and the `sqlth_*` metadata tables for history, `alarm_events` and `alarm_event_data` for the journal.

## 3. MQTT

**Broker (Mosquitto):** `listener 1883` and `allow_anonymous true` in `mosquitto.conf`. Anonymous access is a lab simplification. A Windows Firewall rule allows TCP 1883 on **Private** networks only.

**MQTT Engine** (Cirrus Link): the default server `Chariot SCADA` (`tcp://localhost:1883`, Default Set) connects to the local broker. Two custom namespaces handle the ESP32's plain (non-Sparkplug) messages:

| Namespace | Subscription | JSON payload | Numbers as Floats |
|---|---|---|---|
| `P1_Telemetry` | `p1/+/telemetry` | on | **on** |
| `P1_Status` | `p1/+/status` | off | off |

"Numbers as Floats" is needed because the ESP32 sometimes sends `27` instead of `27.0`. Without it the first value would create an Integer tag that clips later readings.

**ESP32 topics:** `p1/esp32-01/telemetry` (JSON: `temperature`, `humidity`, every 5 s) and `p1/esp32-01/status` (`online`, or `offline` from the MQTT Last Will).

Raw tags appear in the `[MQTT Engine]` provider and are read-only.

## 4. Tag structure (provider `default`)

```
P1/
  ESP32/
    Temperature   (P1_AnalogSignal)  SourcePath = [MQTT Engine]p1/esp32-01/telemetry/temperature
    Humidity      (P1_AnalogSignal)  SourcePath = [MQTT Engine]p1/esp32-01/telemetry/humidity
    Online        (Expression)       if({[MQTT Engine]p1/esp32-01/status} = "online", 1, 0)
    Health/FirstFail (Expression)    first broken link in the data path, 1 to 5 (6 = all healthy)
  Siemens/
    Raw/          OPC tags on device P1_S7 (DB1, absolute addressing)
    TankPressure, MotorCurrent, MotorTemp, AirDemand               (P1_AnalogSignal)
    Online        (Expression)       if(isGood({[default]P1/Siemens/Raw/TankPressure}), 1, 0)
  AllenBradley/
    Raw/          OPC tags on device P1_AB (Micro800 global variables)
    TankLevel, PumpFlow, PumpCurrent, DischargePressure            (P1_AnalogSignal)
    Online        (Expression)       if(isGood({[default]P1/AllenBradley/Raw/TankLevel}), 1, 0)
    Health/NoFlow (Expression)       pump running and flow below 5 L/min
```

For both PLCs, each `P1_AnalogSignal` instance points at its raw tag, for example `SourcePath = [default]P1/Siemens/Raw/TankPressure`.

**Siemens raw tag addresses (`[P1_S7]DB1,...`):**

| Tag | Address | Tag | Address |
|---|---|---|---|
| `TankPressure` | `REAL0` | `StartCount` | `DI20` |
| `MotorCurrent` | `REAL4` | `RunSeconds` | `DI24` |
| `MotorTemp` | `REAL8` | `CompressorRunning` | `X44.0` |
| `AirDemand` | `REAL12` | `CompressorTripped` | `X44.1` |
| `RunHours` | `REAL16` | `OutletValveOpen` | `X44.2` |
| | | `AutoMode` | `X44.3` |

**Allen-Bradley raw tags (`[P1_AB]<name>`):** `TankLevel`, `PumpFlow`, `PumpCurrent`, `DischargePressure`, `PumpRunning`, `InletValveOpen`, `LowLevelTrip`, `AutoMode`, `StartCount`, `RunSeconds`.

**UDT `P1_AnalogSignal`** (parameter `SourcePath`, String):

| Member | Type | Notes |
|---|---|---|
| `Value` | Reference tag | Source Tag Path bound to `{SourcePath}`. History: `P1_SQL_Historian`, on change, with at least one row every 10 minutes |
| `HighLimit` | Memory | Default 100, Value Persistence = Database |
| `LowLimit` | Memory | Default 0, Value Persistence = Database |
| `State` | Expression | 0 = normal, 1 = below `LowLimit`, 2 = above `HighLimit` |

Because `Value` is a reference tag, the ESP32, Siemens and Allen-Bradley signals all use this one template: only `SourcePath` changes.

## 5. Alarms

| Alarm | On | Active when | Priority | Delay |
|---|---|---|---|---|
| `High` | `Value` (every analog signal) | above `{[.]HighLimit}`, deadband 0.5 | High | none |
| `Low` | `Value` (every analog signal) | below `{[.]LowLimit}`, deadband 0.5 | Medium | none |
| `PLCOffline` | `Siemens/Online` | = 0 | High | 3 s |
| `PLCOffline` | `AllenBradley/Online` | = 0 | High | 3 s |
| `PumpTripped` | `AllenBradley/Raw/LowLevelTrip` | = 1 | Critical | 1 s |
| `PumpFlow` (pump running, no flow) | `AllenBradley/Health/NoFlow` | = 1 | High | 10 s |
| `ESP32 Offline` | `ESP32/Online` | = 0 | Critical | none |
| `Mosquitto Broker Lost` | `ESP32/Health/FirstFail` | = 3 | Critical | none |
| `MQTT Engine No Data` | `ESP32/Health/FirstFail` | = 4 | Critical | none |
| `MariaDB Lost` | `ESP32/Health/FirstFail` | = 5 | Critical | none |

High and low setpoints are bound to sibling memory tags, so an operator changes alarm limits by writing to `HighLimit` / `LowLimit` with no edit to the alarm itself.

| Signal | Low / High | Signal | Low / High |
|---|---|---|---|
| Siemens `TankPressure` | 5 / 9 bar | AB `TankLevel` | 35 / 65 % |
| Siemens `MotorCurrent` | -1 / 27 A | AB `PumpFlow` | -1 / 140 L/min |
| Siemens `MotorTemp` | 20 / 70 °C | AB `PumpCurrent` | -1 / 12 A |
| Siemens `AirDemand` | 15 / 75 % | AB `DischargePressure` | -1 / 5.5 bar |
| ESP32 `Temperature` | 20 / 32 °C | ESP32 `Humidity` | 30 / 85 % |

A low limit of -1 switches the Low alarm off for signals that are normally 0 when the machine is stopped.

## 6. Design notes and quirks

- **Device-offline detection:** when the ESP32 drops off, its MQTT tags keep their last value with **Good** quality. The reliable signal is the Last Will on the `status` topic, which feeds the `Online` tag and its alarm.
- **Alarm Metrics:** the bell icon on a tag only shows that alarms are configured. Use the `Alarm Metrics` folder (for example `HasActive`) or the alarm journal to see state.
- **Network:** the ESP32 only connects on 2.4 GHz Wi-Fi, and the PC's network profile must be **Private** or the firewall rule does not apply.
- **Designer comm mode:** writing tag values from the Designer needs Project > Comm Read/Write.

## 7. Verified on the ESP32 signals (2026-11-11)

| Test | Result |
|---|---|
| History rows | New row every 5 s per signal (sampling was periodic at the time) in `sqlt_data_1_2026_11`, quality Good |
| Limit-driven alarms | Lowering `HighLimit` below the reading raised the High alarm. Moving `LowLimit` above it raised the Low alarm. Both cleared when the limits were restored |
| Journal | Active and cleared events written to `alarm_events` |
| Persistence | `HighLimit` changed to 33 survived a Gateway restart |
| Device offline | Unplugging the ESP32 set `Online` to 0 within ~25 s and raised `ESP32 Offline` (Critical). Replugging cleared it |

## 8. Perspective project

`P1_SCADA.zip` holds the dashboards. Import it with **Platform > System > Projects > Import Project**, after importing the UDT definition and then the tags.

| Page | View |
|---|---|
| `/` and `/siemens` | `Pages/Dashboard_Siemens` |
| `/allenbradley` | `Pages/Dashboard_AB` |
| `/esp32` | `Pages/Dashboard_ESP32` |
| `/history` | `Pages/History_All` |
| `/alarms` | `Pages/Alarms` |
