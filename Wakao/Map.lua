-- Maps use the client's own artwork, coordinates and localized place names.
local _,app=...
local yellow,blue,white,navy,purple={1,.83,.09},{.06,.37,1},{1,1,1},{.05,.08,.16},{.49,.17,.89}
local maps={}
local function normalize(name) return (name:gsub("%s","")) end
local function indexMaps()
    if not C_Map or not C_Map.GetMapChildrenInfo then return end
    for _,root in ipairs({1414,1415}) do
        for _,m in ipairs(C_Map.GetMapChildrenInfo(root,nil,true) or {}) do
            if m.name and m.mapID and (m.mapType==3 or m.mapType==4) then
                maps[normalize(m.name)]=m.mapID
            end
        end
    end
end
-- Towns use the surrounding zone map.
local towns={
    ["톱니항"]="불모의 땅", ["크로스로드"]="불모의 땅",
    ["타우라조 야영지"]="불모의 땅", ["가젯잔"]="타나리스",
    ["무법항"]="가시덤불 골짜기", ["눈망루 마을"]="여명의 설원",
    ["아우버다인"]="어둠의 해안", ["메네실 항구"]="저습지",
    ["테라모어 섬"]="먼지진흙 습지대", ["세나리온 요새"]="실리더스",
}
local function target(city)
    if not city then return end
    return maps[normalize(towns[city] or city)]
end
local function xy(pos)
    if not pos then return end
    local x,y=pos.x,pos.y
    if type(x)=="number" and type(y)=="number" and x>=0 and y>=0 and x<=1 and y<=1 and x+y>0 then
        return x,y
    end
end
local function position(map,unit)
    if not map or not C_Map or not C_Map.GetPlayerMapPosition then return end
    return xy(C_Map.GetPlayerMapPosition(map,unit))
