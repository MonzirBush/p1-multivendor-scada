<div align="center">

# Multi-Vendor SCADA Platform

**Siemens, Allen-Bradley and an ESP32, monitored from one place.**

![Ignition 8.3](https://img.shields.io/badge/Ignition-8.3-f7901d?style=flat-square)
![Siemens TIA Portal V21](https://img.shields.io/badge/Siemens-TIA_Portal_V21-009999?style=flat-square)
![Allen-Bradley Micro800](https://img.shields.io/badge/Allen--Bradley-Micro800-cd163f?style=flat-square)
![ESP32 over MQTT](https://img.shields.io/badge/ESP32-MQTT-444444?style=flat-square)
![MariaDB](https://img.shields.io/badge/MariaDB-11.8-003545?style=flat-square)

[Demo video](https://youtu.be/UQNO1ifU8FU) · [Problem](#the-problem) · [Solution](#the-solution) · [Dashboards](#dashboards) · [Failure handling](#failure-handling) · [Challenges](#challenges) · [Run it](#run-it)

</div>

[![Watch the 3-minute demo on YouTube](media/demo-video.jpg)](https://youtu.be/UQNO1ifU8FU)

## The problem

Few plants buy all their equipment from one supplier. A Siemens PLC runs the compressors, an Allen-Bradley PLC runs the pumps, and newer wireless sensors sit outside both. Each comes with its own software and its own way of communicating.

The operator is left checking several screens, and nobody has one history or one alarm list for the whole plant.

## The solution

This project brings three different systems into a single Ignition gateway and presents them the same way: same layout, same alarms, same history.

![Architecture: the two PLCs and the ESP32 feed Ignition, which stores data in MariaDB and serves browser dashboards](docs/architecture.svg)

| System | Process | Runs on |
|---|---|---|
| **Siemens S7-1500** | Compressor filling an air receiver, with run and rest timers and a thermal trip | PLCSIM Advanced |
| **Allen-Bradley Micro850** | Pump and tank station with level control and a low-level trip | CCW simulator |
| **ESP32 + DHT22** | Room temperature and humidity, published over MQTT | Real hardware |

**The key idea is one reusable signal template.** All ten analog signals, from any vendor, use the same Ignition data type. It carries the value, alarm limits, state, history and alarms together. Adding a signal means pointing the template at a new source, not building it again.

The PLCs run their own control logic. From the dashboards, operators can view data and change alarm limits, but cannot operate the equipment.

## Dashboards

![Siemens dashboard: a live process diagram of the compressed-air station with alarms, limits and a trend](media/dashboard-siemens.png)

| Allen-Bradley pump station | ESP32 data path |
|---|---|
| ![Allen-Bradley dashboard](media/dashboard-allenbradley.png) | ![ESP32 dashboard showing each link from sensor to database](media/dashboard-esp32.png) |
| **History for all systems** | **Alarms and journal** |
| ![History tables for the three systems](media/history.png) | ![Active alarms and alarm journal](media/alarms.png) |

The history page exports all three systems to one Excel workbook, covering the time range selected on screen.

## Failure handling

A screen full of old values that still look healthy is worse than a blank one. Every connection here is monitored, and a failure is shown as a failure.

| When this fails | The operator sees |
|---|---|
| **A PLC goes offline** | Red status, "No data" on every signal and an alarm after 3 seconds |
| **The ESP32 loses power** | A critical alarm, triggered by the broker through MQTT Last Will |
| **The database stops** | The Database tile turns red, with a critical alarm. New readings are held and written when it returns |
| **The pump runs without flow** | An alarm after 10 seconds |

**No data lost.** In the outage test, MariaDB was stopped while signals were still arriving. The waiting queue grew to 10 data points, then returned to zero after the restart, with none dropped or quarantined.

![Siemens dashboard with the PLC offline: values blanked, equipment greyed out and an active alarm](media/siemens-offline.png)

## Challenges

**A dead sensor that looked alive.** When the ESP32 lost power, Ignition kept its last reading and still marked it as good. The broker now announces the disconnection, and the dashboard shows the age of the last reading.

**Decimals at risk.** The ESP32 sometimes sends `27` instead of `27.0`. If that arrives first, the tag is created as a whole number and later readings lose their decimals. Forcing every number to a float fixed it.

**A simulated PLC nobody could reach.** The standard Siemens simulator does not accept outside connections. PLCSIM Advanced gives the virtual CPU its own network address, so Ignition connects to it as it would to real hardware.

**Process diagrams cut off on other screens.** Parts of the drawings sat outside the edges of their container. Repositioning them by percentage and scaling the text with the window fixed both the laptop and the 27-inch monitor.

## Repository

| Folder | Contents |
|---|---|
| [`ignition/`](ignition) | Project export, tags, signal template and [setup notes](ignition/ignition-setup-notes.md) |
| [`plc-siemens/`](plc-siemens) | TIA Portal project, SCL source and the [ladder logic explained](plc-siemens/README.md) |
| [`plc-allenbradley/`](plc-allenbradley) | CCW project, structured text and the [ladder logic explained](plc-allenbradley/README.md) |
| [`esp32/`](esp32/p1_esp32_node) | Arduino sketch for the sensor node |
| [`database/`](database) | MariaDB setup script |

## Run it

**You need:** Ignition 8.3 (Maker Edition is free for personal use) with the Cirrus Link MQTT Engine module, MariaDB, Mosquitto, TIA Portal V21 with PLCSIM Advanced, and Connected Components Workbench.

1. Create the database with [`create_database.sql`](database/create_database.sql).
2. Configure the gateway by following the [setup notes](ignition/ignition-setup-notes.md).
3. Import the signal template, then the tags, then the project from [`ignition/`](ignition).
4. Open both PLC projects and start their simulators.
5. Copy `secrets.example.h` to `secrets.h`, add your Wi-Fi details and upload the sketch to the ESP32.

Each source works independently, so the ESP32 or either PLC can be left out.

## Limitations

- Both PLCs are simulated. The logic has not been run on physical controllers.
- The Allen-Bradley simulator stops after 10 minutes in Run mode, and the Siemens tools used here are time-limited trials.
- The MQTT broker accepts anonymous connections. That is acceptable on a private lab network, but not in a plant.

## Author

**Almonzir Mohamed**, final-year Mechatronics Engineering student at Asia Pacific University, Malaysia.

Released under the [MIT Licence](LICENSE).
