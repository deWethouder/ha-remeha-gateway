"""Home Assistant setup for Calenta via Tasmota MQTT."""

import asyncio
from datetime import timedelta
import logging


from homeassistant.config_entries import ConfigEntry
from homeassistant.const import Platform
from homeassistant.core import HomeAssistant
from homeassistant.helpers import entity_registry as er
from homeassistant.helpers.entity import EntityCategory
from homeassistant.helpers.storage import Store
from homeassistant.helpers.update_coordinator import DataUpdateCoordinator, UpdateFailed

from .dashboard import async_register_dashboard
from .parameter_catalog import LEVELS, PARAMETERS, PARAMETER_LEVEL, SPECIALIST, parameter_level
from .parameters import WriteError, validate_changes
from .protocol import ProtocolError
from .mqtt_calenta import Gateway

DOMAIN = "remeha_gateway"
PLATFORMS = (Platform.SENSOR, Platform.BINARY_SENSOR, Platform.NUMBER, Platform.SELECT)
CONTROL_ENABLED = "enable_parameter_writes"
POLL_ERRORS = (OSError, TimeoutError, asyncio.IncompleteReadError, ProtocolError)
LOGGER = logging.getLogger(__name__)


async def async_setup(hass: HomeAssistant, config: dict) -> bool:
    """Make the optional dashboard available in the dashboard picker."""
    await async_register_dashboard(hass)
    return True


class BoilerCoordinator(DataUpdateCoordinator):
    """Share a single boiler poll across all entities."""

    async def _async_setup(self):
        self.serial_lock = asyncio.Lock()
        self.unloading = False
        entry = self.config_entry
        cfg=dict(entry.data)
        self.generic=entry.data["profile"] if not (entry.data["profile"]=="10-5" and entry.data["device_id"][2:6]=="1901") else None
        self.tasmota = True
        self.parameter_port = Gateway(self,cfg)
        await self.parameter_port.start()
        self.journal = Store(self.hass, 1, f"{DOMAIN}.{entry.entry_id}.transaction", private=True)
        self.write_uncertain = bool(await self.journal.async_load())
        self.parameter_page = None
        self.extended_parameter_page = None

    async def _async_update_data(self):
        try:
            async with self.serial_lock:
                return await self.parameter_port.current()
        except POLL_ERRORS as err:
            raise UpdateFailed(f"Calenta status read failed: {err}") from err

    @property
    def control_enabled(self):
        return (
            bool(self.config_entry.options.get(CONTROL_ENABLED)) and bool(self.config_entry.data.get("key"))
            and not self.write_uncertain
            and not self.unloading
        )

    def can_change(self, key):
        if self.generic:
            from .ddr import MAPS
            return self.control_enabled and key in MAPS[self.generic]
        return self.control_enabled and PARAMETERS[key].write and (not self.tasmota or key in {f"P{i}" for i in range(1,9)})

    @property
    def parameter_level(self):
        return parameter_level(self.config_entry.options)

    async def write_parameters(self, changes, expected):
        if self.tasmota and (len(changes)!=1 or not all(self.can_change(k) for k in changes)):
            raise ValueError("Kies één toegestane gebruikersinstelling.")
        from .ddr import validate
        if self.generic:validate(self.generic,changes)
        else:validate_changes(changes,self.parameter_level)
        if not isinstance(expected, dict) or any(type(expected.get(key)) is not int for key in changes):
            raise ValueError("Provide the old value of each changed parameter")
        async with self.serial_lock:
            level = self.parameter_level
            page = validate(self.generic,changes) if self.generic else validate_changes(changes, level)
            if not self.control_enabled:
                raise WriteError("Parameter writes are disabled")
            await self.journal.async_save({"in_progress": True})
            self.write_uncertain = True
            try:
                updated_page = await self.parameter_port.change(changes, expected, level)
            except POLL_ERRORS as error:
                if not isinstance(error, WriteError) or not error.uncertain:
                    await self.journal.async_remove()
                    self.write_uncertain = False
                raise
            else:
                await self.journal.async_remove()
                self.write_uncertain = False
                if page:
                    self.extended_parameter_page = updated_page
                else:
                    self.parameter_page = updated_page
                self.async_update_listeners()
                return updated_page


async def async_setup_entry(hass: HomeAssistant, entry: ConfigEntry) -> bool:
    """Connect and add the sensor platforms."""
    if "installer_draft" in entry.options or "installer_profile" in entry.options:
        hass.config_entries.async_update_entry(entry,options={k:v for k,v in entry.options.items() if k not in ("installer_draft","installer_profile")})
    coordinator = BoilerCoordinator(
        hass,
        LOGGER,
        config_entry=entry,
        name=DOMAIN,
        update_interval=timedelta(seconds=10),
        always_update=True,
    )
    await coordinator.async_config_entry_first_refresh()
    registry=er.async_get(hass)
    entry.runtime_data = coordinator
    # Keep retired entity IDs and user preferences. Restore only our own entries.
    if coordinator.generic:
        from .ddr import entities
        enabled={(domain,entity.unique_id) for domain in ("sensor","number","select","binary_sensor")
                 for entity in entities(entry,domain)}
    for item in er.async_entries_for_config_entry(registry,entry.entry_id):
        if coordinator.generic:
            if item.unique_id.startswith(entry.entry_id+"_ot_"):continue
            if item.unique_id.startswith(entry.entry_id+"_analysis_") or item.unique_id==entry.entry_id+"_gateway_online":continue
            if item.domain not in ("number","select","sensor","binary_sensor"):continue
            show=(item.domain,item.unique_id) in enabled
        else:
            key=item.unique_id.removeprefix(entry.entry_id+"_")
            if key not in PARAMETERS:continue
            editable=coordinator.can_change(key)
            if item.domain in ("number","select"):
                show=editable and PARAMETERS[key].level<=coordinator.parameter_level
            elif item.domain=="sensor":
                show=not editable and PARAMETERS[key].level<=coordinator.parameter_level
            else:continue
        if not show and item.domain in ("number","select") and item.device_id is not None and item.disabled_by in (None, er.RegistryEntryDisabler.INTEGRATION):
            registry.async_update_entity(item.entity_id,device_id=None,disabled_by=er.RegistryEntryDisabler.INTEGRATION)
        elif not show and item.disabled_by is None:
            registry.async_update_entity(item.entity_id,disabled_by=er.RegistryEntryDisabler.INTEGRATION)
        elif show and item.disabled_by==er.RegistryEntryDisabler.INTEGRATION:
            registry.async_update_entity(item.entity_id,disabled_by=None)
    await hass.config_entries.async_forward_entry_setups(entry, PLATFORMS)
    return True


async def async_unload_entry(hass: HomeAssistant, entry: ConfigEntry) -> bool:
    """Finish an in-flight transaction before reloading the options."""
    coordinator = entry.runtime_data
    async with coordinator.serial_lock:
        coordinator.unloading = True
    unloaded = await hass.config_entries.async_unload_platforms(entry, PLATFORMS)
    if not unloaded:
        coordinator.unloading = False
    return unloaded
