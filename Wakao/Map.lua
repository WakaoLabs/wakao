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
-- Towns use their outdoor zone. Dungeon and raid summons take place at the entrance.
local zones={}
local function inZone(zone,...)
    for i=1,select("#",...) do zones[select(i,...)]=zone end
end
inZone("오그리마","성난불길 협곡")
inZone("아이언포지","영주의 전당")
inZone("스톰윈드","스톰윈드 지하감옥")
inZone("불모의 땅","톱니항","크로스로드","타우라조 야영지","통곡의 동굴","가시덩굴 우리","가시덩굴 구릉")
inZone("어둠의 해안","아우버다인")
inZone("잿빛 골짜기","아스트라나르","토막나무 주둔지","조람가르 전초기지","검은심연의 나락")
inZone("돌발톱 산맥","해바위 야영지","돌발톱 봉우리")
inZone("버섯구름 봉우리","높새바람 봉우리")
inZone("잊혀진 땅","나이젤의 야영지","그늘수렵 마을","마라우돈")
inZone("페랄라스","페더문 요새","모자케 야영지","탈라나르","혈투의 전장 동쪽","혈투의 전장 북쪽","혈투의 전장 서쪽")
inZone("먼지진흙 습지대","테라모어 섬","담쟁이 마을","알카즈 섬","알카즈 감옥","오닉시아의 둥지")
inZone("타나리스","가젯잔","줄파락")
inZone("아즈샤라","발로르모크","탈렌드리스 초소","검은아귀 요새")
inZone("악령의 숲","피멍울 초소","갈퀴가지 숲")
inZone("운고로 분화구","마샬의 야영지","구체자의 정원")
inZone("실리더스","세나리온 요새")
inZone("텔드랏실","루테란 마을")
inZone("여명의 설원","눈망루 마을")
inZone("하이잘 산","영원의 정상","오염된 기슭","하이잘 정상","지하굴")
inZone("던 모로","놈리건")
inZone("티리스팔 숲","로데론의 폐허","붉은십자군 수도원")
inZone("서부 몰락지대","감시의 언덕","죽음의 폐광")
inZone("모단 호수","텔사마")
inZone("은빛소나무 숲","공동묘지","그림자송곳니 성채")
inZone("붉은마루 산맥","레이크샤이어")
inZone("그늘숲","다크샤이어")
inZone("저습지","메네실 항구","발굴 현장: 저습지")
inZone("힐스브래드 구릉지","사우스쇼어","타렌 밀농장")
inZone("알터랙 산맥","달라란")
inZone("아라시 고원","해머폴","임시 주둔지")
inZone("가시덤불 골짜기","무법항","그롬골","가라앉은 도시")
inZone("황야의 땅","카르가스","울다만")
inZone("슬픔의 늪","스토나드","아탈학카르 신전")
inZone("동부 내륙지","맹금의 봉우리","레반터스크 마을")
inZone("이글거리는 협곡","토륨 조합 거점","검은바위 산","검은바위 나락","검은바위 첨탑 하층","검은바위 첨탑 상층")
inZone("저주받은 땅","네더가드 요새")
inZone("불타는 평원","모건의 망루","화염 마루")
inZone("서부 역병지대","서리바람 야영지","스칼로맨스")
inZone("동부 역병지대","희망의 빛 예배당","스트라솔름 정문","스트라솔름 후문")
inZone("강물터","로그마","파홀드 성채","크롤도크 보루")
local function target(city)
    if not app.placeAllowed(city) then return end
    if not next(maps) then indexMaps() end
    local region=zones[city] or city
    return maps[normalize(region)] or (region=="스톰윈드" and maps["스톰윈드시"] or nil)
        or maps[normalize(city)]
