-- Lua 5.1. Simulated clients use independent stores and only addressed addon whispers.
local clock,bus,users=1800000000,{},{}
local function client(name)
    local c={name=name,db={},zone="가젯잔",alerts=0}
    users[name]=c
    local env=setmetatable({}, {__index=_G})
    local function forbidden() error("party/raid API or public chat touched") end
    env.InviteUnit,env.SendChatMessage,env.IsInRaid,env.IsInGroup=forbidden,forbidden,forbidden,forbidden
    env.C_PartyInfo={InviteUnit=forbidden}
    env.GetTime=function() return clock end
    env.GetChannelName=function(n) assert(n=="WakaoEatsQueue"); if c.joined then return 8,n end end
    env.JoinTemporaryChannel=function(n) assert(n=="WakaoEatsQueue"); c.joined=true end
    env.LeaveChannelByName=function(n) assert(n=="WakaoEatsQueue"); c.joined=false end
    env.GetNumDisplayChannels=function() return 1 end
    env.GetChannelDisplayInfo=function() return "WakaoEatsQueue",false,false,8,3 end
    env.GetChannelRosterInfo=function(_,i)
        local s=({"A","B","C"})[i]
        if users[s].joined then return s end
    end
    local app={}
    for _,f in ipairs({"Discovery","EatsOrders"}) do
        setfenv(assert(loadfile("Wakao/"..f..".lua")),env)("Wakao",app)
    end
    function c:login()
        self.m=app.newEatsOrders({
            now=env.GetTime,zone=function() return c.zone end,me=function() return name end,
            send=function(p,msg)
                assert(users[p] and p~=name and #msg<=250)
                bus[#bus+1]={name,p,msg}
                return true
            end,
            changed=function(event,r)
                if event=="incoming" then c.alerts=c.alerts+1 end
                if event=="result" then c.result=r end
            end},self.db)
        if name~="A" then self.m:setSelling(true) end
        self.dir=app.makeDirectory(function(p) return self.m:probe(p) end,function() return name end,"WakaoEatsQueue",{})
    end
    c:login()
    return c
end
local function pump(drop)
    local i=0
    while #bus>0 do
        local p=table.remove(bus,1)
        i=i+1; assert(i<100,"unexpected loop")
        if not drop or not p[3]:match(drop) then users[p[2]].m:receive(p[1],p[3]) end
    end
end
local function step(n,drop)
    clock=clock+n
    for _,c in pairs(users) do c.m:tick() end
    pump(drop)
end
local a,b,c=client("A"),client("B"),client("C")
local other={kind="O",title="상급 치유 물약 10개",note="은행 앞"}
local food={kind="F",title="물 20개 + 빵 10개",note="",water=20,bread=10}
local function candidate(s)
    local v,p=a.m:quote(s.name)
    assert(v)
    return {peer=s.name,price=p}
end
local function lookup(order)
    step(10)
    assert(a.m:search(order))
    assert(a.m:probe("B") and a.m:probe("C"))
    pump()
end
a.m:search(other)
for i=1,5 do
    clock=clock+1
    b.dir(true,false); c.dir(true,false); a.dir(false,true)
    pump()
end
assert(a.m:start({candidate(b),candidate(c)}))
a.dir(false,false)
assert(not a.joined)
local req=bus[1][3]
pump()
b.m:receive("A",req)
assert(#b.m.inbox==1 and b.alerts==1 and c.alerts==1)
b.m:reply(b.m.inbox[1],true); c.m:reply(c.m.inbox[1],true); pump()
local id=a.m.active.id
a.m:receive("C","FIN|"..id)
assert(a.m.active.state=="waiting")
a.m:select("C");a.m:select("B");pump("^LINK")
assert(not b.m.active and a.m.active.state=="selecting")
step(6)
assert(a.m.active.peer=="C" and a.m.active.state=="linked" and c.m.active.state=="linked")
a.m:receive("B","DONE|"..id)
assert(not a.m.active.theirs)
c.m:confirm();pump()
assert(not c.result and not a.result)
a.m:confirm();pump("^FIN")
assert(a.result.done and c.m.active)
c:login()
assert(c.m.active.mine)
step(6)
assert(c.result.done and c.db.stats.seller.count==1 and not c.result.price)
c.m:receive("A","FIN|"..id);pump()
assert(c.db.stats.seller.count==1 and a.db.stats.buyer.count==1)
a.m:rate(a.result,5);pump("^RACK")
assert(a.result.pending==5 and c.db.stats.seller.votes==1)
step(6)
assert(a.result.sent==5)
a.m:rate(a.result,1);c.m:rate(c.result,4);pump()
c.m:receive("A","RATE|"..id.."|2")
a.m:receive("B","RATE|"..id.."|5")
pump()
assert(c.db.stats.seller.sum==5 and a.db.stats.buyer.sum==4)
print("PASS: dedicated discovery, two non-party sellers, single selection, lost link/result/rating, relog, one vote")
b.db.prices={water=2,bread=3,delivery=10}
lookup(food)
assert(candidate(c).price==nil)
assert(candidate(b).price==80)
food.pickup=true
assert(candidate(b).price==70)
food.pickup=false
local offer=candidate(b)
assert(a.m:start({offer}))
b.db.prices.water=3
pump()
assert(not a.m.active and #b.m.inbox==0)
b.db.prices.water=2
lookup(food)
assert(a.m:start({candidate(b)}));pump()
b.m:reply(b.m.inbox[1],true);pump()
assert(a.m.active.state=="linked" and b.m.active.state=="linked")
a.m:confirm();pump();b.m:confirm();pump()
assert(b.result.done and b.result.price==80 and b.db.stats.seller.count==1)
local buyerCount=a.db.stats.buyer.count
step(10)
a:login()
assert(b.db.stats.seller.count==1 and a.db.stats.buyer.count==buyerCount)
print("PASS: completion counts persist without counting duplicate confirmation")
print("PASS: delivery/pickup quotes, price change rejected and both confirmations")
lookup(other)
assert(a.m:start({candidate(b)}));pump()
b.m:reply(b.m.inbox[1],true);pump()
a.m:select("B");pump()
b.m:confirm();pump()
b.m:cancel();pump()
assert(not b.result.done and not a.result.done and not a.m.active and not b.m.active)
a.m:rate(a.result,5);pump()
assert(not a.result.pending and b.db.stats.seller.count==1 and a.db.stats.buyer.count==buyerCount)
c.zone="다른 지역"
lookup(other)
assert(not a.m:quote("C"))
assert(a.m:start({candidate(b)}));pump()
step(126)
assert(not a.m.active and #b.m.inbox==0)
print("PASS: seller cancellation after one confirmation, no credit, different zone, unanswered expiry")
c.zone=a.zone
-- An unpriced player can receive a food order without enabling sales.
lookup(food)
assert(a.m:start({candidate(c),candidate(b)}));pump()
assert(#b.m.inbox==0 and #c.m.inbox==1)
c.m:reply(c.m.inbox[1],false);pump()
assert(#b.m.inbox==1)
a.m:cancel();pump()
assert(#b.m.inbox==0)
lookup(food)
assert(a.m:start({candidate(c),candidate(b)}));pump()
step(21)
assert(#b.m.inbox==1 and #c.m.inbox==0)
a.m:cancel();pump()
assert(#b.m.inbox==0 and not a.m.active)
print("PASS: automatic order, refusal/timeout fallback and cancel stops queue")

lookup(other)
assert(a.m:start({candidate(b)}));pump()
b.m:reply(b.m.inbox[1],true);pump()
a.m:select("B")
pump("^LINK")
a:login()
assert(a.m.active.state=="selecting")
step(5)
assert(a.m.active.state=="linked")
b.m:confirm()
pump()
a.m:confirm()
pump("^FIN")
b.m:cancel()
pump()
assert(b.result.done and a.result.done)
assert(not b.m.active and not a.m.active)
print("PASS: reload mid-selection and final transaction wins over late seller cancel")

lookup(other)
assert(a.m:start({candidate(b)}))
local delayed=table.remove(bus,1)
a.m:cancel()
pump()
b.m:receive(delayed[1],delayed[3])
assert(#b.m.inbox==0)
local alerts=b.alerts
b.m:receive("A","REQ|11-2|O|0|0|0|-| |내용|가젯잔")
b.m:receive("A","REQ|11-3|O|0|0|0|-|품목|내용|필드|가젯잔")
b.m:receive("A","REQ|11-4|O|0|0|0|-|품목|내용\n|가젯잔")
b.m:receive("A","REQ|11-5|O|0|0|0|-|"..string.rep("a",61).."||가젯잔")
assert(b.alerts==alerts)
print("PASS: cancel outruns request, empty/spoofed/oversized fields rejected")
