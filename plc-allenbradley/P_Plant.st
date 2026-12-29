PROGRAM P_Plant
IF InletValveOpen THEN
    TankLevel := TankLevel + 0.15;
END_IF;
IF PumpRunning THEN
    TankLevel := TankLevel - 0.20;
END_IF;
TankLevel := TankLevel - 0.02;

IF TankLevel < 0.0 THEN TankLevel := 0.0; END_IF;
IF TankLevel > 100.0 THEN TankLevel := 100.0; END_IF;

IF PumpRunning THEN
    PumpFlow := PumpFlow + (120.0 - PumpFlow) * 0.1;
    PumpCurrent := PumpCurrent + ((0.5 + 0.075 * PumpFlow) - PumpCurrent) * 0.2;
    DischargePressure := DischargePressure + ((3.5 + TankLevel / 100.0) - DischargePressure) * 0.1;
ELSE
    PumpFlow := PumpFlow - PumpFlow * 0.1;
    PumpCurrent := PumpCurrent - PumpCurrent * 0.2;
    DischargePressure := DischargePressure - DischargePressure * 0.1;
END_IF;
IF PumpFlow < 0.05 THEN PumpFlow := 0.0; END_IF;
IF PumpCurrent < 0.05 THEN PumpCurrent := 0.0; END_IF;
IF DischargePressure < 0.05 THEN DischargePressure := 0.0; END_IF;
END_PROGRAM