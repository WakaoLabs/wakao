-- Discovery and invitation handshake precede membership. Trips run in a normal party only.
local _,app=...
local prefix="WakaoRide2"
local function party()
    return IsInGroup and IsInGroup() and not IsInRaid() and not IsInGroup(LE_PARTY_CATEGORY_INSTANCE or 2)
end
local function canonical(name)
    if not name then return end
    if not name:find("-",1,true) then
        local _,realm=UnitFullName("player")
        name=name.."-"..(realm and realm~="" and realm or GetNormalizedRealmName())
    end
    return (name:gsub("%s",""))
end
local function identity(unit)
    local name,realm=UnitFullName(unit)
    if name then return canonical(name..(realm and realm~="" and "-"..realm or "")) end
end
local function member(name)
    if not party() then return end
    for i=1,4 do
        local unit="party"..i
        if UnitExists(unit) and identity(unit)==name then return unit end
    end
end
local function account()
    local id=UnitGUID and UnitGUID("player") or identity("player")
    if not id then return end
    local function empty() return {trips=0,gold=0,points=0,votes=0} end
    WakaoDB.rides=WakaoDB.rides or {}
    if not WakaoDB.rides[id] then
        WakaoDB.rides[id]={records={},driver=empty(),rider=empty()}
    end
    return WakaoDB.rides[id]
