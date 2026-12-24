# Remeha Gateway for Home Assistant with ESP32 and MQTT

**English** · [Nederlands](README.nl.md) · [Deutsch](README.de.md)

Local monitoring and user controls for Remeha boilers over MQTT. The ESP32 reads the serial interface. Home Assistant adds history, diagnostics and a heating dashboard.

[![Open in HACS](https://my.home-assistant.io/badges/hacs_repository.svg?owner=deWethouder&repository=ha-remeha-gateway&category=integration)](https://my.home-assistant.io/redirect/hacs_repository/?owner=deWethouder&repository=ha-remeha-gateway&category=integration)
[![Add integration](https://my.home-assistant.io/badges/config_flow_start.svg)](https://my.home-assistant.io/redirect/config_flow_start/?domain=remeha_gateway)
[![Remeha.tapp](https://img.shields.io/badge/ESP32-Remeha.tapp-176a98?logo=espressif)](https://github.com/deWethouder/ha-remeha-gateway/releases/latest/download/Remeha.tapp)

[Home Assistant ZIP](https://github.com/deWethouder/ha-remeha-gateway/releases/latest/download/remeha_gateway.zip) · [ESP32 .tapp](https://github.com/deWethouder/ha-remeha-gateway/releases/latest/download/Remeha.tapp) · [HA + ESP32 ZIP](https://github.com/deWethouder/ha-remeha-gateway/releases/latest/download/Remeha-Gateway.zip) · [SHA-256](https://github.com/deWethouder/ha-remeha-gateway/releases/latest/download/SHA256SUMS.txt) · [Releases](https://github.com/deWethouder/ha-remeha-gateway/releases)

**Start with compatibility.** The reference system is a Calenta 40L with PCU-03 P5. [25 DDR profiles](docs/profiles.md) are mapped. Other types were tested with simulated data only. This is an independent community project. It does not support Avanta, MCBA or every Remeha bus.

[Developer wiki · DDR protocol and MQTT API](https://github.com/deWethouder/ha-remeha-gateway/wiki)

## Choose your setup · v1.4.0

Both setups use **the same `Remeha.tapp` and Home Assistant ZIP**. Both require a working Recom serial connection and MQTT. The cable diagram below shows the classic ESP32 example.

| Setup | ESP32 | Home Assistant |
|---|---|---|
| 1 · Recom only | Keep the existing thermostat. Leave the OT pins unassigned. | Boiler data, diagnostics and supported user settings via Recom. No extra OT entities. |
| 2 · Recom + OpenTherm | Add a compatible OT interface and Tasmota with the OpenTherm driver. On the Calenta 40L page, OpenTherm appears below Ketelstatus when the driver reports data. | The same device gains read-only OT sensors for the values actually reported, including flow, return, modulation, flame and faults. |

**Recom setup.** After installing the app, open **Recom en OpenTherm** (`/recom`). Defaults are RX 16 / TX 17 on ESP32 and RX 39 / TX 38 on ESP32-S3. Check board reservations including PSRAM before wiring. Select two free pins, save, restart and check the detected boiler and live data. The page remains available if identification fails. The app stores the choice in `/remeha-pins.json`. It never scans by transmitting on arbitrary pins.

**OT setup.** Use a suitable OpenTherm interface and one controller on the boiler input. Never connect the bus directly to GPIO. Configure OT RX/TX in Tasmota according to your interface. The app checks the pin assignments and driver automatically. Verify live traffic separately. Use `TelePeriod 30`, `SensorRetain 0` and the standard `tele/<topic>/SENSOR` topic. Check for an `OPENTHERM` object with `conn`. HA expires stale telemetry after 95 seconds. A separate controller can supply optional demand data via `tele/<topic>/OTCONTROL` (65-second timeout).

**Scope.** The app displays OT data. The HA integration reads OT telemetry. Neither package installs a thermostat, Tasmota firmware, a watchdog or a room prediction service. Keep a working heating controller. An OT setpoint can remain visible when heating is off. Check CV activity and flame separately.

**Upgrade.** Back up the ESP filesystem and HA first. Replace the app and update the integration, retaining the MQTT topic and identity. For hardware replacement only, turn off the previous gateway before using [the optional identity override](docs/release.md).

## 1. Prepare the ESP32
Other ESP32 boards can work if their Tasmota build supports Berry, MQTT, the filesystem, the required cryptography and a free UART. The example uses an ESP32-WROOM-32 with Tasmota 16.0.0.8. Check pin availability and supply requirements. ESP8266 cannot run this Berry app. [Tasmota Berry](https://tasmota.github.io/docs/Berry-Introduction/)

### Solder the ESP32 cable

**One cable supplies power and carries data.** In this Calenta 40L (PCU-03 P5) build, all four wires run directly from the service plug to the ESP32. The boiler powers VIN and GND. RX2 and TX2 carry UART data at 9600 8N1. There is no separate adapter or USB supply in this build.

![Calenta 40L ↔ ESP32](docs/uart.svg)

**Likely RJ10 (4P4C)** for this build, as [reported by Remeha users](https://community.home-assistant.io/t/remeha-hot-water-boiler-heater-service-interface-support-realtime-statistics/69597). Verify four positions and four contacts on a plug about 7.6 mm wide. A six-position RJ11-style plug is about 9.65 mm wide and can also have four wires. The photographed plug has not been measured.

The [Calenta 40L manual, §6.5.7, p. 45](https://documentation.remeha.nl/wp-content/uploads/sites/68/2025/12/Installatie-en-servicehandleiding-Calenta-40L-NL-V10.pdf#page=45) calls this a telephone connector for the Recom interface. It gives no RJ11 designation, electrical ratings or contact numbering. **Latch facing you, cable down**, read left to right. A–D are photo positions only.

| Plug | ESP32 |
|:---:|:---:|
| <img src="docs/plug.webp" alt="Calenta · latch" width="280"> | <img src="docs/board.jpg" alt="ESP32 · VIN, RX2, TX2, GND" width="280"> |

| Position | Wire | ESP32 | Function |
|---|---|---|---|
| A | Yellow | VIN | Supply from boiler |
| B | Red | RX2 · GPIO16 | Boiler TX → ESP RX |
| C | Black | TX2 · GPIO17 | ESP TX → boiler RX |
| D | Green | GND | Ground |

1. Verify the port pinout, polarity, voltage, peak current capacity, isolation and 3.3 V UART compatibility for your exact hardware before connecting. If unknown, leave it disconnected. Do not rely on wire colours alone.
2. With both ends unplugged, continuity-test each wire. Label, strip and tin the ends. Solder to the labelled pads shown above, check for bridges, insulate and secure the cable jacket.
3. Disconnect the boiler cable before connecting USB for flashing. Never combine both supplies. Check the detected model and live readings before enabling controls.

### Load the gateway

1. Back up Tasmota and your existing gateway. Stop any other serial client. Use a protected network, authenticated broker and restricted access to the Tasmota interface. The local controls have no separate PIN.
2. Connect Tasmota to the same MQTT broker as Home Assistant. Set a unique **Topic**, for example `boiler_main`. Use letters, digits, underscores or hyphens.
3. Download [Remeha.tapp](https://github.com/deWethouder/ha-remeha-gateway/releases/latest/download/Remeha.tapp). Upload it unchanged to the root of **Tools → Manage File System** and restart the ESP32. This is a Berry app, not a firmware image.
4. Open the Tasmota main menu. Check the detected model, firmware, flow temperature and pressure before enabling controls. An unknown profile remains read-only.

## 2. Install Home Assistant

1. Configure MQTT and Recorder in Home Assistant. This release targets Home Assistant 2026.12 or newer.
2. Use **Open in HACS** above. If prompted, add `https://github.com/deWethouder/ha-remeha-gateway` as a custom **Integration** repository. Download **Remeha Gateway** and restart Home Assistant. For manual installation, extract the Home Assistant ZIP directly into `config/custom_components/remeha_gateway/` so that folder contains `manifest.json`.
3. Use **Add integration** above, or select **Settings → Devices & services → Add integration → Remeha Gateway**. Enter the exact Tasmota Topic. Repeat for each gateway.
4. Monitoring works without a pairing file. To allow user settings from HA, copy just the displayed public key as one plain-text line into `remeha.pub` in the ESP32 filesystem root. Restart the ESP32 and enable user controls in HA. Save the public key during setup if you plan to pair later. Never share private keys.

## 3. Add the dashboard

`custom:remeha-gateway-ketel` builds the boiler and parameter views from the selected gateway. The analysis view appears when supported. The template includes no floor plan or home-specific entity IDs. Live readings and any linked household gas meter come from your Home Assistant instance.

![Sight glass and analysis card shown together with simulated readings](docs/dashboard.png)

*Sight glass and analysis card shown together with simulated readings.*

Select **Settings → Dashboards → Add dashboard** and choose the Remeha Gateway boiler dashboard. Refresh your browser after updates. For manual dashboard setup use:

```yaml
strategy:
  type: custom:remeha-gateway-ketel
```

With multiple gateways add `entry_id` under `strategy`. Copy the entry ID from the relevant integration menu. Under **Configure**, optionally select a cumulative household gas meter in m³. Supported profiles show daily burner starts, runtime, short heating cycles under three minutes, return temperature, temperature difference and 1/7/30-day charts. Gas includes all household use. Gaps in Recorder history reduce coverage. The analysis refreshes every two minutes.

## Limits and upgrades

The Calenta 40L reference supports P1–P8. Other profiles have different user settings. DHW temperature is limited to 60–65 °C where supported. Installer settings are read-only. Verify changes at the appliance. If confirmation fails, check the actual value before retrying.

This repository uses `remeha_gateway`. It does not overwrite or migrate the previous ESP-Link integration. Back up first, disconnect the old client and review dashboard and automation references after migration. Keep only one gateway on the serial interface. The integration includes English, Dutch and German translations. Some device labels, analysis cards and ESP32 screens are still in Dutch.

## Build and verification

Run `python3 tests/test_metrics.py` and `python3 tools/package.py` with Python 3.11+. The `dist/` directory contains the HACS archive, ESP32 application, complete package and checksums. Verify downloads with `sha256sum -c SHA256SUMS.txt` in a directory containing all three packages.

## MQTT discovery and multiple boilers

Give each ESP32 a different Tasmota Topic on the same broker. Use one ESP32 per boiler. After identification, each gateway announces itself on `tele/<topic>/remeha_gateway` once a minute. In **Settings → Devices & services → Discovered**, confirm each gateway separately. The manual topic wizard is still available. Keep each topic stable and use a separate pairing key for each ESP32. Use a separate dashboard entry ID and avoid assigning the same household gas meter to multiple boilers when comparing consumption.
