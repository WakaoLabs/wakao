-- Transport-independent, one active trip per character. Never accept a claimed sender in a packet.
local _,app=...
-- Use the locale-independent faction tag. Neutral and unknown are never peers.
function app.rideFaction(unit)
    local side=UnitFactionGroup and UnitFactionGroup(unit or "player")
    if side=="Alliance" or side=="Horde" then return side end
end
-- A service may be tied to an outpost even when its outdoor map is shared.
-- Unlisted fields, neutral towns and shared instances remain open to both sides.
local owners={}
local function restrict(side,names)
    for name in names:gmatch("[^,]+") do owners[name:gsub("%s","")]=side end
end
restrict("Alliance","스톰윈드,스톰윈드 시,아이언포지,다르나서스,Stormwind,Stormwind City,Ironforge,Darnassus")
restrict("Horde","오그리마,언더시티,썬더 블러프,Orgrimmar,Undercity,Thunder Bluff")
restrict("Alliance","스톰윈드 지하감옥,영주의 전당,The Stockade,Stormwind Stockade,Hall of Thanes")
restrict("Horde","성난불길 협곡,로데론의 폐허,Ragefire Chasm,Ruins of Lordaeron")
restrict("Alliance","아우버다인,아스트라나르,돌발톱 봉우리,나이젤의 야영지,페더문 요새,탈라나르,테라모어 섬,탈렌드리스 초소,갈퀴가지 숲,루테란 마을")
restrict("Alliance","메네실 항구,감시의 언덕,텔사마,레이크샤이어,다크샤이어,사우스쇼어,임시 주둔지,맹금의 봉우리,네더가드 요새,모건의 망루,서리바람 야영지,파홀드 성채")
restrict("Horde","크로스로드,십자로,타우라조 야영지,토막나무 주둔지,조람가르 전초기지,해바위 야영지,높새바람 봉우리,그늘수렵 마을,모자케 야영지,담쟁이 마을,발로르모크,피멍울 초소")
restrict("Horde","공동묘지,타렌 밀농장,해머폴,그롬골,그롬골 주둔지,카르가스,스토나드,레반터스크 마을,화염 마루,로그마")
function app.placeAllowed(name)
    local side=app.rideFaction()
    if not side or type(name)~="string" or name=="" then return false end
    local owner=owners[name:gsub("%s","")]
    return not owner or owner==side
end
-- Restrict local services at a faction outpost, even on a shared zone map.
function app.localServiceAllowed(name)
    if not app.placeAllowed(name) then return false end
    local sub=GetSubZoneText and GetSubZoneText()
    return not sub or sub=="" or app.placeAllowed(sub)
end
function app.sameFaction(entry)
    return entry and entry.faction~=nil and entry.faction==app.rideFaction()
        and (entry.city==nil or app.placeAllowed(entry.city))
