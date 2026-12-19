## 1.3.0 · MQTT discovery

**English** · Automatic discovery for multiple ESP32 gateways. Set a unique Tasmota Topic per boiler and confirm each discovery in Home Assistant. Update both packages. [Wiring and soldering guide](https://github.com/deWethouder/ha-remeha-gateway#solder-the-esp32-cable).

**Nederlands** · Automatische herkenning van meerdere gateways. Geef elke ESP32 een eigen topic en bevestig het apparaat in Home Assistant. Werk beide pakketten bij. [Soldeerhandleiding](https://github.com/deWethouder/ha-remeha-gateway/blob/main/README.nl.md).

**Deutsch** · Automatische Erkennung mehrerer Gateways. Pro Gerät ein eigenes MQTT-Topic verwenden und die Erkennung in Home Assistant bestätigen. Beide Pakete aktualisieren. [Lötanleitung](https://github.com/deWethouder/ha-remeha-gateway/blob/main/README.de.md).

## English

Remeha Gateway for ESP32 Tasmota and Home Assistant. Includes MQTT monitoring, automatic DDR profile selection, model-specific user controls and heating analysis. The reference device is a Calenta 40L PCU-03 P5. Other mapped profiles are simulation-tested only.

[Install with HACS](https://my.home-assistant.io/redirect/hacs_repository/?owner=deWethouder&repository=ha-remeha-gateway&category=integration) · [Add integration after restart](https://my.home-assistant.io/redirect/config_flow_start/?domain=remeha_gateway) · [English guide](https://github.com/deWethouder/ha-remeha-gateway#readme)

- **Remeha.tapp** — upload unchanged to the ESP32 filesystem.
- **remeha_gateway.zip** — Home Assistant integration for HACS or manual installation.
- **Remeha-Gateway.zip** — both packages and documentation.
- **SHA256SUMS.txt** — file integrity checks.

Home Assistant 2026.12+, MQTT and Recorder are required. The new domain is separate from the previous integration. Back up before switching. Some device and chart labels remain in Dutch.

## Nederlands

[Installatiehandleiding](https://github.com/deWethouder/ha-remeha-gateway/blob/main/README.nl.md) · Upload **Remeha.tapp** naar Tasmota. Installeer **remeha_gateway.zip** via HACS of handmatig. **Remeha-Gateway.zip** bevat beide onderdelen. Alleen de Calenta 40L PCU-03 P5 is op een echte ketel getest. Er is geen automatische migratie.

## Deutsch

[Installationsanleitung](https://github.com/deWethouder/ha-remeha-gateway/blob/main/README.de.md) · **Remeha.tapp** auf Tasmota hochladen. **remeha_gateway.zip** über HACS oder manuell installieren. **Remeha-Gateway.zip** enthält beide Komponenten. Nur die Calenta 40L PCU-03 P5 wurde an einem realen Gerät getestet. Keine automatische Migration.
