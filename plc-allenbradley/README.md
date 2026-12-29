# Allen-Bradley Micro800: pump and tank station

`P1_AB_CCW_project.zip` is the full project. Unzip it and open `P1_AB_1.ccwsln` in Connected Components Workbench (CCW) v23. The controller is the Micro850 simulator, `2080-LC50-48QWB-SIM`. Its demo mode stops after 10 minutes in Run and then has to be put back into Run.

| Program | Language | Job |
|---|---|---|
| `P_Plant` | Structured Text | Simulates the tank level, pump flow, motor current and discharge pressure. Source: [`P_Plant.st`](P_Plant.st) |
| `P_Control` | Ladder | Controls the inlet valve and pump, trips on low level, and counts starts and run time |

## `P_Control` logic

This is a plain-language version of the ladder, rung by rung, for readers without CCW.

| Rung | Condition | Action |
|---|---|---|
| 1 | `TankLevel < InletOpenLevel` | Set `InletValveOpen` |
| 2 | `TankLevel >= InletCloseLevel` | Reset `InletValveOpen` |
| 3 | `TankLevel <= TripLevel` | Set `LowLevelTrip` |
| 4 | `TankLevel >= TripResetLevel` | Reset `LowLevelTrip` |
| 5 | `TankLevel >= PumpStartLevel` and `AutoMode` and not `LowLevelTrip` | Set `PumpRunning` |
| 6 | `TankLevel <= PumpStopLevel` | Reset `PumpRunning` |
| 7 | `LowLevelTrip` | Reset `PumpRunning` |
| 8 | Rising edge of `PumpRunning` | Add 1 to `StartCount` |
| 9 | `PumpRunning`, with `SecTick` (TON, 1 s) restarting itself | Generate a 1-second pulse |
| 10 | `SecTick.Q` | Add 1 to `RunSeconds` |

## Setpoints (initial values)

| Variable | Value (%) |
|---|---|
| `InletOpenLevel` / `InletCloseLevel` | 40 / 70 |
| `PumpStartLevel` / `PumpStopLevel` | 70 / 30 |
| `TripLevel` / `TripResetLevel` | 10 / 25 |

The gaps between each pair are deliberate: they stop the valve, pump and trip from switching rapidly around a single level.