end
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
    local d={ads={},retry={},seen={},cool={}}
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
        if not p or not z or #z>96 or z:find("[%c]") or not app.placeAllowed(c) or not env.valid(c,k,p) then return end
        return {city=c,kind=k,fee=p,area=z,portal=k=="P"}
    end
    function d:advert()
        local a=env.offer()
        if not a or self.trip or not app.placeAllowed(a.city) then return "-" end
        -- Keep the last field for clients that expect a six-field advert.
        return "D|"..offerText(a).."|0"
    end
    function d:publish()
        local offer=self:advert()
        if env.updateOutside then env.updateOutside(offer) end
        local data=env.sharing() and offer or "-"
        if data~="-" or (self.last and self.last~="-") then env.send(nil,data) end
        self.last=data
        self.nextAd=now()+12
    end
    function d:offers(city,portal)
        local out={}
        local area=portal and env.area()
        for name,a in pairs(self.ads) do
            if app.sameFaction(a) and a.untilTime>now() and a.city==city and a.portal==portal and env.available(a)
                and (not portal or (area~="" and area==a.area)) then
                a.distance=portal and env.distance(name) or math.huge
                out[#out+1]=a
            end
        end
        table.sort(out,function(a,b)
            if a.distance~=b.distance then return a.distance<b.distance end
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
            if app.sameFaction(a) and app.sameFaction(live) and same(live,a) and live.untilTime>now() and env.available(live)
                and (not a.portal or a.area==env.area()) then
                local store=db()
                store.serial=(store.serial or 0)+1
                local id=tostring(env.wall()).."-"..store.serial
                local t={id=id,peer=a.peer,city=a.city,kind=a.kind,area=a.area,fee=a.fee,
                    faction=live.faction,external=live.external,provider=false,phase="waiting",expires=now()+20}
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
        if self.trip or #candidates==0 then return false end
        self.plan={}
        for i,a in ipairs(candidates) do self.plan[i]=a end
        return attempt()
    end
    -- Multiple calls can finish in one server second. Keep a stable order across reloads.
    local function nextNotice(s)
        s.noticeSerial=(s.noticeSerial or 0)+1
        return s.noticeSerial
    end
    local function rememberEnd(t,reason)
        local s=db()
        s.endedCalls=s.endedCalls or {}
        table.insert(s.endedCalls,1,{ended=reason,matched=t.phase=="matched",peer=t.peer,
            city=t.city,kind=t.kind,noticeOrder=nextNotice(s)})
        if #s.endedCalls>50 then table.remove(s.endedCalls) end
    end
    local function finish(reason,again,notice)
        local t=d.trip
        d.trip=nil
        if again and d.plan and #d.plan>0 then return attempt() end
        -- Skip intermediate fallback attempts and calls dismissed by this driver.
        if notice or reason~="released" then rememberEnd(t,notice or reason) end
        d.plan=nil
        d:publish()
        emit(reason,t)
    end
    function d:cancel()
        if not self.trip or self.trip.mine then return end
        if self.trip.phase=="incoming" then return self:reply(self.trip,false) end
        send(self.trip,"X")
        finish("cancelled")
    end
    function d:reply(t,accept)
        if not t or self.trip~=t or t.phase~="incoming" then return false end
        if not app.sameFaction(t) or not same(env.offer(),t) or t.expires<=now() or not env.allowed(t) then accept=false end
        if accept and t.external and not env.member(t.peer) then
            local reason=env.blocked()
            if reason then emit("inviteError",reason); return false end
        end
        if not accept or not send(t,"A") then
            send(t,"N")
            finish("released",false,t.expires<=now() and "timeout" or nil)
            return false
        end
        t.phase,t.expires,t.nextAck="accepting",now()+10,now()+3
        emit("accepting",t)
        -- Only the driver's explicit Accept click gets here, never a received packet.
        if t.external and not env.member(t.peer) then self:invite() end
        return true
    end
    function d:invite()
        local t=self.trip
        if not app.sameFaction(t) or t.phase=="incoming" or not t.provider or not t.external or env.member(t.peer) then return end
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
        if self.trip and self.trip.provider and (clearActive or self.trip.phase=="incoming") then self:cancel() end
        self:publish()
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
        r.noticeOrder=nextNotice(s)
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
        d:publish()
        emit("complete",r)
    end
    function d:confirm()
        local t=self.trip
        if not app.sameFaction(t) or t.phase~="matched" or t.mine or not env.member(t.peer) then return end
        if not send(t,"C") then emit("sendError",t); return end
        t.mine=true
        if t.provider and t.theirs then complete(t) else emit("confirmed",t) end
    end
    function d:ledgerRecords()
        local visible={}
        for _,r in ipairs(db().records) do
            if not r.ratingOnly then visible[#visible+1]=r end
        end
        return visible
    end
    function d:notifications()
        -- Keep completed trips in one place so deletions and reviews update both views.
        local list={}
        if self.trip then list[1]=self.trip end
        local ended=db().endedCalls or {}
        local i=1
        for _,r in ipairs(self:ledgerRecords()) do
            while ended[i] and ended[i].noticeOrder>(r.noticeOrder or 0) do
                list[#list+1]=ended[i]
                i=i+1
            end
            list[#list+1]=r
        end
        for j=i,#ended do list[#list+1]=ended[j] end
        return list
    end
    function d:dismissNotice(notice)
        local ended=db().endedCalls or {}
        for i,v in ipairs(ended) do
            if v==notice then table.remove(ended,i); return true end
        end
        return false
    end
    function d:deleteRecord(r)
        if not r or r.provider~=false or r.ratingOnly then return false end
        for _,v in ipairs(db().records) do
            if v==r then
                -- Keep the same receipt for late votes, retries and "my rating".
                -- It expires in the original 200-trip window.
                r.city,r.kind,r.fee,r.at=nil,nil,nil,nil
                r.ratingOnly=true
                return true
            end
        end
        return false
    end
    function d:rate(r,score)
        if not r or r.ratingOnly or not env.member(r.peer) or r.sent or not score or score%1~=0 or score<1 or score>5 then return false end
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
    function d:receive(ch,peer,msg,side)
        if not side or side~=app.rideFaction() then return end
        if not peer or peer==env.me() or type(msg)~="string" or #msg>250 or msg:find("%c") then return end
        local f=fields(msg)
        local op,id=f[1],f[2]
        if ch=="PARTY" or ch=="DISCOVERY" then
            if ch=="PARTY" and not env.member(peer) then return end
            if msg=="-" then
                if self.ads[peer] and self.ads[peer].channel==ch then self.ads[peer]=nil end
            elseif op=="D" and #f==6 then
                if not app.placeAllowed(f[3]) then
                    if self.ads[peer] and self.ads[peer].channel==ch then self.ads[peer]=nil end
                    return
                end
                local a=decode(f,2)
                local n=number(f[6],5)
                if not a or not n then return end
                if n>0 then self.ads[peer]=nil; return end
                a.peer,a.sender,a.channel,a.untilTime,a.faction=peer,peer,ch,now()+32,side
                a.external=ch=="DISCOVERY"
                self.ads[peer]=a
            end
            return
        end
        if ch=="DIRECT" and not env.member(peer) then return end
        if (ch~="DIRECT" and ch~="OUTSIDE") or not id or #id>28 or not id:match("^%d+%-%d+$") then return end
        if op=="R" then
            if #f~=6 then return end
            local a=decode(f,3)
            if not a then return end
            a.peer,a.id,a.provider,a.external,a.faction=peer,id,true,ch=="OUTSIDE",side
            if not env.allowed(a) or self.seen[key(a)] or receipt(peer,op,id) then return end
            self.seen[key(a)]=now()+3600
            if self.trip or (self.cool[peer] or 0)>now() or not same(env.offer(),a) then
                send(a,"N")
                return
            end
            self.cool[peer]=now()+2
            -- Reserve before replying, inviting or exposing any UI action.
            a.phase,a.expires="incoming",now()+20
            self.trip=a
            self:publish()
            emit("incoming",a)
            return
        end
        local size=(op=="V" or op=="Y") and 3 or 2
        if #f~=size then return end
        if ch=="OUTSIDE" and op~="X" and not (self.trip and self.trip.external) then return end
        local t=self.trip
        if t and t.faction~=side then return end
        if not t or peer~=t.peer or id~=t.id then
            if ch=="OUTSIDE" then return end
            if op=="V" or op=="Y" or op=="K" or op=="C" or op=="F" then receipt(peer,op,id,f[3]) end
            return
        end
        if op=="X" then finish(t.phase=="incoming" and "released" or "cancelled",false,"cancelled"); return end
        if not t.provider and t.phase=="waiting" then
            if op=="N" then finish("declined",true)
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
        local t=self.trip
        if t and t.phase=="incoming" then
            if ts>=t.expires or not env.allowed(t) or not same(env.offer(),t) then self:reply(t,false) end
        elseif t and t.phase=="joining" and env.member(t.peer) and ts<t.expires then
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
