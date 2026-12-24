## Remeha Gateway 1.4.0 · Optional OpenTherm

**English** · One ESP32 app works with Recom alone or Recom plus OpenTherm. Configure the serial pins at `/recom`. The Calenta 40L view groups live OT measurements below boiler status. Home Assistant adds read-only OT sensors to the existing device as data arrives. The previous MQTT heartbeat fix is retained.

**Nederlands** · Eén ESP32-app voor Recom met en zonder OpenTherm. Stel de seriële pinnen in via `/recom`. Op de Calenta 40L-pagina staan de OT-kaarten onder Ketelstatus. Home Assistant voegt alleen-lezen OT-sensoren toe aan het bestaande apparaat zodra de meetgegevens binnenkomen.

**Deutsch** · Eine ESP32-App für Recom mit und ohne OpenTherm. Die seriellen Pins lassen sich unter `/recom` einstellen. Die Calenta-40L-Ansicht zeigt OT-Messwerte unter dem Kesselstatus. Home Assistant ergänzt das bestehende Gerät um schreibgeschützte OT-Sensoren.

### Downloads

- `Remeha.tapp` for the Tasmota filesystem. Keep this filename.
- `remeha_gateway.zip` for Home Assistant or HACS.
- `Remeha-Gateway.zip` contains both packages and documentation.
- `SHA256SUMS.txt` provides checksums for all three downloads.

### Upgrade and compatibility

Back up both installations. Check the UART defaults before switching boards. Use RX 16 / TX 17 on a compatible classic ESP32 or RX 39 / TX 38 on the reference ESP32-S3. Verify that both pins are free on your board. Reboot after saving new pins. The OT option requires a suitable interface, OT-enabled Tasmota and a working controller. Use non-retained telemetry every 30 seconds. The packages do not install firmware, a heating controller or site-specific automation.

### Optional replacement identity

By default the app derives its identity from the Wi-Fi MAC. To replace a gateway, take the old device offline first. Keep its MQTT topic. On the new device only, create `/remeha-gateway.json` with that exact topic and the previous 12-digit hexadecimal ID. Replace both example values before use.

```json
{"topic":"my-boiler","gateway_id":"02123456789A"}
```

Restart and check `gateway_source` in `/calenta.json` for `config`. An invalid ID or a topic mismatch falls back to the Wi-Fi identity. Remove the override and restart to restore the default. Never run two devices with the same identity or topic.

### Optional controller telemetry

After a valid OT report, a separate local controller may publish non-retained JSON to `tele/<topic>/OTCONTROL`. HCE, FLOOR, RAD and DEMAND are percentages. CH_ENABLE is 0 or 1. These values are for display only. They are not produced by the app.

```json
{"HCE":100,"FLOOR":40,"RAD":20,"DEMAND":40,"CH_ENABLE":1}
```
