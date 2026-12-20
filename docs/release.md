## 1.3.1 · Tasmota MQTT heartbeat fix

**English** · Frequent status changes could postpone periodic snapshots indefinitely, causing Home Assistant to show stale boiler service data. The gateway now keeps its six-second heartbeat during status changes. To apply this fix, update `Remeha.tapp` on the ESP32 and restart Tasmota. The Home Assistant integration code is unchanged.

**Nederlands** · Bij veel statuswijzigingen konden periodieke MQTT-berichten uitblijven, waardoor servicegegevens in Home Assistant verouderden. De gateway blijft nu ook bij statuswijzigingen om de zes seconden een periodiek bericht sturen. Werk `Remeha.tapp` op de ESP32 bij en herstart Tasmota. De code van de Home Assistant-integratie is gelijk gebleven.

**Deutsch** · Häufige Statusänderungen konnten die regelmäßigen MQTT-Meldungen so lange verzögern, dass Home Assistant veraltete Servicedaten anzeigte. Das Gateway behält jetzt auch bei Statusänderungen den Sechs-Sekunden-Takt bei. Für die Korrektur `Remeha.tapp` auf dem ESP32 aktualisieren und Tasmota neu starten. Der Code der Home-Assistant-Integration ist unverändert.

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
