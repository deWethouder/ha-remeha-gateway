# Remeha Gateway

[English](README.md) · **Nederlands** · [Deutsch](README.de.md)

Lees je Remeha-ketel lokaal uit en bedien de gebruikersinstellingen via MQTT. De ESP32 verzorgt de seriële verbinding. Home Assistant voegt historie, diagnose en een verwarmingsdashboard toe.

[![Open in HACS](https://my.home-assistant.io/badges/hacs_repository.svg?owner=deWethouder&repository=ha-remeha-gateway&category=integration)](https://my.home-assistant.io/redirect/hacs_repository/?owner=deWethouder&repository=ha-remeha-gateway&category=integration)
[![Add integration](https://my.home-assistant.io/badges/config_flow_start.svg)](https://my.home-assistant.io/redirect/config_flow_start/?domain=remeha_gateway)
[![Remeha.tapp](https://img.shields.io/badge/ESP32-Remeha.tapp-176a98?logo=espressif)](https://github.com/deWethouder/ha-remeha-gateway/releases/latest/download/Remeha.tapp)

[Home Assistant ZIP](https://github.com/deWethouder/ha-remeha-gateway/releases/latest/download/remeha_gateway.zip) · [ESP32 .tapp](https://github.com/deWethouder/ha-remeha-gateway/releases/latest/download/Remeha.tapp) · [HA + ESP32 ZIP](https://github.com/deWethouder/ha-remeha-gateway/releases/latest/download/Remeha-Gateway.zip) · [SHA-256](https://github.com/deWethouder/ha-remeha-gateway/releases/latest/download/SHA256SUMS.txt) · [Releases](https://github.com/deWethouder/ha-remeha-gateway/releases)

**Controleer de compatibiliteit.** De referentieketel is een Calenta 40L met PCU-03 P5. Er zijn [25 DDR-profielen](docs/profiles.md). De andere typen zijn alleen met simulaties getest. Dit onafhankelijke project ondersteunt geen Avanta of MCBA.

[Ontwikkelaarswiki · DDR-protocol en MQTT-API](https://github.com/deWethouder/ha-remeha-gateway/wiki)

## Kies je opstelling · v1.4.0

Beide opstellingen gebruiken **dezelfde `Remeha.tapp` en dezelfde HA-integratie**. Voor beide heb je Recom en MQTT nodig. De aansluittekening hieronder toont de klassieke ESP32.

| Opstelling | ESP32 | Home Assistant |
|---|---|---|
| 1 · Alleen Recom | Laat de bestaande thermostaat werken. Wijs geen OT-pinnen toe. | Ketelgegevens, diagnose en ondersteunde gebruikersinstellingen via Recom. Geen extra OT-entiteiten. |
| 2 · Recom met OpenTherm | Gebruik een geschikte OT-interface en Tasmota met OpenTherm-driver. Zodra de driver gegevens toont, verschijnt OpenTherm onder Ketelstatus op de Calenta 40L-pagina. | Hetzelfde apparaat krijgt alleen-lezen OT-sensoren voor de gemelde waarden, waaronder aanvoer, retour, modulatie, vlam en storingen. |

**Recom instellen.** Open na installatie **Recom en OpenTherm** (`/recom`). De standaard is RX 16 / TX 17 op een ESP32 en RX 39 / TX 38 op een ESP32-S3. Controleer welke pinnen je bord gebruikt, ook voor PSRAM. Kies twee vrije pinnen, sla op, herstart en controleer het keteltype en de actuele metingen. De pagina blijft bereikbaar als de herkenning mislukt. De app bewaart de keuze in `/remeha-pins.json` en stuurt geen testberichten over willekeurige pinnen.

**OpenTherm instellen.** Gebruik een geschikte OT-interface en één regelaar op de ketelingang. Sluit de bus nooit direct op GPIO aan. Stel OT RX en TX in Tasmota in volgens de handleiding van je interface. De app herkent de pinnen en de driver automatisch. Controleer daarna de busverbinding. Gebruik `TelePeriod 30`, `SensorRetain 0` en het standaardtopic `tele/<topic>/SENSOR`. Controleer of `OPENTHERM` met `conn` binnenkomt. Na 95 seconden zonder verse gegevens worden de sensoren onbeschikbaar. Een externe regelaar kan optioneel warmtevraag aanleveren op `tele/<topic>/OTCONTROL` (65 seconden geldig).

**Wat regelt de ketel?** De app toont OT-metingen en HA leest ze uit. Zorg zelf voor een werkende verwarmingsregelaar. Tasmota-firmware, uitvalbeveiliging en de voorspellende kamerregeling zijn aparte onderdelen. De laatst gevraagde aanvoertemperatuur kan zichtbaar blijven als de cv uit is. Kijk ook naar cv-bedrijf en vlam.

**Bijwerken.** Maak eerst een back-up van het ESP-bestandssysteem en HA. Vervang de app en werk de integratie bij met behoud van MQTT-topic en identiteit. Schakel bij vervanging de oude ESP uit voordat je het [optionele gateway-ID](docs/release.md) overneemt.

## ESP32 installeren
Ook andere ESP32-borden zijn bruikbaar met een Tasmota-build met Berry, MQTT, bestandssysteem, de vereiste cryptografie en een vrije UART. Het voorbeeld gebruikt een ESP32-WROOM-32 met Tasmota 16.0.0.8. Controleer de beschikbare pinnen en voeding. Deze Berry-app werkt niet op de ESP8266. [Tasmota Berry](https://tasmota.github.io/docs/Berry-Introduction/)

### Kabel aan de ESP32 solderen

**Eén kabel voor voeding en data.** Bij deze Calenta 40L (PCU-03 P5) lopen alle vier de aders rechtstreeks van de servicestekker naar de ESP32. De ketel voedt de ESP32 via VIN en GND. RX2 en TX2 verzorgen de seriële verbinding op 9600 8N1. Deze opstelling werkt zonder tussenadapter of USB-voeding.

![Calenta 40L ↔ ESP32](docs/uart.svg)

**Waarschijnlijk RJ10 (4P4C)** voor deze opstelling, zoals [Remeha-gebruikers melden](https://community.home-assistant.io/t/remeha-hot-water-boiler-heater-service-interface-support-realtime-statistics/69597). Controleer vier posities, vier contacten en een stekkerbreedte van circa 7,6 mm. Een RJ11-stekker met zes posities is circa 9,65 mm breed en kan ook vier aders hebben. De gefotografeerde stekker is niet opgemeten.

De [Calenta 40L-handleiding, §6.5.7, p. 45](https://documentation.remeha.nl/wp-content/uploads/sites/68/2025/12/Installatie-en-servicehandleiding-Calenta-40L-NL-V10.pdf#page=45) noemt dit de telefoonconnector voor de Recom-interface. Remeha vermeldt daar geen RJ11-aanduiding, elektrische specificaties of pinnummering. Houd het **borglipje naar je toe en de kabel omlaag**. Lees van links naar rechts. A–D zijn posities op de foto.

| Stekker | ESP32 |
|:---:|:---:|
| <img src="docs/plug.webp" alt="Calenta · borglip" width="280"> | <img src="docs/board.jpg" alt="ESP32 · VIN, RX2, TX2, GND" width="280"> |

| Positie | Ader | ESP32 | Functie |
|---|---|---|---|
| A | Geel | VIN | Voeding uit ketel |
| B | Rood | RX2 · GPIO16 | Ketel TX → ESP RX |
| C | Zwart | TX2 · GPIO17 | ESP TX → ketel RX |
| D | Groen | GND | Massa |

1. Controleer voor jouw print en ketel de pinbezetting, polariteit, spanning, piekstroom, isolatie en 3,3V-UART-compatibiliteit. Laat de kabel los als die gegevens ontbreken. Kleuren kunnen per kabel verschillen.
2. Koppel beide uiteinden los. Meet iedere ader door, label, strip en vertin de uiteinden. Soldeer op de aangegeven pads, controleer op tinbruggen, isoleer de aansluitingen en zorg voor trekontlasting.
3. Maak de ketelkabel los voordat je USB aansluit om te flashen. Combineer beide voedingen nooit. Controleer na het opstarten het toesteltype en de meetwaarden voordat je bediening inschakelt.

### Gateway laden

1. Maak een back-up. Stop andere seriële clients. Beveilig de MQTT-broker en de toegang tot Tasmota. De lokale bediening heeft geen afzonderlijke pincode.
2. Verbind Tasmota met dezelfde MQTT-broker als Home Assistant. Kies een uniek **Topic**, bijvoorbeeld `ketel_1`. Gebruik letters, cijfers, een liggend streepje of een koppelteken.
3. Download **Remeha.tapp** hierboven. Upload het bestand zonder uitpakken of hernoemen naar de hoofdmap via **Tools → Manage File System**. Herstart de ESP32. Dit is een Berry-app, geen firmwarebestand.
4. Open het Tasmota-hoofdmenu. Controleer toesteltype, firmware en metingen. Bij een onbekend profiel blijft schrijven uit.

## Home Assistant installeren

1. Configureer MQTT en Recorder in Home Assistant 2026.12 of nieuwer.
2. Klik op **Open in HACS**. Voeg zo nodig `https://github.com/deWethouder/ha-remeha-gateway` toe als aangepaste repository van het type **Integratie**. Download **Remeha Gateway** en herstart Home Assistant. Handmatig installeren kan door de HA-zip uit te pakken in `config/custom_components/remeha_gateway/`. Daar moet `manifest.json` direct in staan.
3. Klik op **Add integration** of ga naar **Instellingen → Apparaten en diensten → Integratie toevoegen → Remeha Gateway**. Vul exact het Tasmota-topic in. Herhaal voor een tweede gateway.
4. Voor uitlezen is geen sleutel nodig. Voor bediening vanuit HA bewaar je alleen de getoonde publieke sleutel als één tekstregel in `remeha.pub` in de hoofdmap van de ESP32. Herstart de ESP32 en schakel gebruikersbediening in. Bewaar de publieke sleutel bij het instellen als je later wilt koppelen.

## Dashboard en analyse

`custom:remeha-gateway-ketel` bouwt de tabbladen Ketel en Parameters op met de entiteiten van de gekozen gateway. Als de ketel analyse ondersteunt, verschijnt ook Analyse. Het sjabloon bevat geen woningplattegrond of persoonlijke entiteits-ID’s. Je eigen Home Assistant levert de meetwaarden en eventueel het verbruik van de gekoppelde gasmeter.

![Kijkglas en analysekaart samen in beeld met fictieve meetwaarden](docs/dashboard.png)

*Kijkglas en analysekaart samen in beeld met fictieve meetwaarden.*

Kies **Instellingen → Dashboards → Dashboard toevoegen** en selecteer **Ketel · Remeha Gateway**. Ververs de browser. Voor handmatige configuratie:

```yaml
strategy:
  type: custom:remeha-gateway-ketel
```

Voeg bij meerdere ketels onder `strategy` de gewenste `entry_id` toe. Kies bij de integratieopties desgewenst een cumulatieve gasmeter in m³. Analyse toont bij geschikte profielen branderstarts, brandduur, cv-cycli korter dan drie minuten, retourtemperatuur en ΔT. De grafieken tonen vandaag, zeven of dertig dagen. Gas betreft de hele woning. Ontbrekende metingen beperken de dekking. De analyse ververst elke twee minuten.

De Calenta 40L ondersteunt P1–P8. Andere toestellen hebben eigen gebruikersvelden. Tapwatertemperatuur is waar ondersteund begrensd tot 60–65 °C. Installateurswaarden zijn alleen uitleesbaar. Controleer bij een onbevestigde opdracht eerst de ketel.

Deze integratie gebruikt `remeha_gateway`. De oude ESP-Link-integratie wordt niet overschreven of automatisch gemigreerd. Maak een back-up, stop de oude seriële koppeling en controleer verwijzingen in dashboards en automatiseringen.

## MQTT-discovery en meerdere ketels

Gebruik één ESP32 per ketel met een uniek Tasmota-topic op dezelfde broker. Na herkenning meldt de ESP32 zich iedere minuut via `tele/<topic>/remeha_gateway`. Bevestig iedere gateway onder **Instellingen → Apparaten en diensten → Ontdekt**. Handmatig toevoegen via het topic blijft mogelijk. Houd het topic vast en gebruik per ESP32 een eigen publieke koppelsleutel en per dashboard een eigen entry-ID. Een gedeelde gasmeter geeft geen afzonderlijk verbruik per ketel.