end
app.destinationMap=target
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
function app.mountMap(sheet,detail,browse,place,label,hit,box,names,driver,openCity,portalDestinations)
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
    local hint=label(panel,12,255,258,24,"",11,blue,"LEFT")
    local controls=place(CreateFrame("Frame",nil,panel),0,0,282,482)
    local function tab(x,y,w,text,action,id)
        local b=hit(controls,x,y,w,35,action,id)
        box(b,0,0,w,35,{.92,.94,.98})
        b.caption=label(b,0,0,w,35,text,12,navy)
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
        return {draw=draw,pin=pin,clear=clear,pins=pins}
    end
    local phoneLayer=layer(view,false)
    view.nearby=phoneLayer.pins
    local function nearby(unit)
        local id=C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
        local x,y=position(id,"player")
        local a,b=position(id,unit)
        if x and a then return (a-x)^2+(b-y)^2 end
    end
    local function offers(portal)
        if not ready() or not app.option("drivers","taxi") then return 0 end
        local choices=app.dispatch:offers(city,portal)
        local low
        for _,a in ipairs(choices) do low=math.min(low or a.fee,a.fee) end
        return #choices,low,choices[1]
    end
    local function driverPin(surface,parent,key,d,x,y,fn)
        local w,h=parent:GetWidth(),parent:GetHeight()
        local b=surface.pin(key,x*w,y*h,d.portal and purple or yellow,d.portal and "P" or "W",fn)
        if not b.price then
            b.price=label(b,-25,22,71,18,"",11,white)
            b.tag=box(b,-25,22,71,18,navy)
            b:SetScript("OnEnter",function(self)
                GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
                GameTooltip:SetText(self.tip)
                GameTooltip:Show()
            end)
            b:SetScript("OnLeave",function() GameTooltip:Hide() end)
        end
        -- Keep the fare on-screen even at a map boundary.
        local left=math.max(0,math.min(w-71,x*w-35.5))-x*w+10.5
        local top=y*h+30>h and -19 or 22
        for _,part in ipairs({b.price,b.tag}) do
            part:ClearAllPoints()
            part:SetPoint("TOPLEFT",left,-top)
        end
        b.price:SetText(d.fee==0 and "무료" or d.fee.."골드")
        b.tip=d.sender.."  /  "..d.city..(d.portal and " 차원문" or " 소환")
    end
    local function best()
        return C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    end
    local function currentMap()
        if focus then return target(city) end
        return best()
    end
    function app.viewedRideMap()
        if not panel:IsShown() or not drawn or drawn~=currentMap() then return end
        local info=C_Map.GetMapInfo(drawn)
        if info and info.name and not app.placeAllowed(info.name) then return end
        return drawn,city,isPortal,drawn~=best()
    end
    local function localOffer(a,id)
        local p=a and a.pin
        return app.sameFaction(a) and a.external and a.untilTime>GetTime() and p and p.map==id
            and p.expires>GetTime() and (not a.portal or a.area==tostring(id))
    end
    local function showOutside(id)
        if app.dispatch.trip or app.viewedRideMap()~=id then return 0 end
        if app.previewNearby then app.previewNearby(id,city,isPortal) end
        local ads=app.dispatch.ads
        local list={}
        for _,a in pairs(ads) do
            if localOffer(a,id) and (not city or (a.city==city and a.portal==isPortal)) then
                list[#list+1]=a
            end
        end
        table.sort(list,function(a,b) return a.peer<b.peer end)
        for i,a in ipairs(list) do
            local function validPin()
                local live=ads[a.peer]
                return not IsInGroup() and app.option("drivers","taxi") and localOffer(live,id)
                    and currentMap()==id and live.city==a.city
                    and live.kind==a.kind and live.fee==a.fee
            end
            driverPin(phoneLayer,view,i,a,a.pin.x,a.pin.y,function() app.choosePin(a,validPin) end)
        end
        return #list
    end
    local function drivers(surface,id,parent)
        if not app.option("drivers","taxi") or not ready() then return 0 end
        local info=id and C_Map.GetMapInfo(id)
        if info and info.name and not app.placeAllowed(info.name) then return 0 end
        if not party() then
            if surface==phoneLayer and not IsInGroup() then return showOutside(id) end
            return 0
        end
        local count=0
        for i=1,4 do
            local unit="party"..i
            local d=peer(unit)
            if d and (not city or (d.city==city and d.portal==isPortal and (not isPortal or nearby(unit)))) then
                local x,y=position(id,unit)
                if x then
                    count=count+1
                    driverPin(surface,parent,unit,d,x,y,function() openCity(d.city,d.portal) end)
                end
            end
        end
        return count
    end
    local count=label(controls,10,324,262,32,"",12,navy)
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
        if ready() then app.chooseDriver(city,isPortal) end
    end,"WakaoRideCall")
    local callBg=box(call,0,0,266,45,yellow)
    local caption=label(call,4,0,258,45,"",14,navy)
    local function renderBooking()
        title:SetText(city.."  ·  서비스 선택")
        gate:SetShown(supportsPortal[city]==true)
        selected=nil
        showOffer(summon,false)
        if supportsPortal[city] then showOffer(gate,true) end
        callBg:SetColorTexture(unpack(ready() and yellow or {.91,.92,.95}))
        caption:SetText(selected and (isPortal and "차원문 호출하기" or "소환 호출하기") or "기사 찾기")
        feedback:SetText(not ready() and "애드온 통신을 사용할 수 없어요." or
            selected and "요금을 확인한 뒤 기사를 선택하세요." or
            (app.option("drivers","taxi") and (app.discoveryStatus or "대기 중인 기사를 검색해 보세요.") or "기사 표시가 꺼져 있어요."))
    end
    update=function()
        local id=currentMap()
        local info=id and C_Map.GetMapInfo(id)
        local area=info and info.name or "내 주변"
        if city then
            local context=isPortal and "내 주변" or "목적지 지역"
            mapName:SetText(context.."  ·  "..(info and info.name or (focus and city or area)))
            renderBooking()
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
        if city then
            if drawn and selected and total==0 and not IsInGroup() then
                feedback:SetText("위치를 공유한 기사만 지도에 표시돼요.")
            end
            return
        end
        local coords=px and app.option("coords","taxi") and string.format("   %.1f, %.1f",px*100,py*100) or ""
        placeName:SetText("내 위치    "..(app.zone or "")..coords)
        if not drawn then hint:SetText("이 지역의 지도 정보가 없어요.")
        elseif not px then hint:SetText("이 지도에서는 내 위치를 표시할 수 없어요.")
        else hint:SetText("파란 점이 내 위치예요.") end
        if not app.option("drivers","taxi") then
            count:SetText("기사 표시가 꺼져 있어요.")
        elseif not app.rideFaction() then
            count:SetText("진영을 확인한 후 기사를 검색할 수 있어요.")
        elseif drawn and ready() and not IsInGroup() then
            count:SetText(app.dispatch.trip and "진행 중인 호출이 있어요." or
                total>0 and ("지도에 표시된 주변 기사 "..total.."명") or
                app.discoveryStatus or "주변 기사를 찾고 있어요.")
        else
            count:SetText(total>0 and ("지도에 표시된 파티 기사 "..total.."명") or "지도에 표시할 파티 기사가 없어요.")
        end
    end
    tab(8,283,86,"내 주변",update,"WakaoMapHere")
    tab(98,283,86,"목적지 검색",function()
        browse("목적지 검색",nil,app.openMap,true)
    end,"WakaoMapThere")
    tab(188,283,86,"월드맵",function()
        if InCombatLockdown and InCombatLockdown() then hint:SetText("전투가 끝난 뒤 열어 주세요."); return end
        local id=currentMap()
        if id and OpenWorldMap then OpenWorldMap(id)
        elseif ToggleWorldMap and not (WorldMapFrame and WorldMapFrame:IsShown()) then ToggleWorldMap()
        else hint:SetText("M 키로 월드맵을 열어 주세요.") end
    end,"WakaoMapWorld")
    local elapsed=0
    panel:SetScript("OnUpdate",function(_,dt)
        elapsed=elapsed+dt
        if elapsed>=.5 then elapsed=0; update() end
    end)
    function app.openMap(name,portal)
        if name and (not valid[name] or not app.placeAllowed(name)) then return end
        city=name
        isPortal=not not (portal and supportsPortal[city])
        local state={portal=isPortal}
        selection=state
        focus=city and not isPortal
        selected=nil
        controls:SetShown(not city)
        booking:SetShown(city~=nil)
        placeName:SetShown(not city)
        hint:SetShown(not city)
        detail("와카오 T 지도",function() app.openMap(name,state.portal) end)
        panel:Show()
        update()
    end
    local world,canvas,choose,layoutButton
    local function viewedCity()
        local id=WorldMapFrame:GetMapID()
        local info=id and C_Map and C_Map.GetMapInfo(id)
        if info and valid[info.name] and app.placeAllowed(info.name) then return info.name end
    end
    local function makeWorldButton(sc)
        local w,h=70,20
        local button=CreateFrame("Button","WakaoWorldDestination",sc)
        button:SetSize(w,h)
        button:SetFrameLevel(sc:GetFrameLevel()+60)
        box(button,0,0,w,h,yellow)
        button.title=label(button,2,0,w-4,h,"WAKAO T",11,navy)

        -- Anchor to the visible map, independent of the zoomed and panned canvas.
        local left,bottom,grabX,grabY,dragged
        local function bounds()
            return math.max(0,(sc:GetWidth() or 0)-w),math.max(0,(sc:GetHeight() or 0)-h)
        end
        local function anchor(x,y)
            if x==left and y==bottom then return end
            left,bottom=x,y
            button:ClearAllPoints()
            button:SetPoint("BOTTOMLEFT",sc,"BOTTOMLEFT",x,y)
        end
        local function layout()
            if button:GetScript("OnUpdate") then return end
            local width,height=bounds()
            local pos=WakaoDB and WakaoDB.worldMapButton
            if type(pos)=="table" and type(pos.x)=="number" and type(pos.y)=="number"
                and pos.x>=0 and pos.x<=1 and pos.y>=0 and pos.y<=1 then
                anchor(pos.x*width,pos.y*height)
            else
                anchor(width/2,math.min(12,height))
            end
        end
        local function follow()
            local x,y=GetCursorPosition()
            local scale=sc:GetEffectiveScale()
            local width,height=bounds()
            anchor(math.max(0,math.min(width,x/scale-grabX)),math.max(0,math.min(height,y/scale-grabY)))
        end
        button:RegisterForClicks("LeftButtonUp")
        button:RegisterForDrag("LeftButton")
        button:SetScript("OnMouseDown",function(_,key)
            if key~="LeftButton" then return end
            dragged=false
            local x,y=GetCursorPosition()
            local scale=sc:GetEffectiveScale()
            grabX,grabY=x/scale-left,y/scale-bottom
        end)
        button:SetScript("OnDragStart",function()
            if not grabX then return end
            dragged=true
            button:SetScript("OnUpdate",follow)
        end)
        button:SetScript("OnDragStop",function()
            if not button:GetScript("OnUpdate") then return end
            follow()
            button:SetScript("OnUpdate",nil)
            local width,height=bounds()
            if width>0 and height>0 then
                WakaoDB.worldMapButton={x=left/width,y=bottom/height}
            end
        end)
        button:SetScript("OnHide",function()
            button:SetScript("OnUpdate",nil)
            grabX,grabY=nil,nil
        end)
        button:SetScript("OnClick",function()
            if dragged then return end
            local name=viewedCity()
            if name then openCity(name,false) end
        end)
        return button,layout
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
        if not choose then choose,layoutButton=makeWorldButton(sc) end
        layoutButton()
        choose:SetShown(viewedCity()~=nil)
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
