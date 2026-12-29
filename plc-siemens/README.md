# Siemens S7-1500: compressed-air station

`P1_Siemens.zap21` is the full project. Open it in TIA Portal V21 with **Project > Retrieve**. The CPU is a 1511-1 PN (`6ES7511-1AK02-0AB0`), simulated in S7-PLCSIM Advanced.

A compressor fills an air receiver and plant demand drains it. The control logic and the simulated machine are kept in separate blocks, so the plant model could be replaced by real I/O without touching the control logic.

| Block | Language | Job |
|---|---|---|
| `Main_100ms` (cyclic interrupt OB) | Ladder | Calls `FC_ControlLogic`, then `FC_PlantModel`, every 100 ms |
| `FC_ControlLogic` | Ladder | Start and stop, minimum run and rest times, thermal trip, outlet valve, counters |
| `FC_PlantModel` | SCL | Simulates air demand, tank pressure, motor current and motor temperature. Source: [`FC_PlantModel.scl`](FC_PlantModel.scl) |
| `DB_P1` (DB1) | Data block | Every signal Ignition reads, at fixed addresses |
| `T_MinOff`, `T_MinRun` | Timer data | Instance data for the two TON timers |

## `FC_ControlLogic` logic

This is a plain-language version of the ladder, network by network, for readers without TIA Portal. All tags are in `DB_P1` unless shown otherwise.

| Network | Condition | Action |
|---|---|---|
| 1 | `TankPressure < StartPressure` | Set `StartRequest` |
| 2 | `TankPressure >= StopPressure` | Reset `StartRequest` |
| 3 | Not `CompressorRunning` | Run timer `T_MinOff` (TON, 10 s) |
| 4 | `CompressorRunning` | Run timer `T_MinRun` (TON, 15 s) |
| 5 | `AutoMode` and not `CompressorTripped` and `StartRequest` and `T_MinOff.Q` | Set `CompressorRunning` |
| 6 | Not `StartRequest` and `T_MinRun.Q` | Reset `CompressorRunning` |
| 7 | `CompressorTripped` or not `AutoMode` | Reset `CompressorRunning` |
| 8 | `MotorTemp >= TripTemp` | Set `CompressorTripped` |
| 9 | `MotorTemp < TripResetTemp` | Reset `CompressorTripped` |
| 10 | `TankPressure >= 5.0` | Set `OutletValveOpen` |
| 11 | `TankPressure < 4.5` | Reset `OutletValveOpen` |
| 12 | Rising edge of `CompressorRunning` | Add 1 to `StartCount` |
| 13 | Rising edge of `Clock_1Hz`, while `CompressorRunning` | Add 1 to `RunSeconds` |

Design choices:

- **Pressure hysteresis (1, 2):** the gap between start and stop pressure prevents rapid cycling.
- **Minimum run and rest times (3 to 6):** these protect the motor from short cycling.
- **Stop wins:** the reset networks come after the set network, so a stop or trip overrides a start in the same scan. A trip also ignores the minimum run time.
- **Trip with cool-down (8, 9):** after a thermal trip, the compressor stays locked out until the motor has cooled to the reset temperature.

## Setpoints (start values in `DB_P1`)

| Variable | Value |
|---|---|
| `StartPressure` / `StopPressure` | 6.0 / 8.0 bar |
| `TripTemp` / `TripResetTemp` | 75 / 55 °C |

## Data block layout

`DB_P1` has optimized block access switched off, so each signal has a fixed address that Ignition's Siemens driver can read.

| Address | Tag | Type | Address | Tag | Type |
|---|---|---|---|---|---|
| 0.0 | `TankPressure` | Real | 40.0 | `TripResetTemp` | Real |
| 4.0 | `MotorCurrent` | Real | 44.0 | `CompressorRunning` | Bool |
| 8.0 | `MotorTemp` | Real | 44.1 | `CompressorTripped` | Bool |
| 12.0 | `AirDemand` | Real | 44.2 | `OutletValveOpen` | Bool |
| 16.0 | `RunHours` | Real | 44.3 | `AutoMode` | Bool |
| 20.0 | `StartCount` | DInt | 44.4 | `StartRequest` | Bool |
| 24.0 | `RunSeconds` | DInt | 44.5 | `DemandRising` | Bool |
| 28.0 | `StartPressure` | Real | 44.6 | `EdgeStart` | Bool |
| 32.0 | `StopPressure` | Real | 44.7 | `EdgeClock` | Bool |
| 36.0 | `TripTemp` | Real | | | |

Despite its `FC_` prefix, `FC_PlantModel` is a function block (FB) in the project, with instance data in `FC_PlantModel_DB`.
