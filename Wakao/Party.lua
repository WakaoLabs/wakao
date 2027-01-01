-- Discovery and invitation handshake precede membership. Trips run in a normal party only.
local _,app=...
-- Old, unscoped messages are deliberately incompatible with these routes.
local routes={
    Alliance={prefix="WakaoRide3A",channel="WakaoTAlliance"},
    Horde={prefix="WakaoRide3H",channel="WakaoTHorde"},
}
local function party()
    return IsInGroup and IsInGroup() and not IsInRaid() and not IsInGroup(LE_PARTY_CATEGORY_INSTANCE or 2)
end
-- Forever addresses include the surname. It is not a realm suffix.
local separator=Constants and Constants.CharacterNameSeparatorConsts
    and Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR
local function regional()
    if RegionalUniqueNamesEnabled then return RegionalUniqueNamesEnabled() end
    return separator~=nil
end
local function canonical(name)
    if not name or name=="" then return end
    if regional() then return name end
    if not name:find("-",1,true) then
        local _,realm=UnitFullName("player")
        if not realm or realm=="" then realm=GetNormalizedRealmName and GetNormalizedRealmName() end
        if realm and realm~="" then name=name.."-"..realm end
    end
    return (name:gsub("%s",""))
end
local function identity(unit)
    if regional() then
        local read=UnitNameUnmodified or UnitFullName or UnitName
        local first,last=read(unit)
        if not first or first=="" then return end
        local sep=separator or " "
        if not last or last=="" or first:find(sep,1,true) then return first end
        return first..sep..last
    end
    local name,realm=UnitFullName(unit)
    if name then return canonical(name..(realm and realm~="" and "-"..realm or "")) end
end
function app.playerName()
    if regional() then return identity("player") end
    return UnitName("player")
end
-- Both apps use the same Forever name format and registration result codes.
app.addressOf=identity
app.canonicalAddress=canonical
local function partyUnit(name)
    if not party() then return end
    for i=1,4 do
        local unit="party"..i
        if UnitExists(unit) and identity(unit)==name then return unit end
    end
end
local function member(name)
    local unit=partyUnit(name)
    local side=app.rideFaction()
    if unit and side and app.rideFaction(unit)==side then return unit end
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
function app.registerRoute(chat,key)
    if not (chat and chat.RegisterAddonMessagePrefix and chat.SendAddonMessage
        and (UnitFullName or (regional() and (UnitNameUnmodified or UnitName)))) then return false end
    local ok,result=pcall(chat.RegisterAddonMessagePrefix,key)
    local codes=Enum and Enum.RegisterAddonMessagePrefixResult
    return ok and (result==true or result==(codes and codes.Success or 0)
        or (result==(codes and codes.DuplicatePrefix or 1) and chat.IsAddonMessagePrefixRegistered
            and chat.IsAddonMessagePrefixRegistered(key))) or false
