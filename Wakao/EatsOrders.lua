-- One transaction per character. Discovery never carries a note or an item name.
local _,app=...
local function num(s,max)
    if s and #s<=9 and s:match("^[0-9]+$") and tonumber(s)<=max then return tonumber(s) end
end
local function clean(s,n)
    return type(s)=="string" and #s<=n and not s:find("[|%z\1-\31\127]")
end
local function same(t,p,id) return t and t.peer==p and t.id==id end
local function amount(o,price)
    if o.kind=="F" and not price.negotiable then
        return o.water*price.water+o.bread*price.bread+(o.pickup and 0 or price.delivery)
    end
end
local function foodTitle(w,b)
    return (w>0 and "물 "..w.."개" or "")..(w*b>0 and " + " or "")..(b>0 and "빵 "..b.."개" or "")
end
function app.newEatsOrders(env,db)
    db.ledger=db.ledger or {}
    db.stats=db.stats or {buyer={votes=0,sum=0,count=0},seller={votes=0,sum=0,count=0}}
    db.prices=db.prices or {water=0,bread=0,delivery=0}
    -- Old all-zero defaults were indistinguishable from an explicit free listing.
    local prices=db.prices
    if prices.negotiable==nil then
        prices.negotiable=prices.water==0 and prices.bread==0 and prices.delivery==0
    end
    local m={selling=false,offers={},inbox={},active=db.active,db=db}
    local now,notify=env.now,env.changed
    -- Distinguish simultaneous requests in opposite directions between two characters.
    local tag,name=0,env.me() or ""
    for i=1,#name do tag=(tag*31+name:byte(i))%1000003 end
    local probes,clients,seen,limited={},{},{},{}
    local function send(peer,op,id,...)
        return env.send(peer,table.concat({op,id,...},"|"))
    end
    local function key(p,id) return p.."|"..id end
    local function set(t)
        m.active=t
        db.active=t and t.state~="waiting" and t or nil
    end
    local function record(p,id)
        for _,r in ipairs(db.ledger) do if same(r,p,id) then return r end end
    end
    local function remember(t,done)
        local r={id=t.id,peer=t.peer,seller=t.seller,title=t.title,kind=t.kind,
            price=t.price,water=t.water,bread=t.bread,pickup=t.pickup,done=done,at=now()}
        table.insert(db.ledger,1,r)
        if #db.ledger>200 then table.remove(db.ledger) end
        if done then
            local s=t.seller and db.stats.seller or db.stats.buyer
            s.count=s.count+1
        end
        return r
    end
    local function relay(r)
        if r.final then send(r.peer,r.done and "FIN" or "X",r.id) end
        if r.pending then send(r.peer,"RATE",r.id,r.pending) end
    end
    local function finish(t,done,outbound)
        local r=remember(t,done)
        set(nil)
        if outbound then r.final=true; r.retryAt=now()+4; relay(r) end
        notify("result",r)
    end
    local function dropInbox()
        for _,v in ipairs(m.inbox) do send(v.peer,"NO",v.id) end
        m.inbox={}
    end
    function m:setSelling(enabled)
        self.selling=enabled
        if not enabled then dropInbox() end
    end
    function m:search(order)
        if self.active then return false end
        self.offers={}
        probes={}
        self.searching=order
        return true
    end
    function m:probe(peer)
        if not self.searching or not peer or peer==env.me() or (probes[peer] or 0)>now() then return false end
        probes[peer]=now()+8
        return env.send(peer,"Q")
    end
    function m:quote(peer)
        local a=self.offers[peer]
        if not a or not self.searching or a.exp<=now() or a.zone~=env.zone() then return end
        if self.searching.kind=="F" and a.legacyOtherOnly then return end
        return a,amount(self.searching,a)
    end
    local function request(t,a)
        t.contacts[a.peer]={price=a.price}
        local ok=send(a.peer,"REQ",t.id,t.kind,t.water or 0,t.bread or 0,t.pickup and 1 or 0,
            a.price or "-",t.title,t.note,t.zone)
        if not ok then t.contacts[a.peer]=nil end
        return ok
    end
    local function nextOne(t)
        while #t.queue>0 do
            local a=table.remove(t.queue,1)
            if request(t,a) then t.deadline=now()+20; return true end
        end
    end
    local function closeOthers(t,except)
        for peer in pairs(t.contacts) do
            if peer~=except then send(peer,"X",t.id); t.contacts[peer]=nil end
        end
    end
    function m:start(candidates)
        local o=self.searching
        if self.active or not o or #candidates<1 or #candidates>6 then return false end
        local zone=env.zone()
        if not clean(zone,48) or zone=="" or not clean(o.note,90) or not clean(o.title,60) or o.title=="" then return false end
        local queue,unique={},{}
        for _,a in ipairs(candidates) do
            local v,price=self:quote(a.peer)
            if not v or price~=a.price or unique[a.peer] then return false end
            unique[a.peer]=true
            queue[#queue+1]={peer=a.peer,price=price}
        end
        db.seq=((db.seq or 0)+1)%100000
        local t={id=string.format("%d-%d%05d",now(),tag,db.seq),kind=o.kind,note=o.note,title=o.title,
            water=o.water,bread=o.bread,pickup=o.pickup,zone=zone,state="waiting",contacts={},queue=queue,deadline=now()+120}
        if o.kind=="F" then nextOne(t)
        else
            for _,a in ipairs(queue) do request(t,a) end
            t.queue={}
        end
        if not next(t.contacts) then return false end
        dropInbox()
        set(t)
        self.searching=nil
        notify("order",t)
        return true
    end
    local function declined(t,p)
        t.contacts[p]=nil
        if not next(t.contacts) and not nextOne(t) then
            t.peer=p
            finish(t,false,false)
        else notify("list") end
    end
    function m:select(peer)
        local t=self.active
        if not t or t.state~="waiting" or not t.contacts[peer] or not t.contacts[peer].yes then return end
        t.peer,t.price=peer,t.contacts[peer].price
        closeOthers(t,peer)
        t.state,t.deadline="selecting",now()+15
        t.queue,t.contacts=nil,nil
        set(t)
        send(peer,"PICK",t.id)
        notify("order",t)
    end
    function m:reply(a,yes)
        if self.active then return end
        for i,v in ipairs(self.inbox) do
            if v==a then
                table.remove(self.inbox,i)
                if not yes or v.deadline<=now() or v.zone~=env.zone() or amount(v,db.prices)~=v.price then
                    send(v.peer,"NO",v.id)
                    notify("list")
                    return
                end
                dropInbox()
                v.state="offered"
                set(v)
                self.searching=nil
                send(v.peer,"YES",v.id)
                notify("order",v)
                return
            end
        end
    end
    function m:cancel()
        local t=self.active
        if not t then return end
        if t.seller and t.mine and t.state=="linked" then
            t.cancelRequested=true
            send(t.peer,"STOP",t.id)
            notify("list")
        else
            if not t.peer then closeOthers(t) end
            finish(t,false,t.peer~=nil)
        end
    end
    function m:confirm()
        local t=self.active
        if not t or t.state~="linked" or t.cancelRequested then return end
        t.mine=true
        if not t.seller and t.theirs then finish(t,true,true)
        else send(t.peer,"DONE",t.id); notify("list") end
    end
    function m:rate(r,n)
        if not r or not r.done or r.sent or r.pending or record(r.peer,r.id)~=r
            or type(n)~="number" or n<1 or n>5 or n%1~=0 then return end
        r.retryAt,r.tries=now()+4,0
        r.pending=n
        relay(r)
        notify("list")
    end
    local function receiveRecord(r,op,value)
        if op=="ACK" then r.final=nil
        elseif op=="FIN" or op=="X" or op=="STOP" then
            if op=="STOP" then send(r.peer,r.done and "FIN" or "X",r.id)
            else send(r.peer,"ACK",r.id) end
        elseif op=="RATE" and r.done and value and value:match("^[1-5]$") then
            if not r.received then
                local s=r.seller and db.stats.seller or db.stats.buyer
                r.received=tonumber(value)
                s.votes,s.sum=s.votes+1,s.sum+r.received
            end
            send(r.peer,"RACK",r.id,r.received)
            notify("list")
        elseif op=="RACK" and r.pending and tonumber(value)==r.pending then
            r.sent,r.pending=r.pending,nil
            notify("list")
        elseif op=="DONE" or op=="PICK" then
            send(r.peer,r.done and "FIN" or "X",r.id)
        end
    end
    function m:receive(p,msg)
        if not p or p==env.me() or type(msg)~="string" or #msg>250 or msg:find("[%z\1-\31\127]") then return end
        local t=self.active
        if msg=="Q" then
            if not self.selling or t or (limited[p] or 0)>now() then return end
            limited[p]=now()+2
            clients[p]=now()+140
            local s=db.prices
            send(p,"AD",s.negotiable and 2 or 1,s.water,s.bread,s.delivery,env.zone())
            return
        end
        local f={}
        for v in (msg.."|"):gmatch("([^|]*)|") do f[#f+1]=v end
        local op,id=f[1],f[2]
        if op=="AD" and #f==6 and (probes[p] or 0)>now() and self.searching then
            local w,b,d=num(f[3],9999),num(f[4],9999),num(f[5],9999)
            if w and b and d and (id=="1" or id=="0" or id=="2") and clean(f[6],48) then
                self.offers[p]={legacyOtherOnly=id=="0",negotiable=id=="2",water=w,bread=b,delivery=d,zone=f[6],exp=now()+35}
                notify("list")
            end
            return
        end
        if not id or #id>25 or not id:match("^[0-9]+%-[0-9]+$") then return end
        local r=record(p,id)
        if r then receiveRecord(r,op,f[3]); return end
        if op=="REQ" and #f==10 then
            if (clients[p] or 0)<=now() or seen[key(p,id)] then return end
            local w,b=num(f[4],200),num(f[5],200)
            if not w or not b or not clean(f[8],60) or not f[8]:find("[^ ]") or not clean(f[9],90) or not f[6]:match("^[01]$") then return end
            local a={id=id,peer=p,seller=true,kind=f[3],water=w,bread=b,pickup=f[6]=="1",
                title=f[8],note=f[9],zone=f[10],deadline=now()+125}
            if (limited["req"..p] or 0)>now() then return send(p,"NO",id) end
            limited["req"..p]=now()+3
            seen[key(p,id)]=now()+180
            a.price=amount(a,db.prices)
            if a.kind=="F" then
                if w+b==0 or a.title~=foodTitle(w,b) or f[7]~=tostring(a.price or "-") then return send(p,"NO",id) end
            elseif a.kind~="O" or w+b~=0 or a.pickup or f[7]~="-" then return end
            if not self.selling or t or a.zone=="" or a.zone~=env.zone() or #self.inbox>=4 then return send(p,"NO",id) end
            table.insert(self.inbox,a)
            notify("incoming",a)
            return
        end
        if #f~=2 then return end
        if op=="X" then
            seen[key(p,id)]=now()+180
            for i,a in ipairs(self.inbox) do
                if same(a,p,id) then table.remove(self.inbox,i); notify("list"); break end
            end
            send(p,"ACK",id)
        end
        if not t or t.id~=id then return end
        if t.state=="waiting" and t.contacts[p] then
            if op=="YES" then
                t.contacts[p].yes=true
                if t.kind=="F" then self:select(p) else notify("list") end
            elseif op=="NO" or op=="X" then declined(t,p) end
            return
        end
        if not same(t,p,id) then return end
        if op=="X" or (op=="STOP" and not t.seller) or (op=="NO" and t.state=="selecting") then
            finish(t,false,op=="STOP")
        elseif op=="PICK" and t.seller and (t.state=="offered" or t.state=="linked") then
            if t.state=="offered" then t.state="linked"; set(t); notify("order",t) end
            send(p,"LINK",id)
        elseif op=="LINK" and t.state=="selecting" then
            t.state,t.contacts,t.queue="linked",nil,nil
            set(t)
            notify("order",t)
        elseif op=="DONE" and t.state=="linked" then
            t.theirs=true
            if t.mine and not t.seller then finish(t,true,true) else notify("list") end
        elseif op=="FIN" and t.seller and t.mine and t.state=="linked" then
            finish(t,true,false)
            send(p,"ACK",id)
        end
    end
    function m:retry(r)
        if record(r.peer,r.id)==r then
            r.tries,r.retryAt=0,now()+4
            relay(r)
        end
    end
    local retry=0
    function m:tick()
        local time=now()
        for _,cache in ipairs({clients,probes,limited,seen}) do
            for k,v in pairs(cache) do if v<=time then cache[k]=nil end end
        end
        for p,a in pairs(self.offers) do if a.exp<=time then self.offers[p]=nil; notify("list") end end
        for i=#self.inbox,1,-1 do
            if self.inbox[i].deadline<=time then table.remove(self.inbox,i); notify("list") end
        end
        local t=self.active
        if t and t.state~="linked" and time>=t.deadline then
            if t.state=="waiting" then
                closeOthers(t)
                if not nextOne(t) then finish(t,false,false) else notify("list") end
            else self:cancel() end
            return
        end
        if time<retry then return end
        retry=time+5
        if t then
            if t.state=="selecting" then send(t.peer,"PICK",t.id)
            elseif t.state=="offered" then send(t.peer,"YES",t.id)
            elseif (t.cancelRequested or t.mine) and time>=(t.pingAt or 0) then
                send(t.peer,t.cancelRequested and "STOP" or "DONE",t.id)
                t.interval=math.min((t.interval or 3)*2,60)
                t.pingAt=time+t.interval
            end
        end
        for _,r in ipairs(db.ledger) do
            if (r.final or r.pending) and time>=(r.retryAt or 0) and (r.tries or 0)<5 then
                r.tries=(r.tries or 0)+1
                r.retryAt=time+math.min(60,4*2^r.tries)
                relay(r)
            end
        end
    end
    return m
end
