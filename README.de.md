# Remeha Gateway

[English](README.md) · [Nederlands](README.nl.md) · **Deutsch**

Lokale Überwachung und Bedienung von Remeha-Heizgeräten über MQTT. Der ESP32 liest die serielle Schnittstelle. Home Assistant ergänzt Verlauf, Diagnose und ein Heizungsdashboard.

[![Open in HACS](https://my.home-assistant.io/badges/hacs_repository.svg?owner=deWethouder&repository=ha-remeha-gateway&category=integration)](https://my.home-assistant.io/redirect/hacs_repository/?owner=deWethouder&repository=ha-remeha-gateway&category=integration)
[![Add integration](https://my.home-assistant.io/badges/config_flow_start.svg)](https://my.home-assistant.io/redirect/config_flow_start/?domain=remeha_gateway)
[![Remeha.tapp](https://img.shields.io/badge/ESP32-Remeha.tapp-176a98?logo=espressif)](https://github.com/deWethouder/ha-remeha-gateway/releases/latest/download/Remeha.tapp)

[Home Assistant ZIP](https://github.com/deWethouder/ha-remeha-gateway/releases/latest/download/remeha_gateway.zip) · [ESP32 .tapp](https://github.com/deWethouder/ha-remeha-gateway/releases/latest/download/Remeha.tapp) · [HA + ESP32 ZIP](https://github.com/deWethouder/ha-remeha-gateway/releases/latest/download/Remeha-Gateway.zip) · [SHA-256](https://github.com/deWethouder/ha-remeha-gateway/releases/latest/download/SHA256SUMS.txt) · [Releases](https://github.com/deWethouder/ha-remeha-gateway/releases)

**Kompatibilität prüfen.** Referenzgerät ist eine Calenta 40L mit PCU-03 P5. [25 DDR-Profile](docs/profiles.md) sind hinterlegt. Weitere Geräte wurden nur mit simulierten Daten getestet. Dieses unabhängige Projekt unterstützt weder Avanta noch MCBA.

[Entwickler-Wiki · DDR-Protokoll und MQTT-API](https://github.com/deWethouder/ha-remeha-gateway/wiki)

## Aufbau wählen · v1.4.0

Beide Varianten verwenden **dieselbe `Remeha.tapp` und dieselbe HA-Integration**. Recom und MQTT sind für beide erforderlich. Das Anschlussbild zeigt den klassischen ESP32.

| Variante | ESP32 | Home Assistant |
|---|---|---|
| 1 · Nur Recom | Vorhandenen Thermostat beibehalten. OT-Pins frei lassen. | Kesseldaten, Diagnose und unterstützte Benutzereinstellungen über Recom. Keine zusätzlichen OT-Entitäten. |
| 2 · Recom mit OpenTherm | Geeignete OT-Schnittstelle und Tasmota mit OpenTherm-Treiber verwenden. Bei Datenempfang erscheint OpenTherm unter Ketelstatus auf der Calenta-40L-Seite. | Zusätzliche OT-Sensoren am selben Gerät für gemeldete Werte wie Vorlauf, Rücklauf, Modulation, Flamme und Störungen. Nur Lesezugriff. |

**Recom einrichten.** Nach der Installation **Recom en OpenTherm** (`/recom`) öffnen. Vorgaben sind RX 16 / TX 17 beim ESP32 und RX 39 / TX 38 beim ESP32-S3. Reservierte Pins einschließlich PSRAM prüfen. Zwei freie Pins wählen, speichern, neu starten und Kesseltyp und Live-Daten prüfen. Die Seite bleibt auch bei fehlgeschlagener Erkennung erreichbar. Die App speichert die Auswahl in `/remeha-pins.json` und sendet keine Testdaten über beliebige Pins.

**OpenTherm einrichten.** Geeignete Schnittstelle und nur einen Regler am Kesseleingang verwenden. Den Bus niemals direkt mit GPIO verbinden. OT RX und TX gemäß Schnittstellendokumentation in Tasmota einstellen. Die App erkennt Pins und Treiber automatisch. Busverkehr gesondert prüfen. Mit `TelePeriod 30` und `SensorRetain 0` muss `tele/<topic>/SENSOR` das Objekt `OPENTHERM` mit `conn` enthalten. Nach 95 Sekunden ohne neue Daten sind die Messwerte nicht verfügbar. Ein externer Regler kann optional Wärmebedarf über `tele/<topic>/OTCONTROL` melden (65 Sekunden gültig).

**Regelung.** Die App zeigt OT-Daten an und HA liest sie aus. Ein Heizungsregler bleibt erforderlich. Tasmota-Firmware, Ausfallschutz und vorausschauende Raumregelung sind separate Komponenten. Der Vorlaufsollwert kann bei ausgeschalteter Heizung sichtbar bleiben. Heizbetrieb und Flamme getrennt prüfen.

**Update.** ESP-Dateisystem und HA sichern. App ersetzen, Integration aktualisieren und MQTT-Topic sowie Identität beibehalten. Bei Hardwaretausch zuerst das alte Gerät ausschalten, dann die [optionale Gateway-ID](docs/release.md) übernehmen.

## ESP32 einrichten
Andere ESP32-Boards sind mit einer Tasmota-Version mit Berry, MQTT, Dateisystem, benötigter Kryptografie und freier UART möglich. Das Beispiel nutzt einen ESP32-WROOM-32 mit Tasmota 16.0.0.8. Pinbelegung und Versorgung prüfen. Diese Berry-App läuft nicht auf dem ESP8266. [Tasmota Berry](https://tasmota.github.io/docs/Berry-Introduction/)

### Kabel am ESP32 anlöten

**Ein Kabel für Strom und Daten.** Bei dieser Calenta 40L (PCU-03 P5) führen alle vier Adern direkt vom Servicestecker zum ESP32. Der Kessel versorgt das Board über VIN und GND. RX2 und TX2 übertragen UART-Daten mit 9600 8N1. Dieser Aufbau kommt ohne Zwischenadapter und USB-Versorgung aus.

![Calenta 40L ↔ ESP32](docs/uart.svg)

**Vermutlich RJ10 (4P4C)** in diesem Aufbau, wie [Remeha-Nutzer berichten](https://community.home-assistant.io/t/remeha-hot-water-boiler-heater-service-interface-support-realtime-statistics/69597). Vier Positionen, vier Kontakte und etwa 7,6 mm Steckerbreite prüfen. Ein sechspoliger RJ11-Stecker ist etwa 9,65 mm breit und kann ebenfalls vier Adern haben. Der abgebildete Stecker wurde nicht vermessen.

Die [Calenta-40L-Anleitung, §6.5.7, S. 45](https://documentation.remeha.nl/wp-content/uploads/sites/68/2025/12/Installatie-en-servicehandleiding-Calenta-40L-NL-V10.pdf#page=45) nennt eine Telefonbuchse für die Recom-Schnittstelle. RJ11, elektrische Daten und Pinbelegung sind dort nicht angegeben. **Rastnase zum Betrachter, Kabel nach unten**. A–D bezeichnen die Positionen im Foto von links nach rechts.

| Stecker | ESP32 |
|:---:|:---:|
| <img src="docs/plug.webp" alt="Calenta · Rastnase" width="280"> | <img src="docs/board.jpg" alt="ESP32 · VIN, RX2, TX2, GND" width="280"> |

| Position | Ader | ESP32 | Funktion |
|---|---|---|---|
| A | Gelb | VIN | Versorgung vom Kessel |
| B | Rot | RX2 · GPIO16 | Kessel TX → ESP RX |
| C | Schwarz | TX2 · GPIO17 | ESP TX → Kessel RX |
| D | Grün | GND | Masse |

1. Kontaktbelegung, Polarität, Spannung, Spitzenstrom, Isolation und 3,3-V-UART-Pegel am konkreten Gerät prüfen. Bei Unsicherheit nicht anschließen. Aderfarben können abweichen.
2. Beide Enden abziehen. Jede Ader auf Durchgang prüfen, beschriften, abisolieren und verzinnen. An die markierten Pads löten, auf Lötbrücken prüfen, isolieren und eine Zugentlastung vorsehen.
3. Vor dem Flashen über USB das Kesselkabel abziehen. Niemals beide Versorgungen kombinieren. Vor Freigabe der Bedienung Gerätetyp und Messwerte prüfen.

### Gateway laden

1. Konfiguration sichern und andere serielle Clients stoppen. MQTT-Broker und Tasmota-Zugriff absichern. Für die lokale Bedienung gibt es keine separate PIN.
2. Tasmota und Home Assistant mit demselben MQTT-Broker verbinden. Ein eindeutiges **Topic** wie `heizung_1` festlegen. Buchstaben, Ziffern, Unterstriche und Bindestriche sind möglich.
3. **Remeha.tapp** oben herunterladen und unverändert über **Tools → Manage File System** ins Hauptverzeichnis hochladen. ESP32 neu starten. Die Datei ist eine Berry-App, kein Firmware-Image.
4. Im Tasmota-Hauptmenü Modell, Firmware und Messwerte prüfen. Für unbekannte Profile bleibt der Schreibzugriff gesperrt.

## Home Assistant installieren

1. MQTT und Recorder in Home Assistant ab 2026.12 einrichten.
2. **Open in HACS** wählen. Falls nötig `https://github.com/deWethouder/ha-remeha-gateway` als benutzerdefiniertes Repository der Kategorie **Integration** hinzufügen. **Remeha Gateway** herunterladen und Home Assistant neu starten. Alternativ das HA-Archiv direkt nach `config/custom_components/remeha_gateway/` entpacken. Dort muss `manifest.json` liegen.
3. **Add integration** wählen oder **Einstellungen → Geräte & Dienste → Integration hinzufügen → Remeha Gateway** öffnen. Das exakte Tasmota-Topic eingeben. Für jedes weitere Gerät wiederholen.
4. Zum Lesen ist kein Schlüssel erforderlich. Für die Bedienung über HA den angezeigten öffentlichen Schlüssel als einzelne Textzeile in `remeha.pub` im Hauptverzeichnis des ESP32 speichern. ESP32 neu starten und Benutzersteuerung aktivieren. Den öffentlichen Schlüssel bei der Einrichtung für eine spätere Kopplung aufbewahren.

## Dashboard und Analyse

`custom:remeha-gateway-ketel` erstellt die Kessel- und Parameteransicht für das gewählte Gateway. Bei unterstützten Geräten kommt die Analyse hinzu. Die Vorlage enthält weder einen Hausgrundriss noch persönliche Entitäts-IDs. Messwerte und optionale Gaszählerdaten stammen aus der eigenen Home-Assistant-Instanz.

![Schauglas und Analysekarte zusammen mit simulierten Messwerten](docs/dashboard.png)

*Schauglas und Analysekarte zusammen mit simulierten Messwerten.*

Unter **Einstellungen → Dashboards → Dashboard hinzufügen** das Dashboard **Heizkessel · Remeha Gateway** wählen. Browser neu laden. Manuelle Konfiguration:

```yaml
strategy:
  type: custom:remeha-gateway-ketel
```

Bei mehreren Gateways die passende `entry_id` unter `strategy` ergänzen. Optional einen kumulativen Gaszähler in m³ in den Integrationsoptionen auswählen. Unterstützte Profile zeigen Brennerstarts, Laufzeit, Heizzyklen unter drei Minuten, Rücklauftemperatur und ΔT für heute, sieben oder dreißig Tage. Der Gasverbrauch umfasst den gesamten Haushalt. Messlücken reduzieren die Abdeckung. Die Analyse wird alle zwei Minuten aktualisiert.

Die Calenta 40L unterstützt P1–P8. Andere Modelle haben eigene Benutzerparameter. Warmwasser ist je nach Unterstützung auf 60–65 °C begrenzt. Installateurwerte sind schreibgeschützt. Unbestätigte Änderungen zuerst am Gerät prüfen.

`remeha_gateway` überschreibt die bisherige ESP-Link-Integration nicht. Es gibt keine automatische Migration. Vorher sichern, die alte serielle Verbindung beenden und Verweise in Dashboards und Automatisierungen prüfen. Einige Anzeigen im Dashboard und auf dem ESP32 sind weiterhin auf Niederländisch.

## MQTT-Erkennung und mehrere Heizgeräte

Für jedes Gerät einen ESP32 mit eigenem Tasmota-Topic am selben Broker verwenden. Nach der Identifikation meldet sich jedes Gateway einmal pro Minute unter `tele/<topic>/remeha_gateway`. Unter **Einstellungen → Geräte & Dienste → Entdeckt** einzeln bestätigen. Die manuelle Einrichtung bleibt verfügbar. Topic beibehalten, pro ESP32 einen eigenen öffentlichen Schlüssel und pro Dashboard eine eigene Eintrags-ID verwenden. Ein gemeinsamer Gaszähler zeigt keinen Einzelverbrauch je Gerät.