end
function app.partyNetwork(valid,driver,portals)
    local chat=C_ChatInfo
    local ready=chat and chat.RegisterAddonMessagePrefix and chat.SendAddonMessage and UnitFullName
        and GetNormalizedRealmName and chat.RegisterAddonMessagePrefix(prefix)
    local sharing=false
    local contacts,queries,answered,automatic={},{},{},{}
    local env={}
    env.member=member
    env.now=function() return GetTime() end
    env.wall=function() return GetServerTime and GetServerTime() or time() end
    env.db=account
    env.me=function() return identity("player") end
    env.sharing=function() return sharing and app.option("allowSharing","taxi") and party() end
    env.available=function(a)
        if a.external then return not IsInGroup() end
        return member(a.peer)
    end
    env.allowed=function(t)
        if t.external then return app.recruiting and (answered[t.peer] or 0)>GetTime() end
        return env.sharing() and member(t.peer)
    end
    env.blocked=function()
        if InCombatLockdown and InCombatLockdown() then return "전투가 끝나면 다시 초대하세요." end
        if IsInGroup() then
            if not party() then return "일반 파티에서만 초대할 수 있어요." end
            if GetNumGroupMembers()>=5 then return "파티가 가득 찼어요." end
            if not UnitIsGroupLeader("player") then return "파티장만 초대할 수 있어요." end
        end
        if not (C_PartyInfo and C_PartyInfo.InviteUnit or InviteUnit) then return "파티 초대 기능을 사용할 수 없어요." end
    end
    env.invite=function(peer)
        local reason=env.blocked()
        if reason then return reason end
        local invite=C_PartyInfo and C_PartyInfo.InviteUnit or InviteUnit
        local ok,result=pcall(invite,peer)
        if not ok or result==false then return "초대가 전송되지 않았어요. 다시 초대하세요." end
    end
    env.valid=function(city,kind,fee)
        return valid[city] and (kind=="S" or (kind=="P" and portals[city] and fee>0))
    end
    env.area=function()
        local id=C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
        return id and tostring(id) or ""
    end
    env.distance=function(peer)
        local unit=member(peer)
        if not unit or not C_Map or not C_Map.GetPlayerMapPosition then return end
        local id=tonumber(env.area())
        if not id then return end
        local a,b=C_Map.GetPlayerMapPosition(id,"player"),C_Map.GetPlayerMapPosition(id,unit)
        if a and b and a.x and a.y and b.x and b.y then return (a.x-b.x)^2+(a.y-b.y)^2 end
    end
    env.working=function() return driver()~=nil end
    env.offer=function()
        if not env.sharing() and not app.recruiting then return end
        local city,portal,price=driver()
        local fee=price and tonumber(price:match("^%d+"))
        local kind=portal and "P" or "S"
        if not fee or not env.valid(city,kind,fee) then return end
        local area=portal and env.area() or ""
        if portal and area=="" then return end
        return {city=city,kind=kind,fee=fee,area=area}
    end
    local function transmit(msg,channel,target)
        if not ready or #msg>255 then return false end
        local ok,result=pcall(chat.SendAddonMessage,prefix,msg,channel,target)
        local success=Enum and Enum.SendAddonMessageResult and Enum.SendAddonMessageResult.Success or 0
        return ok and result~=false and (type(result)~="number" or result==success)
    end
    env.send=function(peer,msg)
        if peer and not member(peer) then
            if (contacts[peer] or 0)<=GetTime() then return false end
            return transmit(msg,"WHISPER",peer)
        end
        if not party() then return false end
        if peer then msg="@"..peer.."|"..msg end
        return transmit(msg,"PARTY")
    end
    env.changed=function(event,t)
        if event=="incoming" then app.onIncomingCall() end
        if app.onDispatch then app.onDispatch(event,t) end
    end
    local d=app.newDispatch(env)
    app.dispatch=d
    app.allowOutside=function(enable)
        if not ready then return false end
        app.recruiting=enable and ready and env.working() or false
        if not app.recruiting then answered={}; d:tick() end
        return app.recruiting
    end
    app.lookup=function(name,auto)
        if not ready then return "애드온 통신을 사용할 수 없어요." end
        if IsInGroup() then return "기존 파티에 속해 있어요. 파티 기사 목록을 이용하세요." end
        name=name:match("^%s*(.-)%s*$")
        if name=="" or #name>80 or name:find("[%s%c|@]") or name:find("%-%-") or name:match("^%-") or name:match("%-$") then
            return "캐릭터명 또는 캐릭터명-서버를 입력하세요."
        end
        local peer=canonical(name)
        if peer==env.me() then return "자신에게 호출할 수 없어요." end
        if (queries[peer] or 0)>GetTime() then
            if not auto then automatic[peer]=nil end
            return "응답을 기다리고 있어요."
        end
        if auto and d.ads[peer] and d.ads[peer].untilTime>GetTime()+12 then return end
        automatic[peer]=auto
        queries[peer]=GetTime()+8
        if not transmit("?","WHISPER",peer) then queries[peer]=nil; return "조회 메시지를 보낼 수 없어요." end
        if auto then return true end
        return "기사 응답을 기다리고 있어요."
    end
    local directory,leave
    if app.makeDirectory and ready then
        directory,leave=app.makeDirectory(function(name)
            return app.lookup(name,true)==true
        end,env.me)
    end
    local function whisper(peer,msg)
        if peer==env.me() then return end
        if msg=="?" then
            if not app.recruiting or not env.working() or member(peer) or env.blocked() then return end
            if (answered[peer] or 0)>GetTime()+56 then return end
            answered[peer]=GetTime()+60
            contacts[peer]=GetTime()+90
            transmit(d:advert(),"WHISPER",peer)
        elseif (msg:sub(1,2)=="D|" or msg=="-") and (queries[peer] or 0)>GetTime() then
            queries[peer]=nil
            contacts[peer]=GetTime()+90
            d:receive("DISCOVERY",peer,msg)
            env.changed(automatic[peer] and "found" or "lookup",d.ads[peer])
            automatic[peer]=nil
        elseif (contacts[peer] or 0)>GetTime() then
            d:receive("OUTSIDE",peer,msg)
        end
    end
    app.mapSharing=function() return sharing end
    local function toggle()
        sharing=not sharing and ready and party() and app.option("allowSharing","taxi") or false
        if not sharing then d:tick() end
        d:publish()
    end
    if ready then app.toggleMapSharing=toggle end
    local net=CreateFrame("Frame","WakaoMapChannel")
    local elapsed=0
    net:RegisterEvent("GROUP_ROSTER_UPDATE")
    net:RegisterEvent("ZONE_CHANGED_NEW_AREA")
    net:RegisterEvent("PLAYER_LOGOUT")
    if ready then net:RegisterEvent("CHAT_MSG_ADDON") end
    net:SetScript("OnEvent",function(_,event,k,msg,ch,sender)
        if event=="PLAYER_LOGOUT" then
            if leave then leave() end
            sharing=false
            d:stop(true)
            if d.trip then d:cancel() end
        elseif event=="GROUP_ROSTER_UPDATE" then
            if not WakaoDB then return end
            for peer,a in pairs(d.ads) do if not env.available(a) then d.ads[peer]=nil end end
            if not party() and sharing then sharing=false; d:publish() end
            if d.trip and d.trip.phase=="waiting" and d.trip.external and IsInGroup() and not member(d.trip.peer) then
                d:cancel()
            end
            d:tick()
        elseif event=="ZONE_CHANGED_NEW_AREA" then
            if sharing then toggle() end
            if app.recruiting then app.allowOutside(false) end
        elseif k==prefix and ch=="WHISPER" and sender and type(msg)=="string" then
            whisper(canonical(sender),msg)
        elseif k==prefix and ch=="PARTY" and party() and sender and type(msg)=="string" then
            local peer=canonical(sender)
            if not member(peer) then return end
            if msg:sub(1,1)=="@" then
                local target,packet=msg:match("^@([^|]+)|(.+)$")
                if target==env.me() then d:receive("DIRECT",peer,packet) end
            else
                d:receive("PARTY",peer,msg)
            end
        end
    end)
    net:SetScript("OnUpdate",function(_,dt)
        elapsed=elapsed+dt
        if elapsed<.5 or not WakaoDB then return end
        elapsed=0
        for name,untilTime in pairs(queries) do
            if untilTime<=GetTime() then
                if not automatic[name] then env.changed("lookupTimeout") end
                queries[name],automatic[name]=nil,nil
            end
        end
        for name,untilTime in pairs(answered) do if untilTime<=GetTime() then answered[name]=nil end end
        for name,untilTime in pairs(contacts) do if untilTime<=GetTime() then contacts[name]=nil end end
        if directory then
            local search=not d.trip and not IsInGroup() and app.finding and app.finding()
            directory(app.recruiting and env.working() and not d.trip,search)
        end
        if app.recruiting and not env.working() then app.allowOutside(false) end
        if sharing and (not env.sharing() or not env.working()) then toggle() end
        d:tick()
    end)
    local function peer(unit)
        if not ready or not UnitExists(unit) then return end
        local a=d.ads[identity(unit)]
        if a and a.untilTime>GetTime() then return a end
    end
    return ready,peer,party
end
