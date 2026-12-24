"""Temperature, circulation and operating sensors."""

from homeassistant.components.sensor import SensorDeviceClass, SensorEntity, SensorStateClass
from homeassistant.const import PERCENTAGE, UnitOfPressure, UnitOfTemperature
from homeassistant.helpers.entity import EntityCategory

from .diagnostics import describe_diagnostic
from .entity import BoilerEntity, BoilerParameter
from .parameter_catalog import LEVELS, PARAMETERS

TEMPERATURES = {
    "flow_temperature": "Aanvoertemperatuur",
    "return_temperature": "Retourtemperatuur",
    "dhw_inlet_temperature": "Koudwaterinlaat",
    "outdoor_temperature": "Buitentemperatuur",
    "cylinder_temperature": "Boilervattemperatuur",
    "boiler_temperature": "Keteltemperatuur",
    "room_temperature": "Ruimtetemperatuur",
    "ch_setpoint": "CV-setpoint",
    "dhw_setpoint": "Warmwater-setpoint",
    "room_setpoint": "Ruimte-setpoint",
    "internal_setpoint": "Intern setpoint",
    "control_temperature": "Ketelregeling temperatuur",
    "solar_temperature": "Zonnecollectortemperatuur",
}

NUMERIC = {
    "requested_power": ("Gewenst maximumvermogen", PERCENTAGE, None),
    "temperature_difference": ("Temperatuurverschil", UnitOfTemperature.CELSIUS, None),
    "pressure": ("Waterdruk", UnitOfPressure.BAR, SensorDeviceClass.PRESSURE),
    "pump_speed": ("Pompsnelheid", PERCENTAGE, None),
    "fan_speed": ("Ventilatortoerental", "rpm", None),
    "fan_setpoint": ("Ventilator-setpoint", "rpm", None),
    "burner_power": ("Brandervermogen", PERCENTAGE, None),
    "available_power": ("Beschikbaar vermogen", PERCENTAGE, None),
    "ionisation_current": ("Ionisatiestroom", "µA", None),
    "dhw_flow_rate": ("Warmwaterdebiet", "L/min", SensorDeviceClass.VOLUME_FLOW_RATE),
}

DIAGNOSTICS = {
    "status_code": ("Statuscode", "Ketelbedrijf", "mdi:fire"),
    "substatus_code": ("Substatuscode", "Bedrijfsfase", "mdi:list-status"),
    "blocking_code": ("Blokkeringscode", "Tijdelijke blokkering", "mdi:alert-outline"),
    "lockout_code": ("Vergrendelingscode", "Vergrendeling", "mdi:lock-alert-outline"),
    "three_way_valve": ("Driewegklep", "Stand driewegklep", "mdi:valve"),
}


async def async_setup_entry(hass, entry, async_add_entities):
    from .opentherm import subscribe
    await subscribe(hass, entry, async_add_entities, 'sensor')
    from .analysis import setup
    setup(hass,entry,async_add_entities)
    if entry.runtime_data.generic:
        from .ddr import entities
        async_add_entities(list(entities(entry,"sensor")))
        return
    """Add all decoded status sensors."""
    entities = [
        BoilerSensor(entry, key, name, UnitOfTemperature.CELSIUS, SensorDeviceClass.TEMPERATURE)
        for key, name in TEMPERATURES.items()
    ]
    entities.extend(
        BoilerSensor(entry, key, name, unit, device_class)
        for key, (name, unit, device_class) in NUMERIC.items()
    )
    entities.extend(
        BoilerDiagnostic(entry, key, name)
        for key, (name, _, _) in DIAGNOSTICS.items()
    )
    entities.extend(
        BoilerDiagnostic(entry, key, name, icon=icon)
        for key, (_, name, icon) in DIAGNOSTICS.items()
    )
    entities.append(BoilerParameterLevel(entry, "parameter_level", "Parameterniveau"))
    entities.extend(
        BoilerParameterReading(entry, key)
        for key, parameter in PARAMETERS.items()
        if not entry.runtime_data.can_change(key) and parameter.level <= entry.runtime_data.parameter_level
    )
    if entry.runtime_data.tasmota and entry.runtime_data.parameter_level>=2:
        for i in (*range(1,9),*range(17,24),*range(25,48),*range(59,63),*range(65,127)):
            if f"P{i}" not in PARAMETERS and entry.runtime_data.parameter_level >= (2 if i==47 else 3):
                entities.append(ExtraReading(entry,i))
    entities.extend(CalentaServiceSensor(entry,k,v) for k,v in {'pump_hours': 'Draaiuren cv- en tapwaterpomp', 'valve_hours': 'Driewegklep in tapwaterstand · uren', 'burner_hours': 'Branderuren totaal', 'dhw_hours': 'Branderuren tapwater', 'power_hours': 'Uren onder spanning', 'pump_starts': 'Pompstarts totaal', 'valve_cycles': 'Cycli driewegklep', 'dhw_starts': 'Branderstarts tapwater', 'burner_starts': 'Branderstarts totaal', 'failed_starts': 'Mislukte branderstarts', 'flame_losses': 'Vlamwegval totaal', 'pcu_profile': 'Toestelidentificatie', 'blocking_history': 'Blokkeringen in geheugen', 'lockout_history': 'Vergrendelingen in geheugen'}.items())
    async_add_entities(entities)


