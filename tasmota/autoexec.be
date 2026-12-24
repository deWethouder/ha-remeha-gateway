import json
import crypto
import path
import mqtt
import webserver
import crc
class CalentaGuard
  var name, locked, reason, seq, last, pending
  def init(root)
    self.name=root+"pending"
    self.seq=0
    self.locked=true
    self.pending=false
    self.reason="journal_io"
    try
      if path.exists(self.name)
        self.reason="interrupted"
        self.last=self.readback()
      else
        self.locked=false
        self.reason=nil
      end
    except .. as e,msg
      self.reason="journal_corrupt"
    end
  end
  def digest(text)
    return str(crc.crc32(0,bytes().fromstring(text)))
  end
  def readback()
    var file=open(self.name,"r")
    var line=file.read(2048)
    file.close()
    var pair=json.load(line)
    assert(isinstance(pair,list) && size(pair)==2)
    assert(self.digest(pair[0])==pair[1])
    var record=json.load(pair[0])
    assert(record["phase"]=="started")
    return record
  end
  def event(job,phase,session,hex,block)
    if self.locked && !self.pending return false end
    self.locked=true
    self.reason="journal_io"
    self.seq+=1
    var e={"client":job["client"],"id":job["id"],"op":job["op"],"phase":phase,
      "session":session,"block":block,"seq":self.seq,"utc":tasmota.rtc()["utc"],"written":false}
    if job["op"]=="change"
      e["item"]=job["item"]
      e["value"]=job["value"]
      e["before"]=job["before"]
      e["target"]=job["target"]
      if phase=="applied"
        assert(hex==job["target"])
        e["written"]=true
      end
    end
    if hex!=nil
      e["crc1"]=hex[124..127]
      e["crc2"]=hex[252..255]
    end
    try
      if phase=="started"
        assert(!self.pending && !path.exists(self.name))
        var body=json.dump(e)
        var file=open(self.name,"w")
        file.write(json.dump([body,self.digest(body)]))
        file.close()
        var saved=self.readback()
        for key:e.keys() assert(saved[key]==e[key]) end
        self.pending=true
        self.reason="started"
      else
        assert(self.pending)
        self.pending=false
        var start=self.readback()
        for key:["session","client","id","op"]
          assert(start[key]==e[key])
        end
        if job["op"]=="change"
          assert(start["before"]==job["before"] && start["target"]==job["target"])
        end
        if (phase=="expired" && job["op"]=="change" && hex==start["before"]) || (phase=="applied" && job["op"]=="change" && hex==start["target"]) || (phase=="verified" && job["op"]=="verify" && hex!=nil) || (phase=="status" && job["op"]=="status")
          path.remove(self.name)
          assert(!path.exists(self.name))
          self.locked=false
          self.reason=nil
        else
          self.reason=phase
        end
      end
      self.last=e
      return true
    except .. as err,msg
      self.pending=false
      print("Calenta guard",err,msg)
      return false
    end
  end
end
import gpio
class RecomPins
  var rx,tx,choices,ot,otrx,ottx,reason,filename,nonce,arch
  def detect()
    self.ot=false
    self.otrx=nil
    self.ottx=nil
    if gpio.pin_used(166) self.otrx=gpio.pin(166) end
    if gpio.pin_used(167) self.ottx=gpio.pin(167) end
    if self.otrx!=nil && self.ottx!=nil && self.otrx!=self.ottx
      try
        var info=tasmota.cmd("ot_ch",true)
        self.ot=isinstance(info,map) && info.contains("ot_ch")
      except ..
        self.ot=false
      end
    end
  end
  def valid(a,b)
    return type(a)=="int" && type(b)=="int" && a!=b && self.choices.find(a)!=nil && self.choices.find(b)!=nil && gpio.get_pin_type(a)==0 && gpio.get_pin_type(b)==0
  end
  def readfile(name)
    var f=open(name,"r")
    var raw=f.read(129)
    f.close()
    assert(size(raw)<=128)
    var data=json.load(raw)
    assert(isinstance(data,map) && data["arch"]==self.arch && self.valid(data["rx"],data["tx"]))
    return data
  end
  def init(name)
    self.filename=name
    self.arch=tasmota.arch()
    self.choices=[]
    self.detect()
    var candidates=[]
    if self.arch=="esp32s3"
      candidates=[1,2,4,5,6,7,8,9,10,11,12,14,15,16,17,18,21,38,39,40,41,42,47]
      self.rx=39 self.tx=38
    elif self.arch=="esp32"
      candidates=[4,13,14,16,17,18,19,21,22,23,25,26,27,32,33]
      self.rx=16 self.tx=17
    else
      self.reason="Niet ondersteund ESP-type"
      return
    end
    for p:candidates
      if gpio.get_pin_type(p)==0 && p!=self.otrx && p!=self.ottx self.choices.push(p) end
    end
    if path.exists(name)
      try
        var cfg=self.readfile(name)
        self.rx=cfg["rx"] self.tx=cfg["tx"]
      except ..
        self.reason="Controleer de opgeslagen GPIO-keuze"
      end
    end
    if !self.valid(self.rx,self.tx) self.reason="GPIO bezet of ongeldig" end
  end
  def save(a,b)
    if !self.valid(a,b) return false end
    var tmp=self.filename+".tmp"
    var f=open(tmp,"w")
    f.write(json.dump({"arch":self.arch,"rx":a,"tx":b}))
    f.close()
    var v=self.readfile(tmp)
    assert(v["rx"]==a && v["tx"]==b)
    path.rename(tmp,self.filename)
    var check=self.readfile(self.filename)
    return check["rx"]==a && check["tx"]==b
  end
end


