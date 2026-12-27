-- Lua 5.1. Four isolated addon clients on a queued PARTY bus; no game or network required.
local clock,bus,clients=0,{},{}
local function client(name)
    local c={name=name,online=true,area=1413,sounds=0}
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
    env.UnitFullName=function(token) return unit(token).name,"Test" end
    env.C_Map={GetBestMapForUnit=function() return c.area end}
    env.CreateFrame=function()
        return {RegisterEvent=function() end,SetScript=function(_,k,fn) c[k]=fn end}
    end
    env.C_ChatInfo={
        RegisterAddonMessagePrefix=function(key) return key=="WakaoRide2" end,
        SendAddonMessage=function(k,msg,channel,target)
            if channel=="WHISPER" then
                assert(target and #msg<=255)
                bus[#bus+1]={c,msg,target}
                return 0
            end
            assert(not c.solo and channel=="PARTY" and #msg<=255 and c.online and not c.raid and not c.instance)
            bus[#bus+1]={c,msg}
            return 0
        end,
    }
    env.GetChannelName=function(name)
        assert(name=="WakaoTQueue")
        if c.joined then return 7,name end
        return 0
    end
    env.JoinTemporaryChannel=function(name)
        assert(name=="WakaoTQueue")
        if not c.channelBlocked then c.joined=true end
    end
    env.LeaveChannelByName=function(name)
        assert(name=="WakaoTQueue")
        c.joined=false
    end
    env.GetNumDisplayChannels=function() return 2 end
    env.GetChannelDisplayInfo=function(row)
        if row==1 then return "General",false,false,1,100 end
        return "WakaoTQueue",false,false,7,#clients
    end
    env.C_ChatInfo.GetChannelRosterInfo=function(row,index)
        assert(row==2,"never look at a public channel")
        local who=clients[index]
        return who.joined and who.name or nil
    end
    local app={option=function() return true end,onIncomingCall=function() c.sounds=c.sounds+1 end}
    for _,file in ipairs({"Dispatch","Discovery","Party"}) do
        setfenv(assert(loadfile("Wakao/"..file..".lua")),env)("Wakao",app)
    end
    app.partyNetwork({Town=1,Field=2},function()
        if c.active then return c.city,c.portal,c.fee.." 골드" end
    end,{Town=true})
    c.d,c.app=app.dispatch,app
    function c:offer(city,portal,fee)
        self.active,self.city,self.portal,self.fee=true,city,portal,fee
        if not app.mapSharing() then app.toggleMapSharing() else self.d:publish() end
    end
    function c:receive(from,msg,channel)
        self.OnEvent(nil,"CHAT_MSG_ADDON","WakaoRide2",msg,channel or "PARTY",from)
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
                        if packet[3]==c.name.."-Test" then c:receive(packet[1].name,packet[2],"WHISPER") end
                    elseif not c.solo then c:receive(packet[1].name,packet[2]) end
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
assert(a.d.trip.position==1 and b.sounds==1 and #c.d.queue==0)
local id=a.d.trip.id
a:receive("Other",packet(a,"A",id))
assert(a.d.trip.phase=="waiting")
b:receive("Rider",packet(b,"R",id,"|S|Field|2|"))
assert(#b.d.queue==1 and b.sounds==1)
b.d:reply(b.d.queue[1],false); flush()
assert(a.d.trip.peer=="Second-Test" and #c.d.queue==1)
assert(c.d:reply(c.d.queue[1],true)); flush()
assert(c.d.trip.phase=="matched" and a.d.trip.phase=="matched")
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
advance(4)
assert(ra.sent==5 and not a.d:rate(ra,2))
assert(c.d:rate(rc,4)); flush()
a:receive("Other",packet(a,"V",id,"|1"))
a:receive("Second",packet(a,"V",id,"|2"))
a:receive("Second",packet(a,"F",id)); flush()
assert(a.d:stats().rider.points==4 and a.d:stats().rider.votes==1)
assert(a.d:stats().rider.gold==4 and c.d:stats().driver.votes==1 and c.d:stats().driver.trips==1)
print("PASS: party-only routing, automatic fallback, two-sided completion, lost receipt recovery and one vote per participant")
b:offer("Town",true,3)
c:offer("Town",true,7)
flush()
b.area=12
b.d:publish(); flush()
assert(#a.d:offers("Town",true)==1)
b.area=1413
b.d:publish(); flush()
assert(a.d:start(a.d:offers("Town",true))); flush()
assert(e.d:start({e.d.ads["First-Test"]})); flush()
assert(#b.d.queue==2 and e.d.trip.position==2)
assert(not b.d:reply(b.d.queue[2],true))
e.d:cancel(); flush(); assert(#b.d.queue==1)
advance(21)
assert(a.d.trip.peer=="Second-Test" and #b.d.queue==0)
assert(c.d:reply(c.d.queue[1],true)); flush()
c.d:confirm(); flush()
a.d:cancel(); flush()
assert(not c.d.trip and #c.d:stats().records==1 and c.d:stats().daily==4)
advance(3)
assert(a.d:start({a.d.ads["First-Test"]})); flush()
b.d:reply(b.d.queue[1],true); flush()
a.online=false
b.OnEvent(nil,"GROUP_ROSTER_UPDATE")
assert(not b.d.trip and #b.d:stats().records==0)
a.OnEvent(nil,"GROUP_ROSTER_UPDATE")
assert(not a.d.trip and not next(a.d.ads))
print("PASS: portal region, FIFO, timeout retry, cancellation, membership loss and no credit for incomplete trips")

clients,bus={},{}
local user,driver=client("User"),client("Driver")
user.solo,driver.solo=true,true
driver.active,driver.city,driver.portal,driver.fee=true,"Town",true,3
assert(driver.app.allowOutside(true))
local function lookup()
    user.app.lookup("Driver")
    flush()
    assert(#user.d:offers("Town",true)==1)
    assert(user.d:start(user.d:offers("Town",true)))
    flush()
    assert(#driver.d.queue==1)
end
lookup()
assert(not driver.invites)
driver.combat=true
assert(not driver.d:reply(driver.d.queue[1],true) and not driver.invites)
driver.combat=false
driver.solo=false
assert(not driver.d:reply(driver.d.queue[1],true) and not driver.invites)
driver.leader,driver.full=true,true
assert(not driver.d:reply(driver.d.queue[1],true) and not driver.invites)
driver.full=false
driver.solo,driver.failInvite=true,true
assert(driver.d:reply(driver.d.queue[1],true)); flush("M|")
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
user.solo,driver.solo=true,true
lookup()
driver.d:reply(driver.d.queue[1],true);flush()
advance(46)
assert(not user.d.trip and not driver.d.trip and driver.d:stats().driver.trips==1)
print("PASS: pre-party lookup, explicit driver accept sends invite, combat/leader/capacity guards, retry, roster join, portal, rating and timeout")

clients,bus={},{}
user,driver=client("Visitor"),client("Mage")
driver.solo,user.solo=true,true
driver.active,driver.city,driver.portal,driver.fee=true,"Town",true,3
driver.app.allowOutside(true)
local searching=true
user.app.finding=function() return searching end
advance(1)
advance(1)
local list=user.d:offers("Town",true)
assert(#list==1 and list[1].peer=="Mage-Test" and not driver.invites)
assert(user.d:start(list)); flush()
assert(driver.d:reply(driver.d.queue[1],true)); flush()
assert(driver.invites==1 and driver.invitee=="Visitor-Test")
advance(1)
assert(not user.joined and not driver.joined)
user.solo,driver.solo=false,false
advance(1)
assert(driver.d.trip.phase=="matched" and user.d.trip.phase=="matched")
driver.d:cancel(); flush()
searching=false
driver.app.allowOutside(false)
advance(1)
assert(not driver.joined and not user.joined)
user.solo=true
user.channelBlocked=true
searching=true
advance(1);advance(6)
assert(user.app.discoveryStatus:find("연결 불가"))
print("PASS: unnamed discovery uses only the dedicated temporary channel roster, then invitation, cleanup and blocked-channel handling")
