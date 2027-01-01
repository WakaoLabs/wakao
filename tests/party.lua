-- Lua 5.1. Four isolated addon clients on a queued PARTY bus; no game or network required.
local clock,bus,clients=0,{},{}
local function client(name,regional,registration,faction)
    local c={name=name,online=true,area=1413,requests=0,matches=0,faction=faction or "Alliance"}
    local function channel() return c.faction=="Alliance" and "WakaoTAlliance" or "WakaoTHorde" end
    local function tag() return c.faction=="Alliance" and "WakaoRide3A" or "WakaoRide3H" end
    c.address=regional and name or name.."-Test"
    clients[#clients+1]=c
    local env=setmetatable({WakaoDB={}}, {__index=_G})
    c.env=env
    env.GetTime=function() return clock end
    env.GetServerTime=function() return 1800000000+math.floor(clock) end
    env.UnitGUID=function() return name end
    env.GetNormalizedRealmName=function() return "Test" end
    env.IsInRaid=function() return c.raid end
    env.IsInGroup=function(category) return c.online and not c.solo and (not category or c.instance) end
    env.C_PartyInfo={InviteUnit=function(who)
        c.invites=(c.invites or 0)+1
        c.invitee=who
        if c.failInvite then error("invite blocked") end
    end}
    env.InCombatLockdown=function() return c.combat end
    env.UnitIsGroupLeader=function() return c.leader end
    env.GetNumGroupMembers=function() return c.full and 5 or 2 end
    local function unit(token)
        if token=="player" then return c end
        local n=tonumber(token:match("party(%d+)"))
        for _,other in ipairs(clients) do
            if other~=c and other.online and not other.solo then
                n=n-1
                if n==0 then return other end
            end
        end
    end
    env.UnitExists=unit
    env.UnitFactionGroup=function(token)
        local who=unit(token)
        return who and who.faction
    end
    env.UnitRace=function() error("race is not a faction") end
    env.UnitFullName=function(token) return unit(token).name,"Test" end
    if regional then
        env.RegionalUniqueNamesEnabled=function() return true end
        env.GetNormalizedRealmName=nil
        env.Constants={CharacterNameSeparatorConsts={CHARACTERNAME_SURNAME_SEPARATOR=" "}}
        env.UnitFullName=function(token) return unit(token).name:match("^(%S+) (%S+)$") end
        env.UnitNameUnmodified=env.UnitFullName
    end
    env.C_Map={GetBestMapForUnit=function() return c.area end}
    env.CreateFrame=function()
        return {RegisterEvent=function() end,SetScript=function(_,k,fn) c[k]=fn end}
    end
    env.C_ChatInfo={
        RegisterAddonMessagePrefix=function(key)
            assert(key==tag())
            c.prefix=key
            if registration~=nil then return registration end
            return true
        end,
        SendAddonMessage=function(k,msg,channel,target)
            assert(k==tag() and k==c.prefix)
            if channel=="WHISPER" then
                assert(target and #msg<=255)
                bus[#bus+1]={c,msg,target,k}
                return 0
            end
            assert(not c.solo and channel=="PARTY" and #msg<=255 and c.online and not c.raid and not c.instance)
            bus[#bus+1]={c,msg,nil,k}
            return 0
        end,
    }
    env.GetChannelName=function(name)
        assert(name==c.room)
        if c.joined then return 7,name end
        return 0
    end
    env.JoinTemporaryChannel=function(name)
        assert(name==c.room)
        if not c.channelBlocked then c.joined=true end
    end
    env.LeaveChannelByName=function(name)
        assert(name==c.room)
        c.joined=false
    end
    env.GetNumDisplayChannels=function() return 2 end
    env.GetChannelDisplayInfo=function(row)
        if row==1 then return "General",false,false,1,100 end
        return channel(),false,false,7,#clients
    end
    env.C_ChatInfo.GetChannelRosterInfo=function(row,index)
        assert(row==2,"never look at a public channel")
        local who=clients[index]
        return who.joined and who.faction==c.faction and who.name or nil
    end
    local app={option=function() return true end}
    function app.onDispatch(event)
        if event=="incoming" then c.requests=c.requests+1 end
        if event=="matched" then c.matches=c.matches+1 end
    end
    for _,file in ipairs({"Dispatch","Discovery","Party"}) do
        setfenv(assert(loadfile("Wakao/"..file..".lua")),env)("Wakao",app)
    end
    -- Exercise the same validated roster callback used by automatic discovery.
    local makeDirectory=app.makeDirectory
    app.makeDirectory=function(probe,selfName,room)
        assert(room==channel())
        c.room=room
        -- Direct probe fixtures represent members of the same discovery roster.
        c.probe=function(name)
            if not probe(name) then return end
            c.joined=true
            for _,other in ipairs(clients) do
                if other.name==name:match("^%s*(.-)%s*$") then other.joined=true end
            end
            return true
        end
        return makeDirectory(probe,selfName,room)
    end
    app.partyNetwork({Town=1,Field=2,["오그리마"]=3,["스톰윈드"]=4},function()
        if c.active then return c.city,c.portal,c.fee.." 골드" end
    end,{Town=true,["오그리마"]=true,["스톰윈드"]=true})
    c.d,c.app=app.dispatch,app
    function c:offer(city,portal,fee)
        self.active,self.city,self.portal,self.fee=true,city,portal,fee
        if app.recruiting and app.placeAllowed(city) then self.d:publish()
        else app.setDriverSharing(true) end
    end
    function c:receive(from,msg,channel,prefix)
        self.OnEvent(nil,"CHAT_MSG_ADDON",prefix or self.prefix,msg,channel or "PARTY",from)
    end
    return c
end
local function flush(drop)
    local n=0
    while #bus>0 do
        n=n+1; assert(n<150,"message loop")
        local packet=table.remove(bus,1)
        if not drop or not packet[2]:find(drop,1,true) then
            for _,c in ipairs(clients) do
                if c.online then
                    if packet[3] then
                        if packet[3]==c.address then c:receive(packet[1].name,packet[2],"WHISPER",packet[4]) end
                    elseif not c.solo then c:receive(packet[1].name,packet[2],"PARTY",packet[4]) end
                end
            end
        end
    end
end
local function advance(n)
    clock=clock+n
    for _,c in ipairs(clients) do if c.online then c.OnUpdate(nil,n) end end
    flush()
end
local a,b,c,e=client("Rider"),client("First"),client("Second"),client("Other")
local function packet(to,op,id,tail)
    return "@"..to.name.."-Test|"..op.."|"..id..(tail or "")
end
for _,ch in ipairs({"GUILD","RAID","WHISPER","INSTANCE_CHAT"}) do a:receive("First","D|S|Field|1||0",ch) end
a:receive("Stranger","D|S|Field|1||0")
a:receive("First","D|P|Field|1|1413|0")
a:receive("First","D|P|Town|0|1413|0")
assert(not next(a.d.ads))
b:offer("Field",false,2)
c:offer("Field",false,4)
flush()
assert(#a.d:offers("Field",false)==2 and #a.d:offers("Town",false)==0)
a.raid=true; assert(#a.d:offers("Field",false)==0); a.raid=false
a.instance=true; assert(#a.d:offers("Field",false)==0); a.instance=false
assert(a.d:start(a.d:offers("Field",false)))
flush()
assert(not e.d.ads["First-Test"],"first request must immediately hide the driver")
assert(b.d.trip and b.d.trip.phase=="incoming" and b.requests==1 and not c.d.trip)
assert(not b.d:start(b.d:offers("Field",false)))
local id=a.d.trip.id
a:receive("Other",packet(a,"A",id))
assert(a.d.trip.phase=="waiting")
b:receive("Rider",packet(b,"R",id,"|S|Field|2|"))
assert(b.d.trip.id==id and b.requests==1)
b.d:reply(b.d.trip,false); flush()
assert(a.d.trip.peer=="Second-Test" and c.d.trip.peer=="Rider-Test")
assert(c.d:reply(c.d.trip,true)); flush()
assert(c.d.trip.phase=="matched" and a.d.trip.phase=="matched")
assert(a.matches==1 and c.matches==1 and b.matches==0,"only the matched pair gets the event")
id=a.d.trip.id
a.d:confirm(); flush()
assert(not a.d:stats().records[1] and c.d.trip.theirs)
c.d:confirm(); flush("|F|")
assert(not c.d.trip and a.d.trip)
advance(3)
assert(not a.d.trip and #a.d:stats().records==1 and c.d:stats().daily==4)
local ra,rc=a.d:stats().records[1],c.d:stats().records[1]
assert(not a.d:rate(ra,0) and not a.d:rate(ra,6))
assert(a.d:rate(ra,5)); flush("|Y|")
assert(c.d:stats().driver.points==5 and ra.pending==5)
assert(a.d.deleteRecord and a.d:deleteRecord(ra),"delete a completed expense during rating retry")
assert(not a.d:deleteRecord(ra) and not c.d:deleteRecord(rc))
assert(#a.d:ledgerRecords()==0 and c.d:ledgerRecords()[1]==rc)
assert(not ra.city and not ra.fee and not ra.at and not ra.kind)
advance(4)
assert(ra.sent==5 and not a.d:rate(ra,2))
assert(c.d:rate(rc,4)); flush()
a:receive("Other",packet(a,"V",id,"|1"))
a:receive("Second",packet(a,"V",id,"|2"))
a:receive("Second",packet(a,"F",id)); flush()
assert(a.d:stats().rider.points==4 and a.d:stats().rider.votes==1)
assert(a.d:stats().rider.gold==4 and c.d:stats().driver.votes==1 and c.d:stats().driver.trips==1)
assert(c.d:stats().driver.points==5 and c.d:stats().driver.gold==4 and #a.d:ledgerRecords()==0)
print("PASS: deleting an expense keeps both ratings, retry, totals and driver history")
print("PASS: party-only routing, automatic fallback, two-sided completion, lost receipt recovery and one vote per participant")
b:offer("Town",true,3)
c:offer("Town",true,7)
flush()
b.area=12
b.d:publish(); flush()
assert(#a.d:offers("Town",true)==1)
b.area=1413
b.d:publish(); flush()
-- Two users act on the same listing before either sees the withdrawal.
assert(a.d:start(a.d:offers("Town",true)))
assert(e.d:start({e.d.ads["First-Test"]})); flush()
assert(not e.d.trip and b.d.trip.peer=="Rider-Test" and b.d.trip.phase=="incoming")
assert(not b.d:reply({},true) and b.d:advert()=="-")
advance(21)
assert(a.d.trip.peer=="Second-Test" and not b.d.trip)
assert(c.d:reply(c.d.trip,true)); flush()
c.d:confirm(); flush()
a.d:cancel(); flush()
assert(not c.d.trip and #c.d:stats().records==1 and c.d:stats().daily==4)
advance(3)
assert(a.d:start({a.d.ads["First-Test"]})); flush()
b.d:reply(b.d.trip,true); flush()
a.online=false
b.OnEvent(nil,"GROUP_ROSTER_UPDATE")
assert(not b.d.trip and #b.d:stats().records==0)
a.OnEvent(nil,"GROUP_ROSTER_UPDATE")
assert(not a.d.trip and not next(a.d.ads))
print("PASS: portal region, first request wins, timeout retry, cancellation, membership loss and no credit for incomplete trips")

clients,bus={},{}
local user,driver=client("User"),client("Driver")
user.solo,driver.solo=true,true
driver.active,driver.city,driver.portal,driver.fee=true,"Town",true,3
assert(driver.app.setDriverSharing(true))
local function lookup()
    user.probe("Driver")
    flush()
    assert(#user.d:offers("Town",true)==1)
    assert(user.d:start(user.d:offers("Town",true)))
    flush()
    assert(driver.d.trip and driver.d.trip.phase=="incoming")
end
lookup()
assert(not driver.invites)
driver.combat=true
assert(not driver.d:reply(driver.d.trip,true) and not driver.invites)
driver.combat=false
driver.solo=false
assert(not driver.d:reply(driver.d.trip,true) and not driver.invites)
driver.leader,driver.full=true,true
assert(not driver.d:reply(driver.d.trip,true) and not driver.invites)
driver.full=false
driver.solo,driver.failInvite=true,true
assert(driver.d:reply(driver.d.trip,true)); flush("M|")
assert(driver.d.trip.phase=="accepting")
advance(3)
assert(driver.invites==1 and driver.invitee=="User-Test" and driver.d.trip.error)
assert(user.d.trip.phase=="joining" and driver.d.trip.phase=="joining")
user.d:confirm(); driver.d:confirm()
assert(not user.d.trip.mine and not driver.d.trip.mine)
advance(6)
driver.failInvite=false
driver.d:invite()
assert(driver.invites==2 and not driver.d.trip.error)
user.solo,driver.solo=false,false
driver.OnEvent(nil,"GROUP_ROSTER_UPDATE")
user.OnEvent(nil,"GROUP_ROSTER_UPDATE")
assert(driver.d.trip.phase=="matched" and user.d.trip.phase=="matched")
driver.d:invite()
assert(driver.invites==2)
driver.d:confirm();flush();user.d:confirm();flush()
assert(user.d:stats().rider.gold==3 and driver.d:stats().driver.gold==3)
assert(user.d:rate(user.d:stats().records[1],5));flush()
assert(driver.d:stats().driver.points==5)
assert(driver.d:rate(driver.d:stats().records[1],3));flush()
local expense=user.d:ledgerRecords()[1]
assert(expense.received==3 and expense.sent==5)
assert(user.d:deleteRecord(expense))
assert(user.d:stats().rider.votes==1 and user.d:stats().rider.points==3)
assert(driver.d:stats().driver.votes==1 and driver.d:stats().driver.points==5)
assert(#user.d:ledgerRecords()==0 and #driver.d:ledgerRecords()==1)
assert(not user.d:rate(expense,1))
print("PASS: removing a rated trip preserves both participants' votes and points")
user.solo,driver.solo=true,true
lookup()
driver.d:reply(driver.d.trip,true);flush()
advance(46)
assert(not user.d.trip and not driver.d.trip and driver.d:stats().driver.trips==1)
print("PASS: pre-party lookup, explicit driver accept sends invite, combat/leader/capacity guards, retry, roster join, portal, rating and timeout")

clients,bus={},{}
user,driver=client("Visitor"),client("Mage")
driver.solo,user.solo=true,true
driver.active,driver.city,driver.portal,driver.fee=true,"Town",true,3
driver.app.setDriverSharing(true)
local searching=true
user.app.finding=function() return searching end
advance(1)
advance(1)
local list=user.d:offers("Town",true)
assert(#list==1 and list[1].peer=="Mage-Test" and not driver.invites and not user.app.lookup)
assert(user.d:start(list)); flush()
assert(driver.d:reply(driver.d.trip,true)); flush()
assert(driver.invites==1 and driver.invitee=="Visitor-Test")
advance(1)
assert(not user.joined and not driver.joined)
user.solo,driver.solo=false,false
advance(1)
assert(driver.d.trip.phase=="matched" and user.d.trip.phase=="matched")
driver.d:cancel(); flush()
searching=false
driver.app.setDriverSharing(false)
advance(1)
assert(not driver.joined and not user.joined)
user.solo=true
user.channelBlocked=true
searching=true
advance(1);advance(6)
assert(user.app.discoveryStatus:find("연결 불가") and not user.app.discoveryStatus:find("이름 조회"))
print("PASS: unnamed discovery uses only the dedicated temporary channel roster, then invitation, cleanup and blocked-channel handling")

for _,auto in ipairs({false,true}) do
    clients,bus={},{}
    local p,q,twin=client("바람 구름",true,0),client("마법 별빛",true,0),client("마법 달빛",true,0)
    p.solo,q.solo,twin.solo=true,true,true
    for _,mage in ipairs({q,twin}) do
        mage.active,mage.city,mage.portal,mage.fee=true,"Town",true,3
        assert(mage.app.setDriverSharing(true),"registration should not require a realm")
    end
    for _,bad in ipairs({"바람 구름","마법|별빛","마법@별빛","마법\n별빛","마법 별빛 님"}) do
        p.probe(bad)
        assert(#bus==0,"invalid or self lookup")
    end
    if auto then
        p.app.finding=function() return true end
        advance(1);advance(1);advance(1)
    else
        p.probe("  마법 별빛  ")
        flush()
    end
    assert(#p.d:offers("Town",true)==(auto and 2 or 1))
    assert(p.d:start({p.d.ads["마법 별빛"]}));flush()
    assert(q.d.trip and q.d.trip.phase=="incoming" and not twin.d.trip)
    assert(q.d.trip.peer=="바람 구름","complete incoming character name including surname")
    assert(q.d:reply(q.d.trip,true));flush()
    assert(q.invitee=="바람 구름" and q.invites==1)
    p.solo,q.solo,twin.solo=false,false,false
    advance(1)
    assert(p.d.trip.phase=="matched" and q.d.trip.phase=="matched")
    p.d:confirm();flush();q.d:confirm();flush()
    assert(p.d:rate(p.d:stats().records[1],5));flush()
    assert(q.d:stats().driver.points==5 and twin.d:stats().driver.votes==0)
    assert(q.d:ledgerRecords()[1].peer=="바람 구름")
    q:offer("Field",false,0);twin:offer("Field",false,0);flush()
    assert(#p.d:offers("Field",false)==2)
end
print("PASS: regression - regional full names, same first names, lookup, party, invite and ratings")

for _,failure in ipairs({false,2,3}) do
    clients,bus={},{}
    local q=client("Offline",false,failure)
    q.active,q.solo,q.city,q.fee=true,true,"Field",0
    assert(not q.app.setDriverSharing(true))
    assert(not q.probe)
    assert(#bus==0 and not q.app.mapSharing())
end
print("PASS: regression - registration failures disable messaging")

clients,bus={},{}
local rider,provider=client("Passenger"),client("Provider")
provider:offer("Field",false,4);flush()
local function begin()
    assert(rider.d:start(rider.d:offers("Field",false)));flush()
    assert(provider.d:reply(provider.d.trip,true));flush()
end
for _,first in ipairs({rider,provider}) do
    local other=first==rider and provider or rider
    begin()
    first.d:confirm();flush()
    first.d:cancel()
    assert(first.d.trip and first.d.trip.mine,"confirmed side must wait for peer")
    other.d:confirm();flush()
    assert(not rider.d.trip and not provider.d.trip)
    advance(3)
end
assert(rider.d:stats().rider.gold==8 and provider.d:stats().driver.gold==8)
begin()
rider.d:confirm();flush()
provider.d:cancel();flush()
assert(not rider.d.trip and not provider.d.trip and provider.d:stats().driver.gold==8)
print("PASS: regression - final confirmations cannot cross local cancellation")

advance(3)
assert(rider.d:start(rider.d:offers("Field",false)));flush()
local request=provider.d.trip
provider:receive("Passenger",packet(provider,"R",request.id,"|S|Field|4|"));flush()
assert(rider.d.trip and provider.d.trip==request)
provider.d:reply(request,false);flush()
advance(1)
assert(rider.d:start(rider.d:offers("Field",false)));flush()
assert(not rider.d.trip and not provider.d.trip,"cooldown must reply to new request IDs")
advance(2)
begin()
assert(provider.d.trip.phase=="matched")
print("PASS: regression - rapid retry returns a refusal, duplicate request is ignored")

-- A party member and a solo passenger see the same driver before either
-- request arrives. Only the first may take the driver, across both channels.
for _,outsideFirst in ipairs({true,false}) do
    clients,bus={},{}
    local driver,inside,outside=client("Driver"),client("Inside"),client("Outside")
    driver.leader,outside.solo=true,true
    driver:offer("Town",true,3)
    assert(driver.app.setDriverSharing(true))
    outside.probe(driver.name)
    flush()
    local first=outsideFirst and outside or inside
    local second=outsideFirst and inside or outside
    assert(first.d:start(first.d:offers("Town",true)))
    assert(second.d:start(second.d:offers("Town",true)))
    flush()
    local current=driver.d.trip
    assert(current.peer==first.address and current.phase=="incoming" and not second.d.trip)
    assert(#second.d:offers("Town",true)==0 and #driver.d:notifications()==1)
    local function checkBusy(serial,phase)
        local id="777-"..serial
        local packet="R|"..id.."|P|Town|3|1413"
        local prefix=second.solo and "" or "@"..driver.address.."|"
        driver:receive(second.name,prefix..packet,second.solo and "WHISPER" or "PARTY")
        local reply=bus[#bus]
        assert(reply and reply[1]==driver and reply[2]:find("N|"..id,1,true),"extra call must be declined")
        assert(driver.d.trip==current and current.phase==phase and driver.d:advert()=="-")
        assert(driver.requests==1 and #driver.d:notifications()==1)
    end
    checkBusy(1,"incoming")
    assert(driver.d:reply(current,true))
    checkBusy(2,"accepting")
    flush()
    if outsideFirst then
        checkBusy(3,"joining")
        assert(driver.invites==1 and driver.invitee==first.address)
        outside.solo=false
        driver.OnEvent(nil,"GROUP_ROSTER_UPDATE")
        outside.OnEvent(nil,"GROUP_ROSTER_UPDATE")
    end
    checkBusy(4,"matched")
    driver.d:confirm()
    flush()
    checkBusy(5,"matched")
    assert(current.mine and not current.theirs)
    first.d:confirm()
    flush()
    assert(not driver.d.trip and not second.d.trip and driver.requests==1)
    assert(driver.matches==1 and first.matches==1 and second.matches==0)
    assert(#driver.d:ledgerRecords()==1 and driver.d:ledgerRecords()[1].peer==first.address)
    assert(#second.d:offers("Town",true)==1,"only a new request after completion may take the driver")
    assert(second.d:start(second.d:offers("Town",true)))
    flush()
    assert(driver.d.trip.peer==second.address and driver.requests==2)
    print("PASS: one driver between party and solo callers through completion, first "..first.name)
end

-- Real whisper and party handlers, with two riders and two drivers.
for _,remote in ipairs({false,true}) do
    clients,bus={},{}
    local a,b,x,y=client("A"),client("B"),client("X"),client("Y")
    for _,p in ipairs(clients) do p.solo=remote end
    for i,p in ipairs({x,y}) do
        if remote then
            p.active,p.city,p.portal,p.fee=true,"Field",false,i
            assert(p.app.setDriverSharing(true))
            a.probe(p.name); b.probe(p.name)
        else p:offer("Field",false,i) end
    end
    flush()
    local function list(c) return c.d:offers("Field",false) end
    assert(#list(a)==2 and list(a)[1].fee==1)
    assert(a.d:start(list(a)) and b.d:start(list(b)));flush()
    assert(a.d.trip.peer==x.address and b.d.trip.peer==y.address,"busy fallback must skip the first driver")
    assert(x.d.trip.peer==a.address and y.d.trip.peer==b.address and x.requests==1 and y.requests==1)
    assert(#list(a)==0 and #list(b)==0,"cached drivers must withdraw")
    local stale=x.d.trip
    a.d:cancel();flush()
    assert(not x.d.trip and not x.d:reply(stale,true) and #list(b)==1 and list(b)[1].peer==x.address)
    assert(y.d:reply(y.d.trip,true));flush()
    assert(#list(a)==1 and y.d:advert()=="-")
    b.d:cancel();flush()
    assert(not y.d.trip and #list(a)==2)
    advance(3)
    assert(b.d:start({list(b)[1]}));flush()
    assert(#list(a)==1 and x.d:advert()=="-")
    advance(20)
    assert(not b.d.trip and not x.d.trip and #list(a)==2 and #x.d:stats().records==0)
    print("PASS: one-to-one race, fallback, withdrawal, cancel, timeout, availability",remote and "WHISPER" or "PARTY")
end
clients,bus={},{}
do
    local a,b,x=client("A"),client("B"),client("X")
    x:offer("Field",false,1);flush()
    assert(a.d:start(a.d:offers("Field",false)));flush()
    local pending=x.d.trip
    -- Driver must release even if the rider's cancellation never arrives.
    clock=clock+20
    x.OnUpdate(nil,20);flush()
    assert(not x.d.trip and x.d:advert()~="-" and not a.d.trip)
    assert(not x.d:reply(pending,true) and not x.invites)
    advance(3)
    assert(a.d:start(a.d:offers("Field",false)));flush()
    assert(x.d:reply(x.d.trip,true));flush()
    assert(not b.d.ads[x.address])
    a.d:confirm();flush();x.d:confirm();flush()
    assert(b.d.ads[x.address] and not x.d.trip and #x.d:stats().records==1)
    assert(b.d:start(b.d:offers("Field",false)));flush()
    assert(x.d.trip.peer==b.address)
    x.app.setDriverSharing(false);flush()
    assert(not x.d.trip and not b.d.trip and not a.d.ads[x.address])
    print("PASS: release on completion, new rider immediately, pause clears pending request")
end

clients,bus={},{}
do
    local a,b,x=client("A"),client("B"),client("X")
    a.solo,b.solo,x.solo=true,true,true
    x.active,x.city,x.fee=true,"Field",3
    assert(x.app.setDriverSharing(true))
    a.probe("X"); b.probe("X");flush()
    local stale=b.d:offers("Field",false)
    assert(a.d:start(a.d:offers("Field",false)));flush()
    assert(#b.d:offers("Field",false)==0 and not b.d:start(stale))
    assert(x.d.trip.peer==a.address and x.requests==1)
    local request=x.d.trip
    x.d:reply(request,false);flush()
    assert(not a.d.trip and #b.d:offers("Field",false)==1)
    assert(b.d:start(b.d:offers("Field",false)));flush()
    assert(x.d.trip.peer==b.address and not x.d:reply(request,true))
    x.app.setDriverSharing(false);flush()
    assert(not x.d.trip and not b.d.trip and not a.d.ads[x.address])
    a:receive("Unknown","D|S|Field|3||0","WHISPER")
    assert(not next(a.d.ads))
    print("PASS: outside observer withdrawal and restoration, stale button, explicit decline, stop")
end

-- The notification list reuses receipts. Only terminal non-financial notices are stored separately.
clients,bus={},{}
do
    local rider,driver=client("InboxRider"),client("InboxDriver")
    local d=rider.d
    local s=d:stats()
    local legacy={id="old",city="Town",peer="Other",provider=false,kind="P",fee=1,sent=5}
    table.insert(s.records,legacy)
    assert(d:notifications()[1]==legacy)
    driver:offer("Field",false,3);flush()
    local function request()
        assert(d:start(d:offers("Field",false)));flush()
        assert(driver.d:notifications()[1]==driver.d.trip and d:notifications()[1]==d.trip)
    end
    request()
    d:cancel();flush()
    local cancelled=d:notifications()[1]
    assert(cancelled.ended=="cancelled" and not cancelled.matched and not cancelled.fee)
    assert(#d:ledgerRecords()==1 and #driver.d:ledgerRecords()==0 and not d:rate(cancelled,5))
    assert(driver.d:notifications()[1].ended=="cancelled")
    advance(3)
    request()
    assert(driver.d:reply(driver.d.trip,true));flush()
    assert(d:notifications()[1].phase=="matched")
    d:confirm();flush();driver.d:confirm();flush()
    local r=d:ledgerRecords()[1]
    local a=d:notifications()
    assert(#a==3 and a[1]==r and a[2]==cancelled and a[3]==legacy)
    assert(not d:dismissNotice(r) and not driver.d:deleteRecord(driver.d:notifications()[1]))
    assert(d:rate(r,4));flush()
    assert(d:notifications()[1].sent==4 and #d:notifications()==3)
    assert(d:deleteRecord(r) and #d:notifications()==2 and #d:ledgerRecords()==1)
    assert(driver.d:rate(driver.d:ledgerRecords()[1],5));flush()
    assert(#d:notifications()==2 and s.rider.points==5 and driver.d:stats().driver.points==4)
    assert(d:dismissNotice(cancelled) and not d:dismissNotice(cancelled))
    assert(d:notifications()[1]==legacy and s.rider.gold==3 and s.rider.trips==1)
    for i=1,52 do
        advance(3);request();d:cancel();flush()
    end
    assert(#d:notifications()==51 and d:notifications()[51]==legacy and #d:ledgerRecords()==1)
    print("PASS: notification order, legacy receipts, bounded cancellations, synced deletion and late ratings")
end

-- Start alone, join a group, and change the roster without opening the phone.
for _,side in ipairs({"Horde","Alliance"}) do
    clients,bus={},{}
    local other=side=="Alliance" and "Horde" or "Alliance"
    local driver=client("Guide",nil,nil,side)
    local friend=client("Traveler",nil,nil,side)
    local rival=client("Rival",nil,nil,other)
    local unknown=client("Unknown",nil,nil,"Neutral")
    driver.solo=true
    driver.active,driver.city,driver.fee=true,"Field",3
    assert(driver.app.setDriverSharing(true) and not driver.app.mapSharing())
    driver.solo=false
    driver.OnEvent(nil,"GROUP_ROSTER_UPDATE")
    assert(driver.app.mapSharing() and #bus==1,"join while working must publish to a confirmed ally")
    assert(bus[1][3]==friend.address,"no group broadcast to mixed or unresolved factions")
    flush()
    assert(friend.d.ads[driver.address] and not rival.d.ads[driver.address] and not unknown.d.ads[driver.address])
    assert(friend.d:start(friend.d:offers("Field",false)))
    assert(#bus==1 and bus[1][3]==driver.address)
    flush()
    assert(driver.d.trip and driver.d.trip.peer==friend.address and not friend.d.ads[driver.address])
    assert(driver.d:reply(driver.d.trip,true))
    flush()
    assert(friend.matches==1 and driver.matches==1)
    friend.d:cancel()
    flush()
    assert(friend.d.ads[driver.address] and not rival.d.ads[driver.address])
    driver.app.setDriverSharing(false)
    assert(#bus==1 and bus[1][3]==friend.address and bus[1][2]=="G|-")
    flush()
    assert(not friend.d.ads[driver.address])
    driver.solo=true
    driver.OnEvent(nil,"GROUP_ROSTER_UPDATE")
    driver.solo=false
    driver.OnEvent(nil,"GROUP_ROSTER_UPDATE")
    assert(not driver.app.mapSharing() and #bus==0,"off-duty roster events may not restart sharing")
    print("PASS: automatic map on join, confirmed same faction only, withdrawal, no off-duty restart "..side)
end

-- Deliberately deliver wrong-faction traffic on both transports, even when
-- the real client would have dropped it before it reached the addon.
for _,side in ipairs({"Alliance","Horde"}) do
    clients,bus={},{}
    local other=side=="Alliance" and "Horde" or "Alliance"
    local rider,driver,enemy=client("Buyer",nil,nil,side),client("Friend",nil,nil,side),client("Rival",nil,nil,other)
    assert(rider.room==driver.room and rider.room~=enemy.room and rider.prefix~=enemy.prefix)
    for _,p in ipairs(clients) do
        p.solo=true
        p.env.C_Map.GetPlayerMapPosition=function() return {x=.2,y=.4} end
        p.app.viewedRideMap=function() return p.area end
    end
    for _,p in ipairs({driver,enemy}) do
        p.active,p.city,p.portal,p.fee=true,"Town",true,2
        assert(p.app.setDriverSharing(true))
    end
    rider.app.finding=function() return true end
    advance(1);advance(1);advance(1)
    local offers=rider.d:offers("Town",true)
    assert(#offers==1 and offers[1].peer==driver.address and offers[1].faction==side)
    assert(offers[1].pin and offers[1].pin.map==1413)
    enemy:receive(rider.name,"?","WHISPER",rider.prefix)
    enemy:receive(rider.name,"?","WHISPER","WakaoRide2")
    enemy:receive(rider.name,"?","WHISPER",enemy.prefix)
    enemy:receive(rider.name,"L?|1413","WHISPER",enemy.prefix)
    enemy:receive(rider.name,"R|11-1|P|Town|2|1413","WHISPER",enemy.prefix)
    assert(not enemy.d.trip and not enemy.invites and #bus==0,"no reply to a stranger outside the faction channel")
    driver:receive(rider.name,"R|11-2|P|Town|2|1413","WHISPER",enemy.prefix)
    rider:receive(driver.name,"-","WHISPER",enemy.prefix)
    rider:receive(driver.name,"L|-","WHISPER","WakaoRide2")
    assert(not driver.d.trip and rider.d.ads[driver.address].pin)
    rider.d:receive("DISCOVERY",enemy.address,"D|P|Town|1|1413|0",other)
    rider.d:receive("DISCOVERY",enemy.address,"D|P|Town|1|1413|0")
    assert(not rider.d.ads[enemy.address])
    rider.faction="Neutral"
    assert(#rider.d:offers("Town",true)==0 and not rider.d:start(offers))
    advance(1)
    assert(not next(rider.d.ads) and not rider.joined)
    rider.faction=side
    advance(1);advance(1);advance(1)
    assert(rider.d.ads[driver.address] and not rider.d.ads[enemy.address])
    for _,p in ipairs(clients) do p.solo=false end
    rider.OnEvent(nil,"GROUP_ROSTER_UPDATE")
    enemy:offer("Field",false,1);driver:offer("Field",false,2);flush()
    rider:receive(enemy.name,"D|S|Field|1||0","PARTY",rider.prefix)
    assert(not rider.d.ads[enemy.address] and #rider.d:offers("Field",false)==1)
    assert(rider.d:start(rider.d:offers("Field",false)));flush()
    assert(driver.d.trip and not enemy.d.trip)
    driver.d:reply(driver.d.trip,true);flush()
    assert(rider.d.trip.phase=="matched")
    print("PASS: faction separation, solo discovery, coordinates, legacy traffic, stale offers and party calls",side)
end
clients,bus={},{}
do
    local p=client("Unknown",nil,nil,"Neutral")
    p.active,p.city,p.fee,p.solo=true,"Town",2,true
    assert(not p.prefix and not p.app.setDriverSharing(true))
    p.faction=nil
    advance(1)
    assert(not p.joined and not p.prefix and #bus==0)
    p.faction="Horde"
    advance(1)
    assert(p.prefix=="WakaoRide3H" and p.app.setDriverSharing(true))
    print("PASS: unknown faction remains offline until a supported faction is available")
end

-- Destination map requests require an advertised summon and separate permission.
clients,bus={},{}
do
    local rider,driver=client("Guest"),client("Guide")
    rider.solo,driver.solo=true,true
    rider.app.finding=function() return true end
    rider.app.viewedRideMap=function() return 1454,"Town",false,true end
    driver.active,driver.city,driver.portal,driver.fee,driver.area=true,"Town",false,3,1454
    driver.app.destinationMap=function(city) if city=="Town" then return 1454 end end
    local share=false
    driver.app.option=function(key)
        if key=="shareDestination" then return share end
        return true
    end
    driver.env.C_Map.GetPlayerMapPosition=function(id,unit)
        assert(id==1454 and unit=="player")
        return {x=.61,y=.42}
    end
    assert(driver.app.setDriverSharing(true))
    advance(1);advance(1);advance(1)
    local function ad() return rider.d.ads[driver.address] end
    assert(ad() and not ad().pin and ad().requestMap==1454,"local sharing alone cannot grant a destination request")
    share=true
    driver:receive(rider.name,"L?|1454|Field","WHISPER")
    driver:receive(rider.name,"L?|1413|Town","WHISPER")
    assert(#bus==0,"ignore other places and incorrect maps")
    advance(12)
    assert(ad().pin and ad().pin.map==1454 and ad().pin.x==.61 and ad().pin.y==.42)
    share=false
    advance(.5)
    assert(not ad().pin,"withdraw on opt-out")
    share=true
    advance(5)
    assert(ad().pin)
    driver.area=1413
    advance(1)
    assert(not ad().pin,"withdraw on leaving destination")
    driver.area=1454
    advance(5)
    assert(ad().pin and rider.d:start({ad()}))
    flush()
    assert(driver.d.trip and driver.d.trip.phase=="incoming")
    print("PASS: remote summon pin, separate consent, map and destination checks, withdrawal and direct call")
end

-- A correct channel alone must not authorize an opposing destination.
for _,side in ipairs({"Alliance","Horde"}) do
    clients,bus={},{}
    local guest,driver=client("Guest",nil,nil,side),client("Guide",nil,nil,side)
    local own=side=="Horde" and "오그리마" or "스톰윈드"
    local other=side=="Horde" and "스톰윈드" or "오그리마"
    driver:offer(own,false,2);flush()
    local cached=guest.d:offers(own,false)
    assert(#cached==1)
    guest:receive(driver.name,"D|S|"..other.."|1||0")
    assert(not guest.d.ads[driver.address] and not guest.d:start(cached))
    guest.d:receive("DISCOVERY",driver.address,"D|P|"..other.."|1|1413|0",side)
    assert(not guest.d.ads[driver.address] and #guest.d:offers(other,true)==0)
    driver:offer(other,true,2);flush()
    assert(driver.d:advert()=="-" and not driver.app.setDriverSharing(true))
    driver:receive(guest.name,"@Guide-Test|R|777-9|P|"..other.."|2|1413")
    assert(not driver.d.trip and not driver.invites and driver.requests==0)
    driver:offer(own,true,2);flush()
    assert(#guest.d:offers(own,true)==1)
    print("PASS: faction destination on both transports, stale offer, advertisement and request",side)
end
