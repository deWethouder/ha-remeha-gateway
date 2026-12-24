"""Boiler burner and demand signals."""

from homeassistant.components.binary_sensor import BinarySensorDeviceClass, BinarySensorEntity

from .entity import BoilerEntity


async def async_setup_entry(hass, entry, async_add_entities):
    from .opentherm import subscribe
    await subscribe(hass, entry, async_add_entities, 'binary_sensor')
    from .analysis import Link
    async_add_entities([Link(entry)])
    if entry.runtime_data.generic:
        from .ddr import entities
        async_add_entities(list(entities(entry,"binary_sensor")))
        return
    """Add burner, flame and demand signals."""
    async_add_entities(
        [
            BoilerBinarySensor(entry, "modulating_demand", "Modulerende warmtevraag"),
            BoilerBinarySensor(entry, "ignition_active", "Ontsteking actief"),
            BoilerBinarySensor(entry, "gas_valve_open", "Gasklep open"),
            BoilerBinarySensor(entry, "pump_running", "Circulatiepomp actief"),
            BoilerBinarySensor(entry, "dhw_eco", "Tapwater in ecostand"),
            BoilerBinarySensor(entry, "modulating_controller", "Modulerende regelaar"),
            BoilerBinarySensor(entry, "frost_protection", "Vorstbeveiliging actief"),
            BoilerBinarySensor(entry, "dhw_blocked", "Tapwater geblokkeerd"),
            BoilerBinarySensor(entry, "legionella_cycle", "Legionellaprogramma actief"),
            BoilerBinarySensor(entry, "blocking_contact", "Blokkeercontact gesloten"),
            BoilerBinarySensor(entry, "release_contact", "Vrijgavecontact gesloten"),
            BoilerBinarySensor(entry, "tap_contact", "Tapschakelaar gesloten"),
            BoilerBinarySensor(entry, "gas_pressure_contact", "Minimumgasdrukcontact gesloten"),
            BoilerBinarySensor(entry, "ch_enabled", "Cv-vrijgave"),
            BoilerBinarySensor(entry, "dhw_enabled", "Tapwatervrijgave"),
            BoilerBinarySensor(entry, "external_diverter_contact", "Externe driewegklep · contact gesloten"),
            BoilerBinarySensor(entry, "external_gas_contact", "Externe gasklep · contact gesloten"),
            BoilerBinarySensor(entry, "cylinder_pump_contact", "Boilerpomp · contact gesloten"),
            BoilerBinarySensor(entry, "external_ch_pump", "Externe cv-pomp · aanstuursignaal"),
            BoilerBinarySensor(entry, "status_contact", "Meldrelais · contact gesloten"),
            BoilerBinarySensor(entry, "ot_smart_power", "OpenTherm Smart Power"),
            BoilerBinarySensor(entry, "hru_contact", "WTW · contact gesloten"),
            BoilerBinarySensor(entry, "burner", "Brander actief", BinarySensorDeviceClass.HEAT),
            BoilerBinarySensor(entry, "flame_detected", "Vlam gedetecteerd"),
            BoilerBinarySensor(entry, "ch_demand", "CV-vraag"),
            BoilerBinarySensor(entry, "dhw_demand", "Warmwatervraag"),
        ]
    )


class BoilerBinarySensor(BoilerEntity, BinarySensorEntity):
    """Boolean status from the boiler controller."""

    def __init__(self, entry, key, name, device_class=None):
        super().__init__(entry, key, name)
        self._attr_device_class = device_class

    @property
    def is_on(self):
        """Return the actual signal, never a decorative flame state."""
        return self.reading
