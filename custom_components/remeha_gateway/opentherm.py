"""Optional Tasmota OpenTherm telemetry. No writes or polling."""
import json
from homeassistant.components import mqtt
from homeassistant.components.sensor import SensorEntity
from homeassistant.components.binary_sensor import BinarySensorEntity
from homeassistant.core import callback
from homeassistant.helpers.device_registry import DeviceInfo
from homeassistant.helpers.entity import EntityCategory
from homeassistant.helpers.event import async_call_later
from . import DOMAIN

FLAGS={'SLAVE.FAULT':'Storing','SLAVE.CH':'CV actief','SLAVE.DHW':'Tapwater actief',
 'SLAVE.FL':'Vlam','SLAVE.COOL':'Koeling','SLAVE.CH2':'Tweede CV-circuit',
 'SLAVE.DIAG':'Diagnose nodig','BTMP.FAULT':'Afwijking CV-setpoint',
 'BTMP2.FAULT':'Afwijking tweede CV-setpoint','LINK':'Verbinding','CH_ENABLE':'CV vrijgegeven'}
FIELDS={'conn':'Busstatus','settings':'Instellingsbits','SLAVE.RAW':'Statuswoord',
 'ASFF.FC':'Storingsbits','ASFF.OFC':'OEM-storingscode','OEMD':'OEM-diagnosecode',
 'OT10.lo':'Parameterinformatie laag','OT10.hi':'Parameterinformatie hoog',
 'OT12.lo':'Storingshistorie laag','OT12.hi':'Storingshistorie hoog',
 'OT116':'Branderstarts ruwe teller','OT117':'Pompstarts ruwe teller'}
UNITS={}
for unit,fields in {
 '°C':{'BTMP.REQ':'CV gevraagd','BTMP.ACT':'CV bevestigd','BTMP2.REQ':'CV 2 gevraagd',
 'BTMP2.ACT':'CV 2 bevestigd','HWTMP.REQ':'Tapwater gevraagd','HWTMP.ACT':'Tapwater bevestigd',
 'TB':'Aanvoer','TDHW':'Tapwatertemperatuur','TRET':'Retour','DHWS':'Tapwaterinstelling',
 'TMAX':'Maximum CV','TB2':'Aanvoer tweede circuit','TOUT':'Buitentemperatuur','OT33':'Rookgastemperatuur'},
 '%':{'FLM':'Relatieve modulatie','OT14':'Modulatiegrens','OT15.lo':'Minimum modulatie',
 'HCE':'HCE80 signaal','FLOOR':'Vloervraag','RAD':'Radiatorvraag','DEMAND':'Warmtevraag'},
 'kW':{'OT15.hi':'Maximaal vermogen gemeld'},'bar':{'OT18':'Waterdruk'},
 'L/min':{'OT19':'Tapwaterdebiet'},'h':{'OT120':'Branderuren','OT121':'Pompuren'}
}.items():
    FIELDS.update(fields)
    UNITS.update(dict.fromkeys(fields,unit))
CONTROL={'HCE','FLOOR','RAD','DEMAND','CH_ENABLE'}

class Reading:
    _attr_has_entity_name=True
    _attr_should_poll=False
    def __init__(self,entry,key,name):
        self._attr_device_info=DeviceInfo(identifiers={(DOMAIN,entry.entry_id)})
        self._attr_unique_id=entry.entry_id+'_ot_'+key.lower().replace('.','_')
        self._attr_name='OpenTherm '+name
        self._attr_entity_category=EntityCategory.DIAGNOSTIC
        if key in UNITS:
            self._attr_native_unit_of_measurement=UNITS[key]
            self._attr_device_class={'°C':'temperature','bar':'pressure','kW':'power','h':'duration','L/min':'volume_flow_rate'}.get(UNITS[key])
            if UNITS[key]!='h':self._attr_state_class='measurement'
    def update_value(self,v):
        self._attr_available=v is not None
        if isinstance(self,BinarySensorEntity):self._attr_is_on=bool(v) if v is not None else None
        else:self._attr_native_value=v
        if self.hass and self.entity_id:self.async_write_ha_state()

class Metric(Reading,SensorEntity):pass
class Flag(Reading,BinarySensorEntity):pass

def decode(data):
    ot=data.get('OPENTHERM') if isinstance(data,dict) else None
    if not isinstance(ot,dict) or not isinstance(ot.get('conn'),str):return {}
    good=ot['conn'] in ('BUSY','READY')
    out={'LINK':good,'conn':ot['conn']}
    if good:
        for key,val in ot.items():
            if isinstance(val,dict):out.update({key+'.'+k:v for k,v in val.items()})
            else:out[key]=val
    return out

async def subscribe(hass,entry,add,platform):
    topic=entry.runtime_data.parameter_port.topic
    names,cls=(FLAGS,Flag) if platform=='binary_sensor' else (FIELDS,Metric)
    entities={}
    timers={}
    @callback
    def expire(group):
        timers.pop(group,None)
        for k,e in entities.items():
            if (k in CONTROL)==group:e.update_value(None)
    @callback
    def stop():
        for cancel in timers.values():cancel()
        timers.clear()
    entry.async_on_unload(stop)
    @callback
    def receive(msg):
        if msg.retain:return
        group=msg.topic==topic+'OTCONTROL'
        try:data=json.loads(msg.payload)
        except (ValueError,TypeError):return
        if not group:data=decode(data)
        if not isinstance(data,dict) or not data:return
        if group and not entities.get('LINK' if cls is Flag else 'conn'):return
        new=[]
        for k,name in names.items():
            if (k in CONTROL)!=group:continue
            val=data.get(k)
            if k!='conn' and type(val) not in (int,float,bool):val=None
            if k not in entities:
                if val is None:continue
                entities[k]=cls(entry,k,name)
                new.append(entities[k])
            entities[k].update_value(val)
        if new:add(new)
        if group in timers:timers[group]()
        @callback
        def timeout(_):expire(group)
        timers[group]=async_call_later(hass,95 if not group else 65,timeout)
    for suffix in ('SENSOR','OTCONTROL'):
        entry.async_on_unload(await mqtt.async_subscribe(hass,topic+suffix,receive,qos=0))