end
function app.partyNetwork(valid,driver,portals)
    local chat=C_ChatInfo
    local side,prefix,directory,leave,listed
    local function connected()
        return prefix~=nil and side==app.rideFaction()
    end
    local lastRoster
    local contacts,queries,answered={},{},{}
    -- Only exchange availability changes with recent lookup peers.
    local watching,advertised={},{}
    local env={}
    local d
    env.member=member
    env.now=function() return GetTime() end
    env.wall=function() return GetServerTime and GetServerTime() or time() end
    env.db=account
    env.me=function() return identity("player") end
    local function sharing()
        return connected() and app.recruiting and app.option("allowSharing","taxi")
    end
    env.sharing=function() return sharing() and party() end
    app.mapSharing=env.sharing
    env.available=function(a)
        if not connected() or not app.sameFaction(a) then return false end
        if a.external then return not IsInGroup() end
        return member(a.peer)
    end
    env.allowed=function(t)
        if not connected() or not app.sameFaction(t) then return false end
        if t.external then return sharing() and (answered[t.peer] or 0)>GetTime() end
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
        if not connected() or (partyUnit(peer) and not member(peer)) then return "같은 진영만 초대할 수 있어요." end
        local reason=env.blocked()
        if reason then return reason end
        local invite=C_PartyInfo and C_PartyInfo.InviteUnit or InviteUnit
        local ok,result=pcall(invite,peer)
        if not ok or result==false then return "초대가 전송되지 않았어요. 다시 초대하세요." end
    end
    env.valid=function(city,kind,fee)
        return valid[city] and app.placeAllowed(city) and (kind=="S" or (kind=="P" and portals[city] and fee>0))
    end
    env.area=function()
        local id=C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
        return id and tostring(id) or ""
    end
    env.distance=function(peer)
        local unit=member(peer)
        if not C_Map or not C_Map.GetPlayerMapPosition then return end
        local id=tonumber(env.area())
        if not id then return end
        local a=C_Map.GetPlayerMapPosition(id,"player")
        local b=unit and C_Map.GetPlayerMapPosition(id,unit)
        local pin=d.ads[peer] and d.ads[peer].pin
        if not b and pin and pin.map==id and pin.expires>GetTime() then b=pin end
        if a and b and a.x and a.y and b.x and b.y then return (a.x-b.x)^2+(a.y-b.y)^2 end
    end
    env.working=function() return app.placeAllowed(driver()) end
    env.offer=function()
        if not sharing() then return end
        local city,portal,price=driver()
        local fee=price and tonumber(price:match("^%d+"))
        local kind=portal and "P" or "S"
        if not fee or not env.valid(city,kind,fee) then return end
        local area=portal and env.area() or ""
        if portal and area=="" then return end
        return {city=city,kind=kind,fee=fee,area=area}
    end
    local function transmit(msg,channel,target)
        if not connected() or #msg>255 then return false end
        if target and partyUnit(target) and not member(target) then return false end
        local ok,result=pcall(chat.SendAddonMessage,prefix,msg,channel,target)
        local success=Enum and Enum.SendAddonMessageResult and Enum.SendAddonMessageResult.Success or 0
        return ok and result~=false and (type(result)~="number" or result==success)
    end
    -- A party prefix filters incoming messages, but is not a recipient filter.
    -- With a mixed or incomplete roster, whisper only identified allies.
    local function partyRecipients()
        local allies,allKnown={},true
        for i=1,4 do
            local unit="party"..i
            if UnitExists(unit) then
                local name=identity(unit)
                if name and app.rideFaction(unit)==side then
                    allies[#allies+1]=name
                else
                    allKnown=false
                end
            end
        end
        if GetNumGroupMembers and #allies+1<GetNumGroupMembers() then allKnown=false end
        return allies,allKnown
    end
    env.send=function(peer,msg)
        if peer and partyUnit(peer) and not member(peer) then return false end
        if peer and not member(peer) then
            if (contacts[peer] or 0)<=GetTime() then return false end
            return transmit(msg,"WHISPER",peer)
        end
        if not connected() or not party() then return false end
        local allies,allKnown=partyRecipients()
        if not peer then lastRoster=table.concat(allies,"|") end
        if #allies==0 then return false end
        if peer then msg="@"..peer.."|"..msg end
        if allKnown then return transmit(msg,"PARTY") end
        msg="G|"..msg
        if peer then return transmit(msg,"WHISPER",peer) end
        local sent=false
        for _,name in ipairs(allies) do
            if transmit(msg,"WHISPER",name) then sent=true end
        end
        return sent
    end
    -- Coordinates are opt-in replies, never part of a regular offer or the saved ledger.
    -- The visible map and service determine which offers may be queried.
    local viewers={}
    local pollSeconds,pinLifetime=4,12
    local function viewing()
        if not d.trip and not IsInGroup() and app.finding and app.finding()
            and app.option("drivers","taxi") and app.viewedRideMap then
            return app.viewedRideMap()
        end
    end
    local function relevant(a,map,city,portal)
        return map and app.sameFaction(a) and a.external and a.untilTime>GetTime()
            and (not city or (a.city==city and a.portal==portal))
            and (not a.portal or a.area==tostring(map))
    end
    local function allowedLocation(destination)
        if not sharing() or d.trip then return false end
        local city,portal=driver()
        if not app.placeAllowed(city) then return false end
        if destination then
            return app.option("shareDestination","taxi") and not portal and city==destination
                and app.destinationMap(city)==tonumber(env.area())
        end
        return app.option("shareLocation","taxi")
    end
    local function replyLocation(peer,area,destination)
        local now=GetTime()
        if (answered[peer] or 0)<=now or not advertised[peer] or advertised[peer]=="-"
            or (viewers[peer] and viewers[peer].at>now-3) or member(peer) or env.blocked()
            or area~=env.area() or not C_Map.GetPlayerMapPosition or not allowedLocation(destination)
            or not listed or not listed(peer,canonical) then return end
        local pos=C_Map.GetPlayerMapPosition(tonumber(area),"player")
        local x,y=pos and pos.x,pos and pos.y
        if type(x)~="number" or type(y)~="number" or not (x>=0 and x<=1 and y>=0 and y<=1 and x+y>0) then return end
        -- Round to a tenth of a map percent and avoid floating-point locale differences.
        x,y=math.floor(x*1000+.5),math.floor(y*1000+.5)
        if x+y==0 then return end
        if transmit("L|"..area.."|"..x.."|"..y,"WHISPER",peer) then viewers[peer]={at=now,destination=destination} end
    end
    local function receiveLocation(peer,msg)
        local a=d.ads[peer]
        if not app.sameFaction(a) or not a.external then return end
        if msg=="L|-" then a.pin,a.pendingPin=nil,nil; return end
        local now=GetTime()
        if not a.pendingPin or a.pendingPin<=now or a.untilTime<=now then return end
        local id,x,y=msg:match("^L|(%d+)|(%d+)|(%d+)$")
        if not id or #id>8 or #x>4 or #y>4 then return end
        id,x,y=tonumber(id),tonumber(x),tonumber(y)
        local map,city,portal=viewing()
        if not relevant(a,map,city,portal) or id~=map or id~=a.requestMap or x>1000 or y>1000 or x+y==0 then return end
        a.pendingPin=nil
        a.nextPin=now+pollSeconds
        a.pin={map=id,x=x/1000,y=y/1000,expires=now+pinLifetime}
    end
    local function updateLocations()
        local now=GetTime()
        for peer,viewer in pairs(viewers) do
            if viewer.at+pinLifetime<=now or not advertised[peer] or advertised[peer]=="-" then viewers[peer]=nil
            elseif not allowedLocation(viewer.destination) then
                transmit("L|-","WHISPER",peer)
                viewers[peer]=nil
            end
        end
        if not next(d.ads) then return end
        local map,city,portal,remote=viewing()
        local due={}
        for _,a in pairs(d.ads) do
            if a.pin and a.pin.expires<=now then a.pin=nil end
            if not relevant(a,map,city,portal) then
                if a.pendingPin then a.pendingPin,a.nextPin=nil,nil end
            elseif (watching[a.peer] or 0)>now
                and (a.requestMap~=map or (a.nextPin or 0)<=now) then
                due[#due+1]=a
            end
        end
        -- Bound bursts on busy maps. Older clients still understand the normal "?" handshake.
        table.sort(due,function(a,b) return (a.nextPin or 0)<(b.nextPin or 0) end)
        for i=1,math.min(2,#due) do
            local a=due[i]
            -- Back off when a peer is a legacy client, in another zone or not sharing.
            a.requestMap,a.nextPin=map,now+(a.pin and pollSeconds or pinLifetime)
            -- A destination query carries the advertised summon, so an older
            -- client that only consented to nearby visibility will ignore it.
            local query="L?|"..map..(remote and ("|"..city) or "")
            if transmit(query,"WHISPER",a.peer) then a.pendingPin=now+pollSeconds end
        end
    end
    env.updateOutside=function(offer)
        local data=sharing() and offer or "-"
        for peer,previous in pairs(advertised) do
            if data=="-" then viewers[peer]=nil end
            if (answered[peer] or 0)<=GetTime() or member(peer) then
                advertised[peer]=nil
            elseif previous~=data then
                if data~="-" and env.blocked() then data="-" end
                if previous~=data and transmit(data,"WHISPER",peer) then advertised[peer]=data end
            end
        end
    end
    env.changed=function(event,t)
        if app.onDispatch then app.onDispatch(event,t) end
    end
    d=app.newDispatch(env)
    app.dispatch=d
    function app.setDriverSharing(enable)
        if not connected() then return false end
        local active=enable and app.option("allowSharing","taxi") and env.working() or false
        if active==app.recruiting then return active end
        app.recruiting=active
        d:publish()
        if not active then
            answered,advertised={},{}
            d:tick()
        end
        return active
    end
    local function probeDriver(name)
        if not connected() or IsInGroup() then return end
        name=name:match("^%s*(.-)%s*$")
        if name=="" or #name>80 or name:find("[%c|@]") or name:find("%-%-") or name:match("^%-") or name:match("%-$")
            or (name:find("%s") and (not regional() or not name:match("^%S+ %S+$"))) then
            return
        end
        local peer=canonical(name)
        if peer==env.me() or (queries[peer] or 0)>GetTime() then return end
        if d.ads[peer] and d.ads[peer].external and d.ads[peer].untilTime>GetTime()+12 then return end
        queries[peer]=GetTime()+8
        if not transmit("?","WHISPER",peer) then queries[peer]=nil; return end
        return true
    end
    local function discover(peer,msg)
        local old=d.ads[peer]
        d:receive("DISCOVERY",peer,msg,side)
        local a=d.ads[peer]
        if a and old and old.external and a.city==old.city and a.kind==old.kind and a.area==old.area then
            a.pin,a.nextPin,a.requestMap,a.pendingPin=old.pin,old.nextPin,old.requestMap,old.pendingPin
        end
    end
    local function partyMessage(peer,msg)
        if not peer or not member(peer) then return end
        if msg:sub(1,1)=="@" then
            local target,packet=msg:match("^@([^|]+)|(.+)$")
            if target==env.me() then d:receive("DIRECT",peer,packet,side) end
        else
            d:receive("PARTY",peer,msg,side)
        end
    end
    local function whisper(peer,msg)
        if not peer or peer==env.me() or (partyUnit(peer) and not member(peer)) then return end
        if msg:sub(1,2)=="G|" then
            return partyMessage(peer,msg:sub(3))
        end
        if msg:sub(1,3)=="L?|" then
            local area,destination=msg:match("^L%?|(%d+)|([^|%c]+)$")
            area=area or msg:match("^L%?|(%d+)$")
            if area and (not destination or valid[destination]) then replyLocation(peer,area,destination) end
        elseif msg:sub(1,2)=="L|" then
            receiveLocation(peer,msg)
        elseif msg=="?" then
            if not sharing() or not env.working() or member(peer) or env.blocked() then return end
            if (answered[peer] or 0)>GetTime()+56 then return end
            if not listed or not listed(peer,canonical) then return end
            answered[peer]=GetTime()+60
            contacts[peer]=GetTime()+90
            local data=d:advert()
            if transmit(data,"WHISPER",peer) then advertised[peer]=data end
        elseif (msg:sub(1,2)=="D|" or msg=="-") and (queries[peer] or 0)>GetTime() then
            queries[peer]=nil
            contacts[peer]=GetTime()+90
            watching[peer]=GetTime()+60
            if not IsInGroup() then discover(peer,msg) end
        elseif (msg=="-" or msg:sub(1,2)=="D|") and (watching[peer] or 0)>GetTime() then
            if not IsInGroup() then discover(peer,msg) end
        elseif (contacts[peer] or 0)>GetTime() then
            d:receive("OUTSIDE",peer,msg,side)
        end
    end
    local net=CreateFrame("Frame","WakaoMapChannel")
    local elapsed=0
    net:RegisterEvent("GROUP_ROSTER_UPDATE")
    net:RegisterEvent("ZONE_CHANGED_NEW_AREA")
    net:RegisterEvent("PLAYER_LOGOUT")
    -- The faction may be unavailable while the character is loading. Bind only
    -- after it is known and invalidate every peer from a previous session.
    local function bindFaction()
        local current=app.rideFaction()
        if current==side then return end
        if leave then leave() end
        directory,leave,listed=nil,nil,nil
        if side then
            app.recruiting,lastRoster=false,nil
            contacts,queries,answered,watching,advertised,viewers={},{},{},{},{},{}
            d.ads,d.retry,d.seen,d.cool={},{},{},{}
            d.plan,d.last,d.nextAd=nil,nil,nil
            local old=d.trip
            d.trip=nil
            if old then env.changed("left",old) end
        end
        side,prefix=current,nil
        local route=routes[side]
        if not route then return end
        if not app.registerRoute(chat,route.prefix) then
            app.registrationFailed=chat~=nil
            return
        end
        app.registrationFailed=false
        prefix=route.prefix
        net:RegisterEvent("CHAT_MSG_ADDON")
        if app.makeDirectory then
            directory,leave,listed=app.makeDirectory(probeDriver,env.me,route.channel)
        end
    end
    bindFaction()
    net:SetScript("OnEvent",function(_,event,k,msg,ch,sender)
        if event=="PLAYER_LOGOUT" then
            if leave then leave() end
            app.recruiting=false
            d:stop(true)
            if d.trip then d:cancel() end
        elseif event=="GROUP_ROSTER_UPDATE" then
            if not WakaoDB then return end
            for peer,a in pairs(d.ads) do if not env.available(a) then d.ads[peer]=nil end end
            if not party() then
                lastRoster=nil
            elseif env.sharing() and not d.trip then
                local allies=partyRecipients()
                if lastRoster~=table.concat(allies,"|") then d:publish() end
            end
            if d.trip and d.trip.phase=="waiting" and d.trip.external and IsInGroup() and not member(d.trip.peer) then
                d:cancel()
            end
            d:tick()
        elseif event=="ZONE_CHANGED_NEW_AREA" then
            for _,a in pairs(d.ads) do a.pin,a.pendingPin,a.requestMap=nil,nil,nil end
            if app.pauseForZone then app.pauseForZone() end
            if app.recruiting then app.setDriverSharing(false) end
        elseif k==prefix and ch=="WHISPER" and connected() and sender and type(msg)=="string" then
            whisper(canonical(sender),msg)
        elseif k==prefix and ch=="PARTY" and connected() and party() and sender and type(msg)=="string" then
            partyMessage(canonical(sender),msg)
        end
    end)
    net:SetScript("OnUpdate",function(_,dt)
        elapsed=elapsed+dt
        if elapsed<.5 or not WakaoDB then return end
        elapsed=0
        bindFaction()
        for name,untilTime in pairs(queries) do
            if untilTime<=GetTime() then queries[name]=nil end
        end
        for name,untilTime in pairs(answered) do
            if untilTime<=GetTime() then answered[name],advertised[name]=nil,nil end
        end
        for name,untilTime in pairs(watching) do if untilTime<=GetTime() then watching[name]=nil end end
        for name,untilTime in pairs(contacts) do if untilTime<=GetTime() then contacts[name]=nil end end
        if directory then
            local search=not d.trip and not IsInGroup() and app.finding and app.finding()
            directory(app.recruiting and env.working() and not d.trip,search)
        end
        if app.recruiting and (not sharing() or not env.working()) then app.setDriverSharing(false) end
        d:tick()
        if connected() then updateLocations() end
    end)
    local function peer(unit)
        if not connected() or not UnitExists(unit) or app.rideFaction(unit)~=side then return end
        local a=d.ads[identity(unit)]
        if app.sameFaction(a) and a.channel=="PARTY" and a.untilTime>GetTime() then return a end
    end
    return connected,peer,party
end