class Calenta
  var pins
  def hardware()
    if !webserver.check_privileged_access() return end
    var file=open("/Remeha.tapp#hardware.html","r")
    webserver.content_open(200,"text/html")
    while true
      var chunk=file.read(768)
      if size(chunk)==0 break end
      webserver.content_send(chunk)
    end
    file.close()
    webserver.content_close()
  end
  def hw_state()
    if !webserver.check_privileged_access() return end
    var p=self.pins
    p.detect()
    if p.nonce==nil p.nonce=crypto.random(16).tohex() end
    var saved=nil
    try
      if path.exists(p.filename) saved=p.readfile(p.filename) end
    except .. end
    var live=self.known && self.last_ok!=nil && self.age(self.last_ok)>=0 && self.age(self.last_ok)<5 && self.fault==nil
    self.response({"arch":p.arch,"rx":p.rx,"tx":p.tx,"saved":saved,"choices":p.choices,"ot":p.ot,"otrx":p.otrx,"ottx":p.ottx,"error":p.reason,"online":live,"model":self.model,"token":p.nonce})
  end
  def hw_save()
    if !webserver.check_privileged_access() return end
    var p=self.pins
    var ok=false
    try
      if p.nonce!=nil && webserver.arg("token")==p.nonce && self.active==nil && size(self.queue)==0 && !self.halted && self.stage==nil
        var a=webserver.arg("rx")
        var b=webserver.arg("tx")
        if str(int(a))==a && str(int(b))==b
          ok=p.save(int(a),int(b))
          if ok p.nonce=nil end
        end
      end
    except .. as err,msg
      print("Recom config rejected",err)
    end
    self.response({"saved":ok})
  end

  var uart, pending, rx, deadline, next_poll, next_pages, block, image
  var status_hex, status, params, last_ok, last_params, errors, fault, last_publish, sent_params, saved, backup_error
  var queue, active, first, recent, session, limit
  var last_request, due, resume_block, reads, interval, sent_status, sent_hex, sent_token, pulse, sync_due, force_sync, packets, seq
  var authkey, ephemeral, localkey, lastlocal, webreply, ticket
  var abort_reason, service, journal, challenge, expires, stage, part, cmd, addr, uncertain, halted
  def init(root)
    if root==nil root="/ca-tx-" end
    self.journal=CalentaGuard(root)
    self.halted=self.journal.locked
    self.uncertain=self.halted
    self.service=false
    self.queue=[]
    self.recent=[]
    var curve=crypto.EC_P256()
    var secret=crypto.random(32)
    self.ephemeral=curve.public_key(secret).tohex()
    self.authkey=crypto.random(32)
    self.localkey=crypto.random(32)
    if path.exists("/remeha.pub")
      try
        var f=open("/remeha.pub","r")
        var k=f.read(130)
        f.close()
        if size(k)==130 && k[0..1]=="04"
          var shared=curve.shared_key(secret,bytes(k))
          if size(shared)==32 self.localkey=shared end
        end
      except .. as err,msg
        print("Remeha: MQTT read only")
      end
    end
    assert(size(self.authkey)==32)
    self.session=crypto.random(12).tohex()
    self.pending = false
    self.block = 0
    self.errors = 0
    self.reads=0
    self.seq=0
    self.packets=0
    self.force_sync=true
    self.fault = "waiting"
    self.rx = bytes()
    self.image = bytes()
    self.next_poll = tasmota.millis(3000)
    self.next_pages = tasmota.millis(10500)
  end
  def notify(job, phase)
    var event = {"session":self.session,"client":job["client"],"id":job["id"],
      "op":job["op"],"state":phase,"written":false,"ms":tasmota.millis()}
    if job["op"]=="change" || job["op"]=="preview"
      event["item"]=job.find("item")
      event["value"]=job.find("value")
      event["written"]=self.uncertain ? nil : phase=="applied"
      event["uncertain"]=self.uncertain
    end
    if job.contains("proof")
      event["sig"]=self.mac(job["proof"]+"|"+phase,job["client"])
    end
    if phase=="verified"
      event["crc"] = [self.saved[124..127],self.saved[252..255]]
      event["reads"] = 2
    end
    if phase=="status" event["data"]=self.status end
    event["seq"]=self.journal.seq
    event["block"]=self.block
    event["blocked"]=self.journal.locked && self.active==nil
    if job["client"]=="local"
      self.webreply=event
      if phase!="invalid" self.lastlocal=event end
      return
    end
    if mqtt.connected()
      try
        mqtt.publish("tele/"+self.scan_topic+"/result",json.dump(event),false)
      except .. as e,msg
        print("Calenta notification",e,msg)
      end
    end
  end
  def finish(phase)
    if self.active==nil return end
    var job=self.active
    if !self.journal.event(job,phase,self.session,self.saved,self.block)
      phase="journal_io"
    end
    if job["op"]=="change"
      self.stage=nil
      if self.journal.locked self.halted=true end
    end
    self.active=nil
    self.first=nil
    self.recent.push({"id":job["id"],"client":job["client"]})
    if size(self.recent)>16 self.recent.remove(0) end
    self.notify(job,phase)
    if self.journal.locked self.cancel_all() end
  end
  def cancel_all()
    while size(self.queue)>0
      var cancelled=self.queue[0]
      self.queue.remove(0)
      self.notify(cancelled,"cancelled")
    end
  end
  def position(item)
    if type(item)!="string" return nil end
    for i : 1..62
      if item=="P"+str(i) return i-1 end
    end
    return nil
  end
  def allowed(item,v)
    if !self.known return false end
    if type(v)!="int" || type(item)!="string" return false end
    var bounds=self.permits
    var pair=bounds.find(item)
    return pair!=nil && v>=pair[0] && v<=pair[1]
  end
  def readyFlag()
    return self.known && size(self.permits)>0 && !self.halted && !self.journal.locked && self.challenge!=nil && !tasmota.time_reached(self.expires)
  end
  def ready()
    return !self.halted && self.active==nil && size(self.queue)==0 && !self.journal.locked && self.saved!=nil && self.backup_error==nil && self.snapshot()["raw"]!=nil
  end
  def mac(msg,client)
    var h=crypto.HMAC_SHA256(client=="web" ? self.authkey : self.localkey)
    h.update(bytes().fromstring(msg))
    return h.out().tohex()
  end
  def rotate()
    self.ticket=crypto.random(16).tohex()
    self.challenge=crypto.random(10).tohex()
    self.expires=tasmota.millis(60000)
  end
  def enqueue(payload,local_request)
    if !self.known return end
    if type(payload)!="string" || size(payload)>300 return end
    var data=json.load(payload)
    if !isinstance(data,map) return end
    var client=data.find("client")
    if (client=="local")!=bool(local_request) return end
    var id=data.find("id")
    var op=data.find("op")
    if type(client)!="string" || size(client)<1 || size(client)>32 || type(id)!="int" || id<1 return end
    if type(op)!="string" || size(op)>16 return end
    var job={"client":client,"id":id,"op":op,"expires":tasmota.millis(45000)}
    if data.find("session")!=self.session self.notify(job,"expired_session") return end
    if op!="preview" && op!="change" && op!="status" && op!="verify" return end
    if local_request && op!="preview" && op!="change" return end
    if op=="change" || op=="preview"
      var item=data.find("item")
      var v=data.find("value")
      if size(data)!=8 || !self.allowed(item,v) self.notify(job,"invalid") return end
      var pos=self.position(item)
      if pos==nil self.notify(job,"invalid") return end
      job["item"]=item
      job["value"]=v
      if !self.ready() self.notify(job,"unavailable") return end
      if data.find("revision")!=self.saved[124..127]+self.saved[252..255] self.notify(job,"stale") return end
      if (client!="web" && client!="ha" && client!="local") || self.challenge==nil || tasmota.time_reached(self.expires)
        self.notify(job,"expired")
        return
      end
      if local_request
        if self.ticket==nil || data.find("sig")!=self.ticket
          self.notify(job,"expired")
          return
        end
        self.ticket=crypto.random(16).tohex()
      else
        var basis=(client=="web" ? "" : client+"|")+self.session+"|"+self.challenge+"|"+str(id)+"|"+op+"|"+item+"|"+str(v)+"|"+self.saved
        if data.find("sig")!=self.mac(basis,client)
          self.notify(job,"denied")
          return
        end
        job["proof"]=data["sig"]
      end
      if op=="preview" self.notify(job,"preview") return end
      if self.params[item]==v self.notify(job,"unchanged") return end
      self.challenge=nil
      var page=bytes(self.saved[0..123])
      page[pos]=v
      page.add(self.crc(page),2)
      job["before"]=self.saved
      job["target"]=page.tohex()+self.saved[128..255]
      job["expires"]=tasmota.millis(25000)
    elif op!="verify" && op!="status"
      self.notify(job,"unsupported")
      return
    end
    if self.journal.locked && self.active==nil self.notify(job,"blocked") return end
    for group : [self.queue,self.recent,[self.active]]
      for item : group
        if item!=nil && item["client"]==client && item["id"]==id
          self.notify(job,"duplicate")
          return
        end
      end
    end
    if size(self.queue)>=4 self.notify(job,"busy") return end
    if size(self.queue)==0 && self.active==nil && self.block==0 && !self.pending && self.fault==nil
      self.next_poll=tasmota.millis(250)
    end
    self.queue.push(job)
    self.notify(job,"queued")
  end
  def dispatch()
    if self.active!=nil || self.block!=0 || size(self.queue)==0 return end
    if self.journal.locked
      self.cancel_all()
      return
    end
    var job=self.queue[0]
    self.queue.remove(0)
    if tasmota.time_reached(job["expires"])
      self.notify(job,"expired")
      return
    end
    if job["op"]=="change" && (self.saved!=job["before"] || self.backup_error!=nil || self.snapshot()["raw"]==nil)
      self.notify(job,"stale")
      return
    end
    if !self.journal.event(job,"started",self.session,self.saved,self.block)
      self.notify(job,"journal_io")
      self.cancel_all()
      return
    end
    self.active=job
    self.limit=tasmota.millis(12000)
    if job["op"]=="change"
      self.limit=tasmota.millis(45000)
      self.stage="before1"
      self.block=16
      self.image=bytes()
    end
    self.notify(job,"started")
  end
  def crc(data)
    var c = 65535
    for idx : 0..size(data)-1
      c = c ^ data[idx]
      for bit : 1..8
        if c & 1
          c = (c >> 1) ^ 0xA001
        else
          c = c >> 1
        end
      end
    end
    return c
  end
  def control()
    return self.stage=="enter" || self.stage=="write" || self.stage=="exit"
  end
  def command_frame()
    var body=bytes("FE000508")
    self.addr=12
    self.cmd=self.stage=="enter" ? 8 : 31
    if self.stage=="enter" self.service=true end
    if self.stage=="write"
      self.cmd=17
      self.addr=20+self.part
      body[3]=24
    end
    body.add(self.cmd)
    body.add(self.addr)
    if self.stage=="write"
      var off=32*self.part
      body+=bytes(self.active["target"][off..off+31])
      self.uncertain=true
    end
    var frame=bytes("02")+body
    frame.add(self.crc(body),2)
    frame.add(3)
    return frame
  end
  def ack()
    if self.stage=="enter"
      self.stage="write"
      self.part=0
    elif self.stage=="write"
      self.part+=1
      if self.part==4 self.stage="after1" end
    else
      self.service=false
      if self.abort_reason!=nil
        var why=self.abort_reason
        self.abort_reason=nil
        self.fail(why)
        return
      end
      self.stage="final"
    end
    self.next_poll=tasmota.millis(250)
  end
  def compare_page()
    var baseline=self.stage=="before1" || self.stage=="before2"
    var expected=baseline ? self.active["before"] : self.active["target"]
    if self.image.tohex()!=expected self.fail("mismatch") return end
    if self.stage=="final"
      self.params=self.values(self.image)
      self.backup()
      if self.backup_error!=nil || self.saved!=expected self.fail("backup_error") return end
      self.uncertain=false
      self.last_params=tasmota.millis()
      self.next_pages=tasmota.millis(300000)
      self.block=0
      self.finish("applied")
    else
      if self.stage=="before2" && tasmota.time_reached(self.active["expires"]) self.fail("expired") return end
      self.stage={"before1":"before2","before2":"enter","after1":"after2","after2":"exit"}[self.stage]
      self.block=20
    end
    self.image=bytes()
    self.next_poll=tasmota.millis(200)
  end
  def request()
    if self.control() return self.command_frame() end
    if self.block == 0 return bytes("02FE010508020169AB03") end
    assert(self.block==16 || (self.block >= 20 && self.block <= 27))
    var body = bytes("FE00050810")
    body.add(self.block)
    var frame = bytes("02") + body
    frame.add(self.crc(body), 2)
    frame.add(3)
    return frame
  end
  def valid(data)
    if size(data) < 3 return false end
    return self.crc(data[0..-3]) == data.get(size(data)-2,2)
  end
  def temp(f,i)
    var v = f.geti(i,2)
    if v == -32768 || (i == 15 && v == -3200) return nil end
    return v / 100.0
  end
  def decode(f)
    var s = {
      "flow_temperature": self.temp(f,7), "return_temperature": self.temp(f,9),
      "dhw_inlet_temperature": self.temp(f,11), "outdoor_temperature": self.temp(f,13),
      "cylinder_temperature": self.temp(f,15), "boiler_temperature": self.temp(f,19),
      "room_temperature": self.temp(f,21), "ch_setpoint": self.temp(f,23),
      "dhw_setpoint": self.temp(f,25), "room_setpoint": self.temp(f,27),
      "fan_setpoint": f.get(29,2), "fan_speed": f.get(31,2),
      "ionisation_current": f[33]/10.0, "internal_setpoint": self.temp(f,34),
      "available_power": f[36], "pump_speed": f[37], "requested_power": (f[39]<=100 ? f[39] : nil),
      "modulating_demand": (f[43]&2)!=0,
      "ignition_active": (f[45]&4)!=0,
      "gas_valve_open": (f[45]&1)==0,
      "pump_running": (f[46]&1)!=0,
      "dhw_eco": (f[43]&16)==0,
      "modulating_controller": (f[43]&1)!=0,
      "frost_protection": (f[43]&8)!=0,
      "dhw_blocked": (f[43]&32)!=0,
      "legionella_cycle": (f[43]&64)!=0,
      "blocking_contact": (f[44]&1)==0,
      "release_contact": (f[44]&2)==0,
      "tap_contact": (f[44]&8)!=0,
      "gas_pressure_contact": (f[44]&32)!=0,
      "ch_enabled": (f[44]&64)!=0,
      "dhw_enabled": (f[44]&128)!=0,
      "external_diverter_contact": (f[45]&16)!=0,
      "external_gas_contact": (f[45]&64)!=0,
      "cylinder_pump_contact": (f[46]&2)!=0,
      "external_ch_pump": (f[46]&4)!=0,
      "status_contact": (f[46]&16)!=0,
      "ot_smart_power": (f[46]&128)!=0,
      "hru_contact": (f[57]&2)!=0,
      "burner_power": f[40],
      "ch_demand": bool(f[43]&4), "dhw_demand": bool(f[43]&128),
      "burner": f[47]==3 || f[47]==4, "flame_detected": bool(f[44]&4),
      "three_way_valve": (f[45]&8) ? "dhw" : "ch",
      "status_code": f[47], "lockout_code": f[48], "blocking_code": f[49],
      "substatus_code": f[50], "pressure": f[56]==255 ? nil : f[56]/10.0,
      "control_temperature": self.temp(f,58), "dhw_flow_rate": self.temp(f,60),
      "solar_temperature": self.temp(f,63)
    }
    if s["flow_temperature"] != nil && s["return_temperature"] != nil
      s["temperature_difference"] = s["flow_temperature"] - s["return_temperature"]
    end
    return s
  end
  def values(data)
    var result = {}
    if !self.home_unit for k:self.permits.keys() result[k]=data[self.position(k)] end return result end
    for i : 1..126
      if i <= 8 || (i >= 17 && i <= 23) || (i >= 25 && i <= 47) || (i >= 59 && i <= 62) || i >= 65
        result["P"+str(i)] = data[i-1]
      end
    end
    return result
  end
  def fail(reason)
    if self.aux!=nil self.aux_stop(reason) return end
    self.challenge=nil
    if self.service && self.stage!="exit" && self.active!=nil
      self.abort_reason=reason
      self.stage="exit"
      self.pending=false
      self.rx=bytes()
      self.image=bytes()
      self.next_poll=tasmota.millis(300)
      self.limit=tasmota.millis(3000)
      return
    end
    if self.service reason="exit_unconfirmed:"+reason end
    self.finish(reason)
    self.cancel_all()
    self.errors += 1
    if self.errors <= 3 || self.errors % 60 == 0
      print("Calenta read error", reason, self.block)
    end
    self.resume_block=nil
    self.fault = reason + " block=" + str(self.block)
    self.pending = false
    self.rx = bytes()
    self.image = bytes()
    self.block = 0
    self.next_pages = tasmota.millis(30000)
    self.next_poll = tasmota.millis(5000)
  end
  var aux_rev, aux, aux_due, aux_plan, aux_data, aux_last, aux_dirty, aux_reason, aux_event, aux_time
  def aux_next()
    if !self.home_unit return end
    var ev=self.status_hex[96..99]
    if self.aux_event!=ev
      if self.aux_event!=nil self.aux_due=tasmota.millis(8000) end
      self.aux_event=ev
    end
    if self.last_params==nil || self.backup_error!=nil || self.halted || self.stage!=nil || self.service || size(self.queue)>0 return end
    if self.aux_plan==nil
      if self.aux_due!=nil && !tasmota.time_reached(self.aux_due) return end
      self.aux_data={"b":[],"e":[]}
      self.aux_plan=[16,28,29]
      self.aux_due=tasmota.millis(900000)
    end
    if size(self.aux_plan)>0
      self.aux=self.aux_plan[0]
      self.aux_plan.remove(0)
      self.next_poll=tasmota.millis(100)
    end
  end
  def aux_stop(reason)
    self.aux_reason=reason
    self.aux=nil
    self.aux_data=nil
    self.aux_plan=nil
    self.pending=false
    self.rx=bytes()
    self.next_poll=self.due
    self.aux_due=tasmota.millis(900000)
  end
  def aux_receive(f)
    if size(f)<26 return end
    var i=self.aux
    if size(f)!=26 || f[0..5]!=bytes("0200FE061810") || f[6]!=i || f[25]!=3 || !self.valid(f[1..-2])
      self.aux_stop("frame "+str(i))
      return
    end
    self.pending=false
    self.rx=bytes()
    self.aux=nil
    self.next_poll=self.due
    var v=f[7..22]
    if i==16
      if v[0..7].tohex()!=self.device
        self.aux_stop("Toestel gewijzigd")
        self.halted=true
        return
      end
      self.aux_data["id"]=v[0..10].tohex()
      for j:0..1
        var n=v[8+j]
        if n>16 n=16 end
        var k=0
        while k<n
          self.aux_plan.push(32+16*j+k)
          k+=1
        end
      end
    elif i==28
      self.aux_data["counts"]=v.tohex()
    elif i==29
      self.aux_data["counts"]+=v[0..5].tohex()
    elif i>=32 && i<48
      self.aux_data["b"].push(v.tohex())
    elif i>=48 && i<64
      self.aux_data["e"].push(v.tohex())
    end
    if size(self.aux_plan)==0
      if self.aux_last==nil || self.aux_last["counts"]!=self.aux_data["counts"] || self.aux_last["id"]!=self.aux_data["id"] || json.dump(self.aux_last["b"])!=json.dump(self.aux_data["b"]) || json.dump(self.aux_last["e"])!=json.dump(self.aux_data["e"])
        self.aux_dirty=true
        self.aux_rev=tasmota.millis()
      end
      self.aux_last=self.aux_data
      self.aux_data=nil
      self.aux_plan=nil
      self.aux_reason=nil
      self.aux_time=tasmota.millis()
    end
  end
  def aux_info()
    return {"data":self.aux_last,"age":self.aux_time==nil ? nil : self.age(self.aux_time),"error":self.aux_reason}
  end
  def aux_web()
    if !webserver.check_privileged_access() return end
    if !self.known self.response(self.scan_health()) return end
    self.response(self.aux_info())
  end
  def consume(chunk)
    if !self.pending return end
    self.rx += chunk
    var f = self.rx
    if self.aux!=nil self.aux_receive(f) return end
    var n = self.block == 0 ? 74 : 26
    if self.control()
      if size(f)<10 return end
      self.pending=false
      self.rx=bytes()
      if size(f)!=10 || f[0..4]!=bytes("0200FE0608") || f[5]!=self.cmd || f[6]!=self.addr || f[9]!=3 || !self.valid(f[1..-2])
        self.fail("invalid_ack")
        return
      end
      self.ack()
      return
    end
    if size(f) < n return end
    self.pending = false
    self.rx = bytes()
    var header = bytes("0201FE06480201")
    if self.block != 0
      header = bytes("0200FE061810")
      header.add(self.block)
    end
    if size(f)!=n || f[0..6]!=header || f[n-1]!=3
      self.fail("frame")
      return
    end
    if !self.valid(f[1..-2])
      self.fail("crc")
      return
    end
    self.fault = nil
    if self.block==16
      if f[7..14].tohex()!=self.device self.fail("device_changed") self.halted=true return end
      self.block=20 self.next_poll=tasmota.millis(150) return
    end
    if self.block == 0
      self.status = self.home_unit ? self.decode(f) : {}
      self.status_hex = f.tohex()
      self.last_ok = tasmota.millis()
      if self.active!=nil && self.active["op"]=="status"
        self.finish("status")
      end
      if self.resume_block!=nil
        self.block=self.resume_block
        self.resume_block=nil
      elif self.active!=nil || tasmota.time_reached(self.next_pages)
        self.block = 20
        self.image = bytes()
      end
    else
      self.image += f[7..22]
      if self.block == 27
        if size(self.image)!=128 || !self.valid(self.image[0..63]) || !self.valid(self.image[64..127])
          self.fail("page_crc")
          return
        end
        if self.stage!=nil self.compare_page() return end
        if self.active!=nil
          if self.first==nil
            self.first=self.image.tohex()
            self.block=20
            self.image=bytes()
            self.next_poll=tasmota.millis(150)
            return
          end
          if self.first!=self.image.tohex()
            self.fail("mismatch")
            return
          end
        end
        self.params = self.values(self.image)
        self.backup()
        self.last_params = tasmota.millis()
        self.next_pages = tasmota.millis(300000)
        self.block = 0
        self.finish(self.backup_error==nil ? 'verified' : 'backup_error')
      else
        self.block += 1
      end
    end
    if self.block==0 && size(self.queue)==0
      self.next_poll=self.due
      if n==74 && self.active==nil self.aux_next() end
    else
      self.next_poll=tasmota.millis(150)
    end
  end
  def backup()
    var hex = self.image.tohex()
    if self.saved == hex && self.backup_error==nil return end
    try
      var name = "/calenta.hex"
      var previous = "/calenta-prev.hex"
      if path.exists(name)
        var file = open(name,"r")
        var old = file.read()
        file.close()
        if old == hex
          self.backup_error=nil
          self.saved = hex
          return
        end
        if size(old)==256 && self.valid(bytes(old)[0..63]) && self.valid(bytes(old)[64..127])
          var copy = open(previous,"w")
          copy.write(old)
          copy.close()
          var prev=open(previous,"r")
          var good=prev.read()==old
          prev.close()
          assert(good)
        end
      end
      var dst = open(name,"w")
      dst.write(hex)
      dst.close()
      var check = open(name,"r")
      var ok = check.read() == hex
      check.close()
      assert(ok)
      self.saved = hex
      self.backup_error = nil
    except .. as e,msg
      self.backup_error = str(e)+":"+str(msg)
    end
  end
  def age(stamp)
    if stamp == nil return nil end
    return (tasmota.millis()-stamp)/1000
  end
  def snapshot()
    if !self.known return self.scan_health() end
    var age = self.age(self.last_ok)
    var pa = self.age(self.last_params)
    var live = !self.halted && !self.uncertain && age != nil && age >= 0 && age < 15 && self.fault == nil
    return {"gateway_id":self.gateway_id,"gateway_source":self.gateway_source,"model":self.model,"family":self.family,"id":self.device,"status_reads":self.reads,"interval_ms":self.interval,"changed_messages":self.packets,"journal":self.journal.last,"blocked":self.journal.locked && self.active==nil,
      "block_reason":self.active==nil ? self.journal.reason : nil,
      "session":self.session,"waiting":size(self.queue),"active":self.active,"read_only":!self.readyFlag(),"rw":self.home_unit ? "P1-P8" : self.model,"uncertain":self.uncertain,"halted":self.halted,"service_unconfirmed":self.service || (self.halted && self.uncertain),"phase":self.stage,"online":live,"age_s":age,"parameters_age_s":pa,
      "backup_error":self.backup_error,"backup_ok":self.saved!=nil && self.backup_error==nil,
      "errors":self.errors,"error":self.fault,"mqtt":mqtt.connected(),
      "status":live ? self.status : nil,
      "raw":(live && pa!=nil && pa>=0 && pa<330) ? self.params : nil}
  end
  var known, permits, device, model, family, home_unit
  var scan_due, scan_timeout, scan_rx, scan_topic, scan_err
  var gateway_id, announce_due
  def announce()
    if !self.known || self.halted || self.last_ok==nil || self.age(self.last_ok)>10 || !mqtt.connected() return end
    if self.announce_due!=nil && !tasmota.time_reached(self.announce_due) return end
    if self.gateway_id==nil return end
    var msg={"schema":1,"topic":self.scan_topic,"gateway_id":self.gateway_id,"profile":str(bytes(self.device)[0])+"-"+str(bytes(self.device)[7])}
    mqtt.publish("tele/"+self.scan_topic+"/remeha_gateway",json.dump(msg),false)
    self.announce_due=tasmota.millis(60000)
  end
  var gateway_source
  def load_gateway_id(filename,mac)
    import string
    self.gateway_id=string.toupper(string.replace(mac,":",""))
    if size(self.gateway_id)!=12 self.gateway_id=nil end
    self.gateway_source="wifi"
    try
      if !path.exists(filename) return end
      var f=open(filename,"r")
      var raw=f.read(513)
      f.close()
      assert(size(raw)<=512)
      var cfg=json.load(raw)
      assert(isinstance(cfg,map))
      var gid=string.toupper(cfg["gateway_id"])
      assert(size(gid)==12 && gid!="000000000000" && gid!="FFFFFFFFFFFF")
      for i:0..11
        assert(string.find("0123456789ABCDEF",gid[i..i])>=0)
      end
      if cfg["topic"]!=self.scan_topic
        self.gateway_source="wifi_topic_mismatch"
        return
      end
      self.gateway_id=gid
      self.gateway_source="config"
    except .. as e,msg
      self.gateway_source="wifi_invalid_config"
      print("Remeha: invalid gateway config, using WiFi MAC")
    end
  end
  def scan_start()
    self.home_unit=false
    self.known=false
    self.scan_due=tasmota.millis(2500)
    self.scan_topic=tasmota.cmd("Topic").find("Topic","remeha")
    self.load_gateway_id("/remeha-gateway.json",tasmota.wifi().find("mac",""))
    self.scan_err="Wachten op identificatie"
  end
  def scan_health()
    return {"gateway_id":self.gateway_id,"gateway_source":self.gateway_source,"schema":1,"topic":self.scan_topic,"id":self.device,"online":false,"read_only":true,"error":self.scan_err}
  end
  def scan_reset(reason)
    self.scan_err=reason
    self.scan_rx=nil
    self.scan_due=tasmota.millis(10000)
  end
  def scan_read()
    if self.scan_rx==nil
      if !tasmota.time_reached(self.scan_due) return end
      if self.uart.available()>0 self.uart.read(256) end
      var body=bytes("FE0005081010")
      var q=bytes("02")+body
      q.add(self.crc(body),2)
      q.add(3)
      self.scan_rx=bytes()
      self.scan_timeout=tasmota.millis(1300)
      if self.uart.write(q)!=size(q) self.scan_reset("UART") end
      return
    end
    if tasmota.time_reached(self.scan_timeout) self.scan_reset("Geen geldig DDR-antwoord") return end
    if self.uart.available()==0 return end
    self.scan_rx+=self.uart.read(128)
    var f=self.scan_rx
    if size(f)<26 return end
    if size(f)!=26 || f[0..6]!=bytes("0200FE06181010") || f[25]!=3 || !self.valid(f[1..-2])
      self.scan_reset("Ongeldig DDR-frame")
      return
    end
    self.scan_rx=nil
    self.device=f[7..14].tohex()
    var catalog={"11-1":["cMix","Cmix_P1"],"11-2":["cMix","Cmix_P2"],"8-1":["Gas210 Eco Pro","PCU-01_P1"],"8-2":["Gas210 Eco Pro","PCU-01_P2"],"9-1":["Calenta","PCU-02_P1"],"9-2":["Calenta","PCU-02_P2"],"10-1":["Calenta","PCU-03_P1"],"10-3":["Calenta","PCU-03_P3"],"10-4":["Calenta","PCU-03_P4"],"10-5":["Calenta","PCU-03_P5"],"12-1":["Quinta Pro","PCU-04_P1"],"12-2":["Quinta Pro","PCU-04_P2"],"12-3":["Quinta Pro","PCU-04_P3"],"13-1":["Tzerra","PCU-05_P1"],"13-2":["Tzerra","PCU-05_P2"],"15-1":["Gas 310 Eco Pro","PCU-06_P1"],"192-1":["Calora Tower","PCU-192_P1"],"192-2":["Calora Tower","PCU-192_P2"],"193-1":["PCU-193","PCU-193_P1"],"193-2":["PCU-193","PCU-193_P2"],"194-1":["PCU-194","PCU-194_P1"],"194-3":["PCU-194","PCU-194_P3"],"194-4":["PCU-194","PCU-194_P4"],"195-1":["PCU-195","PCU-195_P1"],"195-2":["PCU-195","PCU-195_P2"]}
    var k=str(f[7])+"-"+str(f[14])
    var item=catalog.find(k)
    if item==nil
      self.scan_reset("Onbekend DDR-type "+k)
      return
    end
    self.model=item[1]
    self.family=item[0]
    self.home_unit=k=="10-5" && f[8]==25 && f[9]==1
    var mapping={"11-1":{},"11-2":{},"8-1":{"P1":[20,90],"P2":[1,99],"P3":[0,1],"P4":[0,2]},"8-2":{"P1":[20,90],"P2":[1,99],"P3":[0,1],"P4":[1,3]},"9-1":{"P1":[20,90],"P2":[60,65],"P3":[0,3],"P4":[0,2],"P5":[0,1],"P6":[0,3],"P7":[1,99],"P8":[0,1]},"9-2":{"P1":[20,90],"P2":[60,65],"P3":[0,3],"P4":[0,2],"P5":[0,1],"P6":[0,3],"P7":[1,99],"P8":[0,1]},"10-1":{"P1":[20,90],"P2":[60,65],"P3":[0,3],"P4":[0,2],"P5":[0,1],"P6":[0,3],"P7":[1,99],"P8":[0,1]},"10-3":{"P1":[20,90],"P2":[60,65],"P3":[0,3],"P4":[0,2],"P5":[0,1],"P6":[0,3],"P7":[1,99],"P8":[0,1]},"10-4":{"P1":[20,90],"P2":[60,65],"P3":[0,3],"P4":[0,2],"P5":[0,1],"P6":[0,3],"P7":[1,99],"P8":[0,1]},"10-5":{"P1":[20,90],"P2":[60,65],"P3":[0,3],"P4":[0,2],"P5":[0,1],"P6":[0,3],"P7":[1,99],"P8":[0,1]},"12-1":{"P1":[20,90],"P2":[60,65],"P3":[0,3],"P4":[0,2],"P5":[0,1],"P6":[0,3],"P7":[1,99],"P8":[0,1]},"12-2":{"P1":[20,90],"P2":[60,65],"P3":[0,3],"P4":[0,2],"P5":[0,1],"P6":[0,3],"P7":[1,99],"P8":[0,1]},"12-3":{"P1":[20,90],"P2":[60,65],"P3":[0,3],"P4":[0,2],"P5":[0,1],"P6":[0,3],"P7":[1,99],"P8":[0,1]},"13-1":{"P1":[20,90],"P2":[60,65],"P3":[0,3],"P4":[0,2],"P5":[1,99]},"13-2":{"P1":[20,90],"P2":[60,65],"P3":[0,3],"P4":[0,2],"P5":[1,99]},"15-1":{"P1":[20,90],"P2":[1,99],"P3":[0,1],"P4":[0,2],"P5":[0,1]},"192-1":{"P1":[20,90],"P2":[60,65],"P3":[0,3],"P4":[0,2],"P5":[0,1],"P6":[0,3],"P7":[1,99],"P8":[0,1]},"192-2":{"P1":[20,90],"P2":[60,65],"P3":[0,3],"P4":[0,2],"P5":[0,1],"P6":[0,3],"P7":[1,99],"P8":[0,1]},"193-1":{"P1":[20,90],"P2":[60,65],"P3":[0,3],"P4":[0,2],"P5":[1,99],"P6":[0,99],"P7":[0,1],"P8":[0,1]},"193-2":{"P1":[20,90],"P2":[60,65],"P3":[0,3],"P4":[0,2],"P5":[1,99],"P6":[0,99],"P7":[0,1],"P8":[0,1]},"194-1":{"P4":[0,2],"P7":[0,1],"P8":[22,30]},"194-3":{"P4":[0,2],"P7":[0,1],"P8":[22,30],"P12":[1,250],"P13":[1,250],"P14":[1,250]},"194-4":{"P4":[0,2],"P7":[0,1],"P8":[22,30],"P12":[1,250],"P13":[1,250],"P14":[1,250]},"195-1":{"P4":[0,1],"P5":[0,240],"P6":[0,1]},"195-2":{"P4":[0,2],"P5":[0,240],"P6":[0,1]}}
    self.permits=mapping[k]
    self.scan_err=nil
    self.known=true
    self.next_poll=tasmota.millis(200)
    self.next_pages=tasmota.millis(3500)
  end
  def scan_html()
    var page=open("/Remeha.tapp#monitor.html","r")
    webserver.content_open(200,"text/html")
    while true
      var chunk=page.read(768)
      if size(chunk)==0 break end
      webserver.content_send(chunk)
    end
    page.close()
    webserver.content_close()
  end

  def tick()
    if !self.known self.scan_read() return end
    if self.halted return end
    if self.active!=nil && tasmota.time_reached(self.limit)
      self.fail("deadline")
      return
    end
    if self.pending
      if self.uart.available() > 0 self.consume(self.uart.read(128)) end
      if self.pending && tasmota.time_reached(self.deadline) self.fail("timeout") end
      return
    end
    if self.block!=0 && self.active==nil && self.due!=nil && tasmota.time_reached(self.due)
      self.resume_block=self.block
      self.block=0
    elif !tasmota.time_reached(self.next_poll)
      return
    end
    if self.uart.available() > 0
      self.uart.read(256)
      self.fail("unsolicited")
      return
    end
    if self.aux!=nil
      if size(self.queue)>0 || self.active!=nil || self.stage!=nil || self.block!=0 || tasmota.time_reached(self.due)
        self.aux_plan.insert(0,self.aux)
        self.aux=nil
      else
        var a=self.aux
        assert(a==16 || a==28 || a==29 || (a>=32 && a<=63))
        var body=bytes("FE00050810")
        body.add(a)
        var r=bytes("02")+body
        r.add(self.crc(body),2)
        r.add(3)
        self.pending=true
        self.deadline=tasmota.millis(450)
        if self.uart.write(r)!=size(r) self.aux_stop("uart") end
        return
      end
    end
    if self.resume_block==nil self.dispatch() end
    if self.block==0
      var now=tasmota.millis()
      if self.last_request!=nil self.interval=now-self.last_request end
      self.last_request=now
      if self.due!=nil && now-self.due>=0 && now-self.due<400
        self.due=self.due+1000
      else
        self.due=tasmota.millis(1000)
      end
      self.reads+=1
    end
    var q = self.request()
    self.pending = true
    self.deadline = tasmota.millis(2000)
    if self.uart.write(q) != size(q) self.fail("uart") end
  end
  def every_100ms()
    if self.uart==nil return end
    try
      self.tick()
    except .. as e,msg
      self.fail(str(e)+":"+str(msg))
    end
    if self.last_ok!=nil && self.last_ok!=self.last_publish
      self.last_publish=self.last_ok
      try
        self.publish_changes()
      except .. as e,msg
        self.force_sync=true
        print("Calenta MQTT",e)
      end
    end
  end
  def every_second()
    self.announce()
    if self.force_sync || self.pulse==nil || tasmota.time_reached(self.pulse) || !mqtt.connected()
      self.publish_changes()
    end
  end
  def publish_changes()
    if !self.known return end
    if self.stage==nil && !self.halted && self.active==nil && (self.challenge==nil || tasmota.time_reached(self.expires)) self.rotate() end
    if !mqtt.connected()
      self.force_sync=true
      self.sent_status=nil
      self.sent_params=nil
      return
    end
    if self.halted || self.uncertain || self.service || self.stage!=nil || self.last_ok==nil || self.fault!=nil || self.age(self.last_ok)>=15 return end
    var changed=self.sent_hex!=self.status_hex
    var full=self.force_sync || self.sent_params!=self.saved
    var token=self.challenge!=self.sent_token
    var heartbeat=self.pulse==nil || tasmota.time_reached(self.pulse)
    if changed || self.sent_status==nil
      var delta={}
      for k:self.status.keys()
        if self.sent_status==nil || self.sent_status.find(k)!=self.status[k] delta[k]=self.status[k] end
      end
      if size(delta)>0
        mqtt.publish("tele/"+self.scan_topic+"/status",json.dump(delta),false)
        self.packets+=1
      end
      self.sent_status=self.status
    end
    if self.aux_last!=nil && (self.aux_dirty || self.force_sync)
      var report=self.aux_info()
      report["session"]=self.session
      report["rev"]=self.aux_rev
      mqtt.publish("tele/"+self.scan_topic+"/service",json.dump(report),false)
      self.aux_dirty=false
    end
    if !changed && !full && !heartbeat && !token return end
    self.seq+=1
    var packet={"model":self.model,"family":self.family,"device_id":self.device,"session":self.session,"seq":self.seq,"age":self.age(self.last_ok),"blocked":self.journal.locked && self.active==nil}
    if (heartbeat || full) && self.aux_time!=nil && self.aux_reason==nil
      packet["service_age"]=self.age(self.aux_time)
      packet["service_rev"]=self.aux_rev
    end
    if changed || full packet["frame"]=self.status_hex end
    if full
      packet["full"]=true
      packet["gateway_id"]=self.gateway_id
      packet["rw"]=self.home_unit ? "P1-P8" : self.model
      packet["salt"]="DDR1"
      packet["ephemeral"]=self.ephemeral
    end
    if full || token packet["challenge"]=self.challenge end
    if self.last_params!=nil && self.age(self.last_params)<330 && self.backup_error==nil
      packet["pages_age"]=self.age(self.last_params)
      if full packet["pages"]=self.saved end
      if self.sent_params!=self.saved
        mqtt.publish("tele/"+self.scan_topic+"/raw",json.dump(self.params),false)
        self.sent_params=self.saved
      end
    end
    mqtt.publish("tele/"+self.scan_topic+"/snapshot",json.dump(packet),false)
    self.sent_token=self.challenge
    self.sent_hex=self.status_hex
    self.force_sync=false
    if heartbeat || full self.pulse=tasmota.millis(6000) end
  end
  def response(data)
    webserver.content_open(200,"application/json")
    webserver.content_send(json.dump(data))
    webserver.content_close()
  end
  def local_state()
    if !webserver.check_privileged_access() return end
    if !self.known self.response(self.scan_health()) return end
    var d=self.snapshot()
    if self.stage==nil && !self.halted && self.active==nil && (self.challenge==nil || tasmota.time_reached(self.expires)) self.rotate() end
    self.response({"device_id":self.device,"home":self.home_unit,"model":self.model,"family":self.family,"topic":self.scan_topic,"online":d["online"],"blocked":d["blocked"] || self.halted,
      "session":self.session,"challenge":self.challenge,"ticket":self.ticket,
      "salt":"DDR1","result":self.lastlocal,"busy":self.active!=nil || size(self.queue)>0,
      "frame":d["online"] ? self.status_hex : nil,"pages":d["raw"]!=nil && self.backup_error==nil ? self.saved : nil})
  end
  def local_post()
    if !webserver.check_privileged_access() return end
    if !self.known self.response(self.scan_health()) return end
    self.webreply=nil
    try
      var payload=webserver.arg("request")
      self.enqueue(payload,true)
    except .. as e,msg
      print("Calenta input rejected",e)
    end
    self.response(self.webreply==nil ? {"state":"invalid"} : self.webreply)
  end
  def local_page()
    if !webserver.check_privileged_access() return end
    if !self.home_unit self.scan_html() return end
    var file=open("/Remeha.tapp#settings.html","r")
    webserver.content_open(200,"text/html")
    while true
      var chunk=file.read(1024)
      if size(chunk)==0 break end
      webserver.content_send(chunk)
    end
    file.close()
    webserver.content_close()
  end
  def live()
    if !webserver.check_privileged_access() return end
    if !self.known self.response(self.scan_health()) return end
    var live=self.last_ok!=nil && self.age(self.last_ok)>=0 && self.age(self.last_ok)<5 && !self.halted && !self.uncertain && self.fault==nil && self.stage==nil
    self.response({"status":live ? self.status : nil,"busy":self.active!=nil})
  end
  def web_add_main_button()
    var name="Remeha"
    var info="Toestel identificeren…"
    if self.known
      var ident=bytes(self.device)
      var fw=ident[5]
      name="Remeha "+self.family
      if self.model=="PCU-03_P5" && ident[1]==25 && ident[2]==1 name+=" 40L" end
      info=self.model+" · Firmware "+str(fw>>4)+"."+str(fw&15)
    end
    webserver.content_send("<script>(()=>{const a=document.querySelector('h3'),b=document.querySelector('h2'),n='"+name+"';if(a)a.textContent='"+info+"'.replace('_',' ');if(b)b.textContent=n;document.title=n})()</script>")
    if !self.home_unit
      webserver.content_send("<form action='/recom'><button>Recom en OpenTherm</button></form>")
      webserver.content_send("<form action='/calenta'><button>Remeha · Toestel en meetwaarden</button></form>")
      return
    end
    var page=open("/Remeha.tapp#home.html","r")
    while true
      var chunk=page.read(768)
      if size(chunk)==0 break end
      webserver.content_send(chunk)
    end
    page.close()
    webserver.content_send("<form action='/calenta' method='get'><button>Calenta-instellingen wijzigen</button></form>")
    webserver.content_send("<form action='/recom'><button>Recom en OpenTherm</button></form>")
  end
  def serve()
    if !webserver.check_privileged_access() return end
    var out = json.dump(self.snapshot())
    webserver.content_open(200,"application/json")
    webserver.content_send(out)
    webserver.content_close()
  end
  def start()
    self.scan_start()
    self.pins=RecomPins("/remeha-pins.json")
    if self.pins.reason==nil
      try
        self.uart=serial(self.pins.rx,self.pins.tx,9600,serial.SERIAL_8N1)
        if self.uart==nil self.pins.reason="UART niet beschikbaar" end
      except ..
        self.pins.reason="UART niet beschikbaar"
      end
    end
    if self.pins.reason!=nil self.scan_err=self.pins.reason end
    tasmota.add_driver(self)
    mqtt.subscribe(self.scan_topic+"/request",def(topic,idx,payload,raw)
      try
        if payload=="sync"
          if self.sync_due==nil || tasmota.time_reached(self.sync_due)
            self.force_sync=true
            self.sync_due=tasmota.millis(2000)
          end
        else
          self.enqueue(payload,false)
        end
      except .. as e,msg
        print("Calenta request",e,msg)
      end
    end)
  end
  def web_add_handler()
    webserver.on("/recom", /-> self.hardware(), webserver.HTTP_GET)
    webserver.on("/recom-state", /-> self.hw_state(), webserver.HTTP_GET)
    webserver.on("/recom-save", /-> self.hw_save(), webserver.HTTP_POST)
    webserver.on("/calenta-service", /-> self.aux_web(), webserver.HTTP_GET)
    webserver.on("/calenta-live", /-> self.live(), webserver.HTTP_GET)
    webserver.on("/calenta", /-> self.local_page(), webserver.HTTP_GET)
    webserver.on("/calenta-state", /-> self.local_state(), webserver.HTTP_GET)
    webserver.on("/calenta-save", /-> self.local_post(), webserver.HTTP_POST)
    webserver.on("/calenta.json", /-> self.serve(), webserver.HTTP_GET)
  end
end
var gateway=Calenta("/ca-tx-")
gateway.start()
print("Remeha Gateway 1.4.0 started")
