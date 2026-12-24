"""Run the actual entity subscription code with stdlib test doubles."""
import asyncio
import json
from pathlib import Path
from types import SimpleNamespace
import zipfile

root = Path(__file__).resolve().parents[1]
source = (root / "custom_components/remeha_gateway/opentherm.py").read_text()

class Sensor:
    hass = None

class Binary(Sensor):
    pass

async def run():
    callbacks, entities, unload, timers = {}, [], [], {}
    async def subscribe(hass, topic, fn, qos):
        callbacks[topic] = fn
        return lambda: callbacks.pop(topic)

    def later(hass, seconds, fn):
        timers[seconds] = fn
        return lambda: None

    ns = dict(json=json, mqtt=SimpleNamespace(async_subscribe=subscribe),
              SensorEntity=Sensor, BinarySensorEntity=Binary, DOMAIN="remeha_gateway",
              DeviceInfo=dict, EntityCategory=SimpleNamespace(DIAGNOSTIC="diagnostic"),
              callback=lambda f:f, async_call_later=later)
    exec(source[source.index("FLAGS="):],ns)
    entry = SimpleNamespace(entry_id="fixture", async_on_unload=unload.append,
        runtime_data=SimpleNamespace(parameter_port=SimpleNamespace(topic="tele/demo/")))
    for platform in ("sensor","binary_sensor"):
        callbacks.clear()
        entities.clear()
        await ns["subscribe"](None,entry,entities.extend,platform)
        def feed(payload, suffix="SENSOR", retain=False):
            topic="tele/demo/"+suffix
            callbacks[topic](SimpleNamespace(topic=topic,payload=json.dumps(payload),retain=retain))
        ready={"OPENTHERM":{"conn":"READY","TB":38.2,"SLAVE":{"FL":0}}}
        feed({"Time":"now"})
        feed(ready,retain=True)
        feed({"DEMAND":50,"CH_ENABLE":1},"OTCONTROL")
        assert not entities
        feed(ready)
        feed(ready)
        assert len(entities)==2 and all(e._attr_available for e in entities)
        feed({"DEMAND":50,"CH_ENABLE":1},"OTCONTROL")
        assert len(entities)==3
        timers[65](None)
        assert not entities[-1]._attr_available
        feed({"OPENTHERM":{"conn":"ERROR"}})
        assert sum(e._attr_available for e in entities)==1
        timers[95](None)
        assert not any(e._attr_available for e in entities)
        feed(ready)
        assert sum(e._attr_available for e in entities)==2
        while unload: unload.pop()()
        assert not callbacks
    with zipfile.ZipFile(root/"dist/Remeha.tapp") as app:
        for name in ("hardware.html","autoexec.be","home.html","monitor.html","settings.html"):
            assert app.read(name)==(root/"tasmota"/name).read_bytes()
    print("Recom-only, OT discovery, retention, expiry, recovery and package OK")

if __name__=="__main__":
    asyncio.run(run())