class BoilerSensor(BoilerEntity, SensorEntity):
    """One measurement."""

    def __init__(self, entry, key, name, unit, device_class):
        super().__init__(entry, key, name)
        self._attr_native_unit_of_measurement = unit
        self._attr_device_class = device_class
        if unit:
            self._attr_state_class = SensorStateClass.MEASUREMENT

    @property
    def native_value(self):
        """Return the reading with its native unit."""
        return self.reading


class BoilerDiagnostic(BoilerEntity, SensorEntity):
    """Expose a raw code or its Dutch explanation on the boiler device."""

    _attr_entity_category = EntityCategory.DIAGNOSTIC

    def __init__(self, entry, key, name, *, icon=None):
        self._show_description = icon is not None
        unique_key = f"{key}_description" if self._show_description else key
        super().__init__(entry, unique_key, name)
        self._diagnostic_key = key
        self._attr_icon = icon
        self._attr_entity_registry_visible_default = self._show_description

    @property
    def _code(self):
        return self.coordinator.data.get(self._diagnostic_key)

    @property
    def _description(self):
        data = self.coordinator.data
        return describe_diagnostic(
            self._diagnostic_key, self._code, data.get("status_code"), data.get("blocking_code")
        )

    @property
    def native_value(self):
        return self._description if self._show_description else self._code

    @property
    def extra_state_attributes(self):
        if self._show_description:
            return {"code": self._code}
        return {"omschrijving": self._description}


class BoilerParameterReading(BoilerParameter, SensorEntity):
    """A read-only configuration value."""

    def __init__(self, entry, key):
        super().__init__(entry, key)
        self._attr_native_unit_of_measurement = self.parameter.unit

    @property
    def native_value(self):
        return self.parameter.display(self.raw_parameter)


class BoilerParameterLevel(BoilerEntity, SensorEntity):
    """Expose the selected level to dashboard conditions."""

    @property
    def native_value(self):
        return self.coordinator.parameter_level

    @property
    def extra_state_attributes(self):
        return {"niveau": LEVELS[self.native_value - 1]}

RAW_NAMES = {47: 'Afvlakking aanvoertemperatuur', 59: 'Temperatuurgradiënt warmwaterinlaat', 60: 'Offset temperatuurverschil pomp', 61: 'Correctie regeltemperatuur', 108: 'Voorventilatietijd', 109: 'Naventilatietijd', 110: 'Maximale aanvoertemperatuur', 111: 'Ventilatorpulsen per omwenteling', 112: 'P-factor ventilator', 113: 'I-factor ventilator', 114: 'P-factor cv', 115: 'I-factor cv', 116: 'P-factor cv boven setpunt', 117: 'I-factor cv boven setpunt', 118: 'P-factor tapwater', 119: 'I-factor tapwater', 120: 'I-factor cv-pomp', 121: 'I-factor tapwaterpomp', 122: 'Theoretisch toerental bij 0 kW', 123: 'Theoretisch vermogen bij 10.000 tpm', 124: 'Displayverlichting rood', 125: 'Displayverlichting blauw', 126: 'Displayverlichting groen'}

P5_UNITS = {47: 's', 59: '°C/s', 60: '°C', 61: '°C', 108: 's', 109: 's', 110: '°C'}

class ExtraReading(BoilerEntity, SensorEntity):
    """Report unclassified bytes without assigning an invented unit."""
    def __init__(self,entry,index):
        super().__init__(entry,f"raw_p{index}",f"P{index} · {RAW_NAMES[index]} (ruw)")
        self.index=index
    @property
    def extra_state_attributes(self):
        raw = self.native_value
        attrs = {}
        if raw is not None and self.index in P5_UNITS:
            value = (raw - 256 if raw >= 128 else raw) / 10 if self.index == 61 else raw / 100 if self.index == 59 else raw
            attrs = {"meetwaarde": value, "eenheid": P5_UNITS[self.index]}
        return {**attrs, "parameter": f"P{self.index}", "niveau": "Fabriek" if self.index>=108 else "Installateur" if self.index==47 else "Specialist",
                "alleen_uitlezen": True}
    @property
    def native_value(self):
        page=self.coordinator.parameter_page if self.index<=64 else self.coordinator.extended_parameter_page
        return None if page is None else page[(self.index-1)%64]

from .protocol import SERVICE_KEYS

class CalentaServiceSensor(BoilerEntity,SensorEntity):
    """Controller totals and event memory, independent of live faults."""
    _attr_entity_category=EntityCategory.DIAGNOSTIC

    def __init__(self,entry,key,name):
        super().__init__(entry,key,name)
        if key in SERVICE_KEYS[:11]:
            self._attr_state_class=SensorStateClass.TOTAL_INCREASING
            if key.endswith("_hours"):
                self._attr_native_unit_of_measurement="h"
                self._attr_device_class=SensorDeviceClass.DURATION
                self._attr_icon="mdi:timer-outline"
            else:
                self._attr_icon="mdi:counter"
        else:
            self._attr_icon="mdi:identifier" if key=="pcu_profile" else "mdi:history"

    @property
    def available(self):
        return super().available and self.reading is not None

    @property
    def native_value(self):
        return self.reading

    @property
    def extra_state_attributes(self):
        return self.coordinator.data.get(self._key+"_attrs")
