-- Transport-independent, one active trip per character. Never accept a claimed sender in a packet.
local _,app=...
local function fields(msg)
    local t={}
    for s in (msg.."|"):gmatch("([^|]*)|") do t[#t+1]=s end
    return t
end
local function number(s,max)
    if s and s:match("^%d+$") and #s<=8 and tonumber(s)<=max then return tonumber(s) end
end
local function same(a,b)
    return a and b and a.city==b.city and a.kind==b.kind and a.fee==b.fee and a.area==b.area
end
local function key(t) return t.peer..":"..t.id end
local function day(t) return math.floor((t+32400)/86400) end
function app.newDispatch(env)
    local d={ads={},queue={},retry={},seen={},cool={}}
    local now,db=env.now,env.db
    local function emit(event,trip)
        env.changed(event,trip)
    end
    local function send(t,op,value)
        return env.send(t.peer,op.."|"..t.id..(value and "|"..value or ""))
    end
    local function offerText(a)
        return table.concat({a.kind,a.city,a.fee,a.area},"|")
    end
    local function decode(f,i)
        local k,c,p,z=f[i],f[i+1],number(f[i+2],9999999),f[i+3]
        if not p or not z or #z>96 or z:find("[%c]") or not env.valid(c,k,p) then return end
        return {city=c,kind=k,fee=p,area=z,portal=k=="P"}
    end
    function d:advert()
        local a=env.offer()
        if not a or self.trip or #self.queue>=5 then return "-" end
        return "D|"..offerText(a).."|"..#self.queue
    end
    function d:publish()
        local data=env.sharing() and self:advert() or "-"
        if data~="-" or (self.last and self.last~="-") then env.send(nil,data) end
        self.last=data
        self.nextAd=now()+12
    end
    local function recount()
        for i,t in ipairs(d.queue) do
            local n=i+(d.trip and 1 or 0)
            if t.position~=n then t.position=n; send(t,"Q",n) end
        end
        d:publish()
        emit("queue")
    end
    function d:offers(city,portal)
        local out={}
        local area=portal and env.area()
        for name,a in pairs(self.ads) do
            if a.untilTime>now() and a.city==city and a.portal==portal and env.available(a)
                and (not portal or (area~="" and area==a.area)) then
                a.distance=portal and env.distance(name) or math.huge
                out[#out+1]=a
            end
        end
        table.sort(out,function(a,b)
            if a.distance~=b.distance then return a.distance<b.distance end
            if a.wait~=b.wait then return a.wait<b.wait end
            if a.fee~=b.fee then return a.fee<b.fee end
            return a.peer<b.peer
        end)
        return out
    end
    local function attempt()
        local plan=d.plan
        if not plan then return end
        while #plan>0 do
            local a=table.remove(plan,1)
            local live=d.ads[a.peer]
            if same(live,a) and live.untilTime>now() and env.available(live)
                and (not a.portal or a.area==env.area()) then
                local store=db()
                store.serial=(store.serial or 0)+1
                local id=tostring(env.wall()).."-"..store.serial
                local t={id=id,peer=a.peer,city=a.city,kind=a.kind,area=a.area,fee=a.fee,
                    external=live.external,provider=false,phase="waiting",expires=now()+20}
                d.trip=t
                if send(t,"R",offerText(t)) then
                    d:publish()
                    emit("waiting",t)
                    return true
                end
                d.trip=nil
            end
        end
        d.plan=nil
        d:publish()
        emit("unavailable")
        return false
    end
    function d:start(candidates)
        if self.trip or #self.queue>0 or #candidates==0 then return false end
        self.plan={}
        for i,a in ipairs(candidates) do self.plan[i]=a end
        return attempt()
    end
    local function finish(reason,again)
        local t=d.trip
        d.trip=nil
        if again and d.plan and #d.plan>0 then return attempt() end
        d.plan=nil
        recount()
        emit(reason,t)
    end
    function d:cancel()
        if not self.trip then return end
        send(self.trip,"X")
        finish("cancelled")
    end
    function d:reply(t,accept)
        if self.trip or self.queue[1]~=t or not t then return false end
        if not same(env.offer(),t) or t.expires<=now() or not env.allowed(t) then accept=false end
        if accept and t.external and not env.member(t.peer) then
            local reason=env.blocked()
            if reason then emit("inviteError",reason); return false end
        end
        table.remove(self.queue,1)
        if not accept or not send(t,"A") then
            send(t,"N")
            recount()
            return false
        end
        self.trip=t
        t.phase,t.expires,t.nextAck="accepting",now()+10,now()+3
        recount()
        emit("accepting",t)
        -- Only the driver's explicit Accept click gets here, never a received packet.
        if t.external and not env.member(t.peer) then self:invite() end
        return true
    end
    function d:invite()
        local t=self.trip
        if not t or not t.provider or not t.external or env.member(t.peer) then return end
        if t.invited and now()-t.invited<5 then return end
        t.invited=now()
        t.error=env.invite(t.peer)
        if t.error then emit("inviteError",t.error) end
    end
    local function joined(t)
        t.phase,t.expires,t.nextPing="matched",now()+55,now()+8
        t.external=false
        emit("matched",t)
    end
    local function accepted(t)
        if t.external and not env.member(t.peer) then
            t.phase,t.expires="joining",now()+45
            emit("joining",t)
        else joined(t) end
    end
    function d:stop(clearActive)
        for _,t in ipairs(self.queue) do send(t,"N") end
        self.queue={}
        if clearActive and self.trip and self.trip.provider then self:cancel() end
        self:publish()
        emit("queue")
    end
    function d:stats()
        local s=db()
        if not s then return end
        local today=day(env.wall())
        if s.day~=today then s.day,s.daily,s.count,s.seconds=today,0,0,0 end
        return s
    end
    local function complete(t)
        local s=d:stats()
        local r={id=t.id,peer=t.peer,provider=t.provider,city=t.city,kind=t.kind,fee=t.fee,at=env.wall()}
        table.insert(s.records,1,r)
        if #s.records>200 then table.remove(s.records) end
        local side=t.provider and s.driver or s.rider
        side.trips=side.trips+1
        side.gold=side.gold+t.fee
        if t.provider then
            s.daily,s.count=s.daily+t.fee,s.count+1
            send(t,"F")
            d.retry[key(t)]={t=r,op="F",left=5,at=now()+2}
        else
            send(t,"K")
        end
        d.trip,d.plan=nil,nil
        recount()
        emit("complete",r)
    end
    function d:confirm()
        local t=self.trip
        if not t or t.phase~="matched" or t.mine or not env.member(t.peer) then return end
        if not send(t,"C") then emit("sendError",t); return end
        t.mine=true
        if t.provider and t.theirs then complete(t) else emit("confirmed",t) end
    end
    function d:rate(r,score)
        if not r or not env.member(r.peer) or r.sent or not score or score%1~=0 or score<1 or score>5 then return false end
        local found=false
        for _,v in ipairs(db().records) do if v==r then found=true; break end end
        if not found or (r.pending and r.pending~=score) then return false end
        if not send(r,"V",score) then return false end
        r.pending=score
        self.retry["V"..key(r)]={t=r,op="V",value=score,left=4,at=now()+3}
        emit("ratingSent",r)
        return true
    end
    local function receipt(peer,op,id,value)
        for _,r in ipairs(db().records) do
            if r.peer==peer and r.id==id then
                if op=="F" and not r.provider then send(r,"K")
                elseif op=="K" and r.provider then d.retry[key(r)]=nil
                elseif op=="C" and r.provider then send(r,"F")
                elseif op=="V" and value and value:match("^[1-5]$") then
                    if not r.received then
                        r.received=tonumber(value)
                        local s=r.provider and db().driver or db().rider
                        s.points,s.votes=s.points+r.received,s.votes+1
                        emit("rated",r)
                    end
                    if r.received==tonumber(value) then send(r,"Y",value) end
                elseif op=="Y" and r.pending and tostring(r.pending)==value then
                    r.sent,r.pending=r.pending,nil
                    d.retry["V"..key(r)]=nil
                    emit("ratingAck",r)
                end
                return true
            end
        end
    end
    function d:receive(ch,peer,msg)
        if not peer or peer==env.me() or type(msg)~="string" or #msg>250 or msg:find("%c") then return end
        local f=fields(msg)
        local op,id=f[1],f[2]
        if ch=="PARTY" or ch=="DISCOVERY" then
            if ch=="PARTY" and not env.member(peer) then return end
            if msg=="-" then
                if self.ads[peer] and self.ads[peer].channel==ch then self.ads[peer]=nil end
            elseif op=="D" and #f==6 then
                local a=decode(f,2)
                local n=number(f[6],5)
                if not a or not n then return end
                a.peer,a.sender,a.channel,a.wait,a.untilTime=peer,peer,ch,n,now()+32
                a.external=ch=="DISCOVERY"
                self.ads[peer]=a
            end
            return
        end
        if ch=="DIRECT" and not env.member(peer) then return end
        if (ch~="DIRECT" and ch~="OUTSIDE") or not id or #id>28 or not id:match("^%d+%-%d+$") then return end
        if op=="R" then
            if #f~=6 or (self.cool[peer] or 0)>now() then return end
            local a=decode(f,3)
            if not a then return end
            a.peer,a.external=peer,ch=="OUTSIDE"
            if not env.allowed(a) then return end
            if not same(env.offer(),a) then env.send(peer,"N|"..id); return end
            a.peer,a.id,a.provider,a.expires=peer,id,true,now()+22
            if self.seen[key(a)] or receipt(peer,op,id) then return end
            self.seen[key(a)],self.cool[peer]=now()+3600,now()+2
            if self.trip or #self.queue>=5 then send(a,"N"); return end
            for _,item in ipairs(self.queue) do if item.peer==peer then send(a,"N"); return end end
            table.insert(self.queue,a)
            recount()
            emit("incoming",a)
            return
        end
        if (op=="V" or op=="Y" or op=="Q") and #f~=3 then return end
        if op~="V" and op~="Y" and op~="Q" and #f~=2 then return end
        if ch=="OUTSIDE" and op~="X" and not (self.trip and self.trip.external) then return end
        if op=="X" then
            for i,item in ipairs(self.queue) do
                if item.peer==peer and item.id==id then table.remove(self.queue,i); recount(); return end
            end
        end
        local t=self.trip
        if not t or peer~=t.peer or id~=t.id then
            if ch=="OUTSIDE" then return end
            if op=="V" or op=="Y" or op=="K" or op=="C" or op=="F" then receipt(peer,op,id,f[3]) end
            return
        end
        if op=="X" then finish("cancelled"); return end
        if not t.provider and t.phase=="waiting" then
            if op=="N" then finish("declined",true)
            elseif op=="Q" and number(f[3],6) then
                t.position=tonumber(f[3])
                emit("waiting",t)
            elseif op=="A" then
                if not send(t,"M") then return end
                self.plan=nil
                accepted(t)
            end
        elseif t.provider and t.phase=="accepting" and op=="M" then
            accepted(t)
        elseif op=="A" and not t.provider and (t.phase=="joining" or t.phase=="matched") then
            send(t,"M")
        elseif t.phase=="matched" then
            if op=="H" or op=="C" then t.expires=now()+55 end
            if op=="C" and not t.theirs then
                t.theirs=true
                if t.provider and t.mine then complete(t) else emit("confirmed",t) end
            elseif op=="F" and not t.provider and t.mine then complete(t) end
        end
    end
    function d:tick()
        local ts=now()
        if self.lastTick and env.working() then
            local s=self:stats()
            if s then s.seconds=s.seconds+math.min(5,ts-self.lastTick) end
        end
        self.lastTick=ts
        if ts>=(self.nextAd or 0) then
            self:publish()
            for _,tbl in ipairs({self.seen,self.cool}) do
                for k,v in pairs(tbl) do if v<=ts then tbl[k]=nil end end
            end
            for name,a in pairs(self.ads) do if a.untilTime<=ts then self.ads[name]=nil end end
        end
        local changed=false
        for i=#self.queue,1,-1 do
            local item=self.queue[i]
            if ts>=item.expires or not env.allowed(item) or not same(env.offer(),item) then
                table.remove(self.queue,i)
                send(item,"N")
                changed=true
            end
        end
        if changed then recount() end
        local t=self.trip
        if t and t.phase=="joining" and env.member(t.peer) and ts<t.expires then
            joined(t)
        elseif t and not t.external and not env.member(t.peer) then
            finish("left",t.phase=="waiting")
        elseif t and ts>=t.expires then
            send(t,"X")
            finish("timeout",t.phase=="waiting")
        elseif t and t.phase=="accepting" and ts>=t.nextAck then
            send(t,"A")
            t.nextAck=ts+3
        elseif t and t.phase=="matched" and ts>=t.nextPing then
            send(t,t.mine and "C" or "H")
            t.nextPing=ts+8
        end
        for k,retry in pairs(self.retry) do
            if ts>=retry.at then
                send(retry.t,retry.op,retry.value)
                retry.left=retry.left-1
                retry.at=ts+3
                if retry.left==0 then self.retry[k]=nil end
            end
        end
    end
    return d
end