end
function app.mountMap(sheet,detail,search,portals,place,label,hit,box,names,driver,openCity,portalDestinations)
    local valid={}
    for i,name in ipairs(names) do valid[name]=i end
    local supportsPortal={}
    for _,name in ipairs(portalDestinations) do supportsPortal[name]=true end
    local ready,peer,party=app.partyNetwork(valid,driver,supportsPortal)
    local panel=place(CreateFrame("Frame","WakaoMapPanel",sheet),0,44,282,482)
    app.mapPanel=panel
    panel:Hide()
    local city,isPortal,focus,selection
    app.isBooking=function() return panel:IsShown() and city~=nil end
    local tiles,drawn={},nil
    local view=place(CreateFrame("Frame","WakaoMapView",panel),6,42,270,180)
    box(view,0,0,270,180,navy)
    local unavailable=label(view,5,70,260,38,"지도를 불러올 수 없어요.",13,white)
    local mapName=label(panel,10,0,262,40,"",14,navy,"LEFT")
    local placeName=label(panel,12,230,258,24,"",13,navy,"LEFT")
    local dest=label(panel,12,255,258,24,"",13,navy,"LEFT")
    local hint=label(panel,12,281,258,24,"",11,blue,"LEFT")
    local controls=place(CreateFrame("Frame",nil,panel),0,0,282,482)
    local function tab(x,y,w,text,action,id,bg,fg)
        local b=hit(controls,x,y,w,35,action,id)
        box(b,0,0,w,35,bg or {.92,.94,.98})
        b.caption=label(b,0,0,w,35,text,12,fg or navy)
        return b
    end
    local function drawTiles(id)
        if id and drawn==id then return true end
        for _,t in ipairs(tiles) do t:Hide() end
        unavailable:Show()
        drawn=nil
        if not (id and C_Map.GetMapArtLayers and C_Map.GetMapArtLayerTextures) then return end
        local layers=C_Map.GetMapArtLayers(id)
        local l=layers and layers[1]
        if not l or not l.tileWidth or l.tileWidth<=0 or l.tileHeight<=0 then return end
        local files=C_Map.GetMapArtLayerTextures(id,1)
        local w,h,tw,th=l.layerWidth,l.layerHeight,l.tileWidth,l.tileHeight
        local cols,rows=math.ceil(w/tw),math.ceil(h/th)
        if not files or cols*rows>128 or cols*rows<1 or #files<cols*rows then return end
        for i=1,cols*rows do
            local x,y=(i-1)%cols*tw,math.floor((i-1)/cols)*th
            local cw,ch=math.min(tw,w-x),math.min(th,h-y)
            local t=tiles[i] or view:CreateTexture(nil,"ARTWORK")
            tiles[i]=t
            t:ClearAllPoints()
            place(t,x*270/w,y*180/h,cw*270/w,ch*180/h)
            t:SetTexture(files[i])
            t:SetTexCoord(0,cw/tw,0,ch/th)
            t:Show()
        end
        drawn=id
        unavailable:Hide()
        return true
    end
    local function layer(parent,world)
        local pins={}
        local function pin(key,x,y,color,text,fn)
            local b=pins[key]
            if not b then
                b=CreateFrame("Button",nil,parent)
                pins[key]=b
                b:SetSize(21,21)
                b:SetFrameLevel(parent:GetFrameLevel()+(world and 55 or 4))
                local function circle(size,layer)
                    local t=b:CreateTexture(nil,layer)
                    t:SetTexture("Interface\\CHARACTERFRAME\\TempPortraitAlphaMask")
                    t:SetSize(size,size)
                    t:SetPoint("CENTER")
                    return t
                end
                circle(21,"BACKGROUND")
                b.fill=circle(17,"ARTWORK")
                b.title=label(b,0,0,21,21,"",11,white)
            end
            b:ClearAllPoints()
            b:SetPoint("CENTER",parent,"TOPLEFT",x,-y)
            b.fill:SetVertexColor(unpack(color))
            b.title:SetText(text)
            b.title:SetTextColor(unpack(color==yellow and navy or white))
            b:EnableMouse(fn~=nil)
            b:SetScript("OnClick",fn)
            b:Show()
            return b
        end
        local function clear()
            for _,b in pairs(pins) do b:Hide() end
        end
        local function draw(id)
            clear()
            if world or not id then return end
            local w,h=parent:GetWidth(),parent:GetHeight()
            if not w or not h or w<=0 or h<=0 then return end
            local px,py=position(id,"player")
            if px then
                local me=pin("me",px*w,py*h,blue,"")
                if not me.pulse then
                    me.pulse=me:CreateTexture(nil,"BACKGROUND",nil,-1)
                    me.pulse:SetTexture("Interface\\CHARACTERFRAME\\TempPortraitAlphaMask")
                    me.pulse:SetPoint("CENTER")
                    local time=0
                    me:SetScript("OnUpdate",function(_,dt)
                        if app.option("reduceMotion") then return end
                        time=(time+dt)%2.5
                        local t=time/2.5
                        me.pulse:SetSize(21+29*t,21+29*t)
                        me.pulse:SetVertexColor(.12,.52,1,.55*(1-t))
                    end)
                end
                me.pulse:SetShown(not app.option("reduceMotion"))
            end
            return px,py
        end
        return {draw=draw,pin=pin,clear=clear}
    end
    local phoneLayer=layer(view,false)
    local function nearby(unit)
        local id=C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
        local x,y=position(id,"player")
        local a,b=position(id,unit)
        if x and a then return (a-x)^2+(b-y)^2 end
    end
    local function offers(portal)
        if not ready or not app.option("drivers","taxi") then return 0 end
        local choices=app.dispatch:offers(city,portal)
        local low
        for _,a in ipairs(choices) do low=math.min(low or a.fee,a.fee) end
        return #choices,low,choices[1]
    end
    local function drivers(surface,id,parent)
        if not app.option("drivers","taxi") or not ready or not party() then return 0 end
        local count=0
        for i=1,4 do
            local unit="party"..i
            local d=peer(unit)
            if d and (not city or (d.city==city and d.portal==isPortal and (not isPortal or nearby(unit)))) then
                local x,y=position(id,unit)
                if x then
                    count=count+1
                    local b=surface.pin(unit,x*parent:GetWidth(),y*parent:GetHeight(),
                        d.portal and purple or yellow,d.portal and "P" or "W",function()
                            openCity(d.city,d.portal)
                        end)
                    if not b.price then
                        b.price=label(b,-25,22,71,18,"",11,white)
                        box(b,-25,22,71,18,navy)
                        b:SetScript("OnEnter",function(self)
                            GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
                            GameTooltip:SetText(self.tip)
                            GameTooltip:Show()
                        end)
                        b:SetScript("OnLeave",function() GameTooltip:Hide() end)
                    end
                    b.price:SetText(d.fee==0 and "무료" or d.fee.."골드")
                    b.tip=d.sender.."  /  "..d.city..(d.portal and " 차원문" or " 소환")
                end
            end
        end
        return count
    end
    local function best()
        return C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    end
    local function currentMap()
        return focus and target(city) or best()
    end
    local count=label(controls,10,350,262,32,"",12,navy)
    local update
    local booking=place(CreateFrame("Frame",nil,panel),0,225,282,253)
    local title=label(booking,10,0,262,26,"",14,navy,"LEFT")
    local feedback=label(booking,8,158,266,26,"",11,navy)
    local selected
    local function service(portal,y,name,description,color,key)
        local b=hit(booking,8,y,266,56,function()
            if isPortal==portal then return end
            isPortal,focus=portal,not portal
            selection.portal=portal
            update()
        end,key)
        b.bg=box(b,0,0,266,56,white)
        box(b,0,0,4,56,color)
        label(b,12,4,122,22,name,13,navy,"LEFT")
        label(b,12,27,242,22,description,11,navy,"LEFT")
        b.price=label(b,130,4,124,22,"",11,navy,"RIGHT")
        b.check=label(b,200,27,54,22,"선택됨",11,blue,"RIGHT")
        return b
    end
    local summon=service(false,30,"소환  ·  후불","목적지로 바로 이동",purple,"WakaoRideSummon")
    local gate=service(true,93,"차원문  ·  선불","내 주변 마법사와 만나서 이동",blue,"WakaoRidePortal")
    local function showOffer(b,portal)
        local n,fee,d=offers(portal)
        local active=isPortal==portal
        b.check:SetShown(active)
        b.bg:SetColorTexture(unpack(active and {.88,.93,1} or {.96,.97,.99}))
        b.price:SetText(n==0 and "기사 없음" or (n.."명  ·  "..(fee==0 and "무료" or fee.."골드")..(n>1 and "부터" or "")))
        if active then selected=d end
    end
    local call=hit(booking,8,189,266,45,function()
        update()
        if selected or app.lookup then app.chooseDriver(city,isPortal) end
    end,"WakaoRideCall")
    local callBg=box(call,0,0,266,45,yellow)
    local caption=label(call,4,0,258,45,"",14,navy)
    local function renderBooking()
        title:SetText(city.."  ·  서비스 선택")
        gate:SetShown(supportsPortal[city]==true)
        selected=nil
        showOffer(summon,false)
        if supportsPortal[city] then showOffer(gate,true) end
        callBg:SetColorTexture(unpack((selected or app.lookup) and yellow or {.91,.92,.95}))
        caption:SetText(selected and (isPortal and "차원문 호출하기" or "소환 호출하기") or "기사 찾기")
        feedback:SetText(selected and "요금을 확인한 뒤 기사를 선택하세요." or
            (app.option("drivers","taxi") and (app.discoveryStatus or "대기 중인 기사를 검색해 보세요.") or "파티 기사 표시가 꺼져 있어요."))
    end
    update=function()
        local id=currentMap()
        local info=id and C_Map.GetMapInfo(id)
        local area=info and info.name or "내 주변"
        if city then
            local context=isPortal and "내 주변" or (target(city) and "목적지 지역" or "내 주변")
            mapName:SetText(context.."  ·  "..area)
        else
            mapName:SetText(area)
        end
        local px,py
        local total=0
        if drawTiles(id) then
            px,py=phoneLayer.draw(id)
            total=drivers(phoneLayer,id,view)
        else
            phoneLayer.clear()
        end
        if city then renderBooking() return end
        local coords=px and app.option("coords","taxi") and string.format("   %.1f, %.1f",px*100,py*100) or ""
        placeName:SetText("내 위치    "..(app.zone or "")..coords)
        dest:SetText("이용할 목적지를 선택해 주세요.")
        if not drawn then hint:SetText("이 지역의 지도 정보가 없어요.")
        elseif not px then hint:SetText("이 지도에서는 내 위치를 표시할 수 없어요.")
        else hint:SetText("파란 점이 내 위치예요.") end
        count:SetText(not app.option("drivers","taxi") and "파티 기사 표시가 꺼져 있어요." or
            total>0 and ("지도에 표시된 파티 기사 "..total.."명") or "지도에 표시할 파티 기사가 없어요.")
    end
    tab(8,309,86,"내 주변",update,"WakaoMapHere")
    tab(98,309,86,"목적지 검색",search,"WakaoMapThere")
    tab(188,309,86,"월드맵",function()
        if InCombatLockdown and InCombatLockdown() then hint:SetText("전투가 끝난 뒤 열어 주세요."); return end
        local id=currentMap()
        if id and OpenWorldMap then OpenWorldMap(id)
        elseif ToggleWorldMap and not (WorldMapFrame and WorldMapFrame:IsShown()) then ToggleWorldMap()
        else hint:SetText("M 키로 월드맵을 열어 주세요.") end
    end,"WakaoMapWorld")
    tab(8,387,130,"소환 목적지",search,"WakaoMapSummon",yellow)
    tab(144,387,130,"차원문 목적지",portals,"WakaoMapPortal",purple,white)
    local elapsed=0
    panel:SetScript("OnUpdate",function(_,dt)
        elapsed=elapsed+dt
        if elapsed>=.5 then elapsed=0; update() end
    end)
    function app.openMap(name,portal)
        if not next(maps) then indexMaps() end
        city=name
        isPortal=not not (portal and supportsPortal[city])
        local state={portal=isPortal}
        selection=state
        focus=city and not isPortal
        selected=nil
        controls:SetShown(not city)
        booking:SetShown(city~=nil)
        placeName:SetShown(not city)
        dest:SetShown(not city)
        hint:SetShown(not city)
        detail("와카오 T 지도",function() app.openMap(name,state.portal) end)
        panel:Show()
        update()
    end
    local world,canvas,choose
    local function viewedCity()
        local id=WorldMapFrame:GetMapID()
        local info=id and C_Map and C_Map.GetMapInfo(id)
        if info and valid[info.name] then return info.name end
    end
    local ticker=CreateFrame("Frame","WakaoMapTicker")
    local delay=0
    ticker:SetScript("OnUpdate",function(_,dt)
        delay=delay+dt
        if delay<.4 then return end
        delay=0
        if not app.option("worldMap","taxi") then
            if choose then choose:Hide() end
            if world then world.clear() end
            return
        end
        local frame=WorldMapFrame
        if not frame or not frame:IsShown() or not frame.GetMapID then return end
        local sc=frame.ScrollContainer
        local child=sc and (sc.Child or (sc.GetCanvas and sc:GetCanvas()))
        if not child then return end
        if not choose then
            choose=CreateFrame("Button","WakaoWorldDestination",sc)
            choose:SetSize(152,28)
            choose:SetPoint("BOTTOM",sc,"BOTTOM",0,12)
            choose:SetFrameLevel(sc:GetFrameLevel()+60)
            box(choose,0,0,152,28,yellow)
            choose.title=label(choose,2,0,148,28,"",11,navy)
            choose:SetScript("OnClick",function()
                local name=viewedCity()
                if name then openCity(name,false) end
            end)
        end
        local name=viewedCity()
        choose:SetShown(name~=nil)
        if name then choose.title:SetText("W   "..name.." 선택") end
        if canvas~=child then
            if world then world.clear() end
            canvas=child
            world=layer(canvas,true)
        end
        local id=frame:GetMapID()
        world.draw(id)
        if id then drivers(world,id,canvas) end
    end)
end
