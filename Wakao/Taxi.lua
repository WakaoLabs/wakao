local addon, app = ...
local phone = WakaoPhone
local atlas = "Interface\\AddOns\\" .. addon .. "\\Taxi"
local white, ink, blue = {1,1,1}, {.05,.08,.16}, {.09,.26,.91}
local navy, card = {.035,.065,.15}, {.085,.13,.24}
local gray, pale = {.92,.93,.96}, {.89,.91,1}
local function place(obj,x,y,w,h)
    obj:SetPoint("TOPLEFT",x,-y)
    obj:SetSize(w,h)
    return obj
end
local function box(p,x,y,w,h,color)
    local t = place(p:CreateTexture(nil,"BACKGROUND"),x,y,w,h)
    t:SetColorTexture(unpack(color))
    return t
end
local function art(p,x,y,w,h,l,t,r,b)
    local a = place(p:CreateTexture(nil,"ARTWORK"),x,y,w,h)
    a:SetTexture(atlas)
    a:SetTexCoord(l/1254,r/1254,t/1254,b/1254)
    return a
end
local function label(p,x,y,w,h,value,size,color,align)
    local s = place(p:CreateFontString(nil,"OVERLAY"),x,y,w,h)
    s:SetFont(STANDARD_TEXT_FONT,size,"")
    s:SetTextColor(unpack(color))
    s:SetJustifyH(align or "CENTER")
    s:SetWordWrap(false)
    s:SetText(value)
    return s
end
local function hit(p,x,y,w,h,fn,name)
    local b = place(CreateFrame("Button",name,p),x,y,w,h)
    b:RegisterForClicks("LeftButtonUp")
    b:SetScript("OnClick",fn)
    local glow = b:CreateTexture(nil,"HIGHLIGHT")
    glow:SetAllPoints(b)
    glow:SetColorTexture(.4,.6,1,.15)
    return b
end

local function phoneScreen(name)
    local frame=place(CreateFrame("Frame",name,phone),11,35,282,526)
    frame:Hide()
    frame:SetFrameLevel(phone:GetFrameLevel()+3)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    for _,event in ipairs({"OnDragStart","OnDragStop"}) do
        local callback=phone:GetScript(event)
        frame:SetScript(event,function() callback(phone) end)
    end
    return frame
end
local screen=phoneScreen("WakaoTaxi")
local settingsScreen=phoneScreen("WakaoPhoneSettings")
local settingsIcon
-- Keep the frame's mouse bounds between the phone's system controls.
-- Draw into the two gutters as well, so wallpaper never shows through.
local clocks = {}
local media = "Interface\\AddOns\\" .. addon .. "\\"
-- Use the launcher's own 304 x 594 coordinate system, including its status clock.
local function phonePart(p,x,y,w,h)
    local t=place(p:CreateTexture(nil,"ARTWORK"),x-11,y-35,w,h)
    t:SetTexture(media.."Phone")
    t:SetTexCoord(x/304,(x+w)/304,y/594,(y+h)/594)
    return t
end
-- A shared white alpha mask keeps ratings independent of the client's font.
function app.starBar(parent,x,y,size,gap)
    local slots={}
    for i=1,5 do
        local left=x+(i-1)*(size+gap)
        local base=place(parent:CreateTexture(nil,"ARTWORK"),left,y,size,size)
        local fill=place(parent:CreateTexture(nil,"ARTWORK",nil,1),left,y,size,size)
        base:SetTexture(media.."Star")
        fill:SetTexture(media.."Star")
        base:SetVertexColor(.74,.78,.85)
        fill:SetVertexColor(1,.69,.025)
        base:Hide()
        fill:Hide()
        slots[i]={base=base,fill=fill}
    end
    local last
    return function(value)
        if value==last then return end
        last=value
        for i,star in ipairs(slots) do
            local fraction=math.max(0,math.min(1,(value or 0)-i+1))
            star.base:SetShown(value~=nil and fraction<1)
            star.fill:SetShown(fraction>0)
            if fraction>0 then
                star.fill:SetSize(size*fraction,size)
                star.fill:SetTexCoord(.001,.001+.998*fraction,.001,.999)
            end
        end
    end
end
function app.starPicker(parent,y,buttonPrefix)
    local paint=app.starBar(parent,15,y+5,36,18)
    local controls={}
    local picked,onPick
    for i=1,5 do
        local b=hit(parent,9+(i-1)*54,y,48,46,function()
            if onPick then
                picked=i
                paint(i)
                onPick(i)
            end
        end,(buttonPrefix or "WakaoScore")..i)
        b:SetScript("OnEnter",function() if onPick then paint(i) end end)
        b:SetScript("OnLeave",function() paint(picked) end)
        b:Hide()
        controls[i]=b
    end
    return function(value,callback)
        picked,onPick=value,callback
        for _,b in ipairs(controls) do b:SetShown(onPick~=nil) end
        paint(picked)
    end
end
local function logo(p,x,y,size)
    local t=place(p:CreateTexture(nil,"ARTWORK"),x,y,size,size)
    t:SetTexture(media.."Phone")
    t:SetTexCoord(85/760,263/760,965/1486,1141/1486)
end
local function systemBars(p,dark)
    local fg = dark and white or ink
    clocks[#clocks+1] = label(p,4,-17,56,16,"",14,fg)
    phonePart(p,142,12,20,19)
    phonePart(p,223,15,64,17):SetVertexColor(unpack(fg))
    -- Same pixel positions as the last 64 to 32 rows of the home texture.
    local nav=place(p:CreateTexture(nil,"ARTWORK"),-11,594*960/1024-35,304,594*32/1024)
    nav:SetTexture(media.."Navigation")
    nav:SetVertexColor(unpack(fg))
end

local function page(name,color)
    local p = place(CreateFrame("Frame",name,screen),0,0,282,526)
    box(p,-1,-26,284,576,color)
    systemBars(p,color ~= white)
    p:Hide()
    return p
end
local rider = page("WakaoPassenger",white)
local driver = page("WakaoDriver",navy)
local waiting = page("WakaoWaiting",{.095,.11,.14})
local returnToWaiting,showWaiting
local sheet = page("WakaoDetails",white)
local profile = page("WakaoProfile",white)
local returnToProfile, info
local mode, data, notice, browse, updateShortcuts, icon
local pages,snapshot={}
local function resetPages()
    pages,snapshot={},nil
end
local function home(nextMode)
    resetPages()
    waiting:Hide()
    returnToWaiting=false
    mode = nextMode
    data.mode = mode
    sheet:Hide()
    profile:Hide()
    returnToProfile = false
    rider:SetShown(mode == "rider")
    driver:SetShown(mode == "driver")
    updateShortcuts()
    app.refresh()
end
local function passenger() home("rider") end
local function operator() home("driver") end
local function leaveDetails()
    if app.rideBack and app.rideBack() then return end
    local previous=table.remove(pages)
    snapshot=nil
    if previous then return previous() end
    if returnToWaiting then showWaiting()
    elseif returnToProfile then info() else home(mode) end
end
function app.close()
    resetPages()
    if app.eats then app.eats.close() end
    settingsScreen:Hide()
    settingsIcon:Show()
    waiting:Hide()
    sheet:Hide()
    profile:Hide()
    screen:Hide()
    icon:Show()
end
function app.back(toLauncher)
    if app.eats and app.eats.back(toLauncher) then return true end
    if settingsScreen:IsShown() then app.close(); return true end
    if not screen:IsShown() then return false end
    if not toLauncher and sheet:IsShown() then leaveDetails()
    elseif not toLauncher and (profile:IsShown() or waiting:IsShown()) then home(mode)
    else app.close() end
    return true
end

-- Forever 1.60.1, koKR. Separate entrances are distinct summon destinations.
-- https://worldofwarcraft.blizzard.com/ko-kr/news/24315643
local groups = {
    {"대도시","스톰윈드","아이언포지","다르나서스","오그리마","언더시티","썬더 블러프"},
    {"던전",
        "성난불길 협곡","영주의 전당","로데론의 폐허","통곡의 동굴","죽음의 폐광",
        "그림자송곳니 성채","발굴 현장: 저습지","검은심연의 나락","스톰윈드 지하감옥",
        "달라란","놈리건","가시덩굴 우리","붉은십자군 수도원","가라앉은 도시",
        "가시덩굴 구릉","크롤도크 보루","울다만","줄파락","마라우돈","알카즈 감옥",
        "아탈학카르 신전","검은바위 나락","혈투의 전장 동쪽","검은아귀 요새",
        "검은바위 첨탑 하층","혈투의 전장 북쪽","혈투의 전장 서쪽","스칼로맨스",
        "구체자의 정원","스트라솔름 정문","스트라솔름 후문","검은바위 첨탑 상층",
    },
    {"레이드","오닉시아의 둥지","지하굴","하이잘 정상"},
    {"필드",
        -- Kalimdor
        "듀로타","멀고어","텔드랏실","어둠의 해안","불모의 땅","잿빛 골짜기",
        "돌발톱 산맥","잊혀진 땅","버섯구름 봉우리","먼지진흙 습지대","페랄라스",
        "타나리스","아즈샤라","악령의 숲","운고로 분화구","달의 숲","여명의 설원",
        "실리더스","하이잘 산","셴드랄라스",
        -- Eastern Kingdoms and additional Forever zones
        "엘윈 숲","던 모로","티리스팔 숲","서부 몰락지대","모단 호수","은빛소나무 숲",
        "붉은마루 산맥","그늘숲","저습지","힐스브래드 구릉지","알터랙 산맥","아라시 고원",
        "가시덤불 골짜기","황야의 땅","슬픔의 늪","동부 내륙지","이글거리는 협곡",
        "저주받은 땅","불타는 평원","서부 역병지대","동부 역병지대","죽음의 고개",
        "강물터","제프라스 섬",
        -- Towns and landmarks
        "가젯잔","무법항","눈망루 마을","톱니항","크로스로드","검은바위 산","알카즈 섬",
        "타우라조 야영지","아우버다인","아스트라나르","토막나무 주둔지","조람가르 전초기지",
        "해바위 야영지","돌발톱 봉우리","높새바람 봉우리","나이젤의 야영지","그늘수렵 마을",
        "페더문 요새","모자케 야영지","탈라나르","테라모어 섬","담쟁이 마을","발로르모크",
        "탈렌드리스 초소","피멍울 초소","갈퀴가지 숲","마샬의 야영지","세나리온 요새",
        "루테란 마을","메네실 항구","감시의 언덕","텔사마","레이크샤이어","다크샤이어",
        "공동묘지","사우스쇼어","타렌 밀농장","해머폴","임시 주둔지","그롬골","카르가스",
        "스토나드","맹금의 봉우리","레반터스크 마을","토륨 조합 거점","네더가드 요새",
        "모건의 망루","화염 마루","서리바람 야영지","희망의 빛 예배당",
        "영원의 정상","오염된 기슭","로그마","파홀드 성채",
    },
}
local aliases = {
    ["크로스로드"]="십자로", ["아탈학카르 신전"]="가라앉은 사원",
    ["검은심연의 나락"]="검은심연 나락", ["오닉시아의 둥지"]="오닉시아 둥지",
    ["붉은십자군 수도원"]="붉은십자군 수도원 묘지 도서관 무기고 대성당",
}
-- Stable atlas slots, independent of the order of the searchable categories.
local placeArt = {
    ["스톰윈드"]=1, ["아이언포지"]=2, ["다르나서스"]=3, ["오그리마"]=4, ["언더시티"]=5, ["썬더 블러프"]=6,
    ["성난불길 협곡"]=7, ["영주의 전당"]=8, ["로데론의 폐허"]=9, ["통곡의 동굴"]=10, ["죽음의 폐광"]=11, ["그림자송곳니 성채"]=12,
    ["발굴 현장: 저습지"]=13, ["검은심연의 나락"]=14, ["스톰윈드 지하감옥"]=15, ["달라란"]=16, ["놈리건"]=17, ["가시덩굴 우리"]=18,
    ["붉은십자군 수도원"]=19, ["가라앉은 도시"]=20, ["가시덩굴 구릉"]=21, ["크롤도크 보루"]=22, ["울다만"]=23, ["줄파락"]=24,
    ["마라우돈"]=25, ["알카즈 감옥"]=26, ["아탈학카르 신전"]=27, ["검은바위 나락"]=28, ["혈투의 전장 동쪽"]=29, ["검은아귀 요새"]=30,
    ["검은바위 첨탑 하층"]=31, ["혈투의 전장 북쪽"]=32, ["혈투의 전장 서쪽"]=33, ["스칼로맨스"]=34, ["구체자의 정원"]=35, ["스트라솔름 정문"]=36,
    ["스트라솔름 후문"]=37, ["검은바위 첨탑 상층"]=38, ["오닉시아의 둥지"]=39, ["지하굴"]=40, ["하이잘 정상"]=41, ["듀로타"]=42,
    ["멀고어"]=43, ["텔드랏실"]=44, ["어둠의 해안"]=45, ["불모의 땅"]=46, ["잿빛 골짜기"]=47, ["돌발톱 산맥"]=48,
    ["잊혀진 땅"]=49, ["버섯구름 봉우리"]=50, ["먼지진흙 습지대"]=51, ["페랄라스"]=52, ["타나리스"]=53, ["아즈샤라"]=54,
    ["악령의 숲"]=55, ["운고로 분화구"]=56, ["달의 숲"]=57, ["여명의 설원"]=58, ["실리더스"]=59, ["하이잘 산"]=60,
    ["셴드랄라스"]=61, ["엘윈 숲"]=62, ["던 모로"]=63, ["티리스팔 숲"]=64, ["서부 몰락지대"]=65, ["모단 호수"]=66,
    ["은빛소나무 숲"]=67, ["붉은마루 산맥"]=68, ["그늘숲"]=69, ["저습지"]=70, ["힐스브래드 구릉지"]=71, ["알터랙 산맥"]=72,
    ["아라시 고원"]=73, ["가시덤불 골짜기"]=74, ["황야의 땅"]=75, ["슬픔의 늪"]=76, ["동부 내륙지"]=77, ["이글거리는 협곡"]=78,
    ["저주받은 땅"]=79, ["불타는 평원"]=80, ["서부 역병지대"]=81, ["동부 역병지대"]=82, ["죽음의 고개"]=83, ["강물터"]=84,
    ["제프라스 섬"]=85, ["가젯잔"]=86, ["무법항"]=87, ["눈망루 마을"]=88, ["톱니항"]=89, ["크로스로드"]=90,
    ["검은바위 산"]=91, ["알카즈 섬"]=92, ["타우라조 야영지"]=93, ["아우버다인"]=94, ["아스트라나르"]=95, ["토막나무 주둔지"]=96,
    ["조람가르 전초기지"]=97, ["해바위 야영지"]=98, ["돌발톱 봉우리"]=99, ["높새바람 봉우리"]=100, ["나이젤의 야영지"]=101, ["그늘수렵 마을"]=102,
    ["페더문 요새"]=103, ["모자케 야영지"]=104, ["탈라나르"]=105, ["테라모어 섬"]=106, ["담쟁이 마을"]=107, ["발로르모크"]=108,
    ["탈렌드리스 초소"]=109, ["피멍울 초소"]=110, ["갈퀴가지 숲"]=111, ["마샬의 야영지"]=112, ["세나리온 요새"]=113, ["루테란 마을"]=114,
    ["메네실 항구"]=115, ["감시의 언덕"]=116, ["텔사마"]=117, ["레이크샤이어"]=118, ["다크샤이어"]=119, ["공동묘지"]=120,
    ["사우스쇼어"]=121, ["타렌 밀농장"]=122, ["해머폴"]=123, ["임시 주둔지"]=124, ["그롬골"]=125, ["카르가스"]=126,
    ["스토나드"]=127, ["맹금의 봉우리"]=128, ["레반터스크 마을"]=129, ["토륨 조합 거점"]=130, ["네더가드 요새"]=131, ["모건의 망루"]=132,
    ["화염 마루"]=133, ["서리바람 야영지"]=134, ["희망의 빛 예배당"]=135, ["영원의 정상"]=136, ["오염된 기슭"]=137, ["로그마"]=138,
    ["파홀드 성채"]=139,
}
placeArt["십자로"]=placeArt["크로스로드"]
placeArt["스트라솔름"]=placeArt["스트라솔름 정문"]
local function showPlace(texture,name)
    local slot=(placeArt[name] or 140)-1 -- Compass for unlisted bind locations.
    local x,y=slot%12*170,math.floor(slot/12)*170
    texture:SetTexture(media.."Places")
    texture:SetTexCoord((x+1)/2048,(x+169)/2048,(y+1)/2048,(y+169)/2048)
end
local destinations,searchKeys = {},{}
for _, group in ipairs(groups) do
    for i=2,#group do
        local name=group[i]
        destinations[#destinations+1]=name
        searchKeys[name]=(name.."|"..(aliases[name] or "").."|"..group[1]):gsub("[%s:]","")
    end
end

-- Keep the old shared profile intact. Copy only compatible settings once per faction.
function app.taxiProfile(db)
    local side=app.rideFaction()
    if not side then return end
    if type(db.taxiByFaction)~="table" then db.taxiByFaction={} end
    local profile=db.taxiByFaction[side]
    if profile then return profile end
    local old=type(db.taxi)=="table" and db.taxi or {}
    local gate=type(old.portal)=="table" and old.portal or {}
    local function allowed(name)
        if searchKeys[name] and app.placeAllowed(name) then return name end
    end
    profile={favorites={},fee=old.fee,place=allowed(old.place),
        portal={fee=gate.fee,place=allowed(gate.place)}}
    if type(old.favorites)=="table" then
        for _,name in ipairs(old.favorites) do
            if allowed(name) then table.insert(profile.favorites,name) end
        end
    end
    db.taxiByFaction[side]=profile
    return profile
end

-- A single reusable detail page keeps the number of frames constant.
local heading = label(sheet,44,0,224,42,"",15,ink,"LEFT")
label(sheet,0,0,42,42,"<",18,blue)
hit(sheet,0,0,42,42,leaveDetails)
box(sheet,0,42,282,1,gray)
local body = label(sheet,14,112,254,200,"",13,ink)
body:SetWordWrap(true)
local action = hit(sheet,14,369,254,40,function() end,"WakaoTaxiAction")
box(action,0,0,254,40,blue)
local actionText = label(action,0,0,254,40,"",14,white)
local list = place(CreateFrame("Frame",nil,sheet),0,46,282,480)
local farePanel = place(CreateFrame("Frame","WakaoFarePanel",sheet),14,64,254,285)
local farePlace = label(farePanel,0,0,254,30,"",14,ink)
local fareLabel=label(farePanel,0,33,254,23,"",12,ink,"LEFT")
local freePreset
local feeInput = place(CreateFrame("EditBox","WakaoFeeInput",farePanel),0,58,200,40)
feeInput:SetFont(STANDARD_TEXT_FONT,18,"")
feeInput:SetTextColor(unpack(ink))
feeInput:SetAutoFocus(false)
feeInput:SetNumeric(true)
feeInput:SetMaxLetters(8)
feeInput:SetScript("OnEscapePressed",leaveDetails)
feeInput:SetScript("OnHide",function(self) self:ClearFocus() end)
label(farePanel,200,58,54,40,"골드",14,ink)
box(farePanel,0,98,254,1,blue)
for i,amount in ipairs({0,1,3,5,10}) do
    local preset=hit(farePanel,(i-1)*52,114,46,34,function()
        feeInput:SetText(tostring(amount))
        feeInput:SetFocus()
    end,"WakaoFare"..amount)
    if amount==0 then freePreset=preset end
    box(preset,0,0,46,34,gray)
    label(preset,0,0,46,34,amount==0 and "무료" or amount.."골드",11,blue)
end
local fareError=label(farePanel,0,153,254,28,"",11,{.8,.13,.16})
feeInput:SetScript("OnTextChanged",function() fareError:SetText("") end)
box(farePanel,0,190,254,66,{1,.96,.79})
local paymentRule=label(farePanel,0,198,254,25,"",12,ink)
local paymentHint=label(farePanel,0,223,254,22,"",11,ink)
local input = place(CreateFrame("EditBox","WakaoTaxiSearch",list),15,8,252,34)
input:SetAutoFocus(false)
input:SetFont(STANDARD_TEXT_FONT,14,"")
input:SetTextColor(unpack(ink))
input:SetMaxLetters(42)
input:SetScript("OnEscapePressed",function(self) self:ClearFocus(); leaveDetails() end)
input:SetScript("OnEnterPressed",function(self) self:ClearFocus() end)
input:SetScript("OnHide",function(self) self:ClearFocus() end)
box(list,12,43,258,2,blue)
local guidePage = place(CreateFrame("Frame","WakaoGuide",sheet),0,43,282,483)
guidePage:Hide()
local destinationCard=place(CreateFrame("Frame","WakaoPlaceCard",sheet),10,83,262,246)
destinationCard.picture=place(destinationCard:CreateTexture(nil,"ARTWORK"),51,0,160,160)
destinationCard.title=label(destinationCard,0,171,262,48,"",16,ink)
destinationCard.title:SetWordWrap(true)
local portalHint=label(destinationCard,0,219,262,60,"마법사와 같은 장소에서 만나세요.\n차원문을 열기 전에 먼저 결제하세요.",12,ink)
portalHint:SetWordWrap(true)
destinationCard:Hide()
local function detail(title,restore)
    if sheet:IsShown() and snapshot then pages[#pages+1]=snapshot() end
    snapshot=restore and function() return restore end
    input:ClearFocus()
    if app.ridePanel then app.ridePanel:Hide() end
    if app.mapPanel then app.mapPanel:Hide() end
    if waiting:IsShown() then
        returnToWaiting=true
        waiting:Hide()
    end
    if not sheet:IsShown() then returnToProfile = profile:IsShown() end
    profile:Hide()
    rider:Hide()
    driver:Hide()
    sheet:Show()
    heading:SetText(title)
    guidePage:Hide()
    destinationCard:Hide()
    portalHint:Hide()
    farePanel:Hide()
    list:Hide()
    action:Hide()
    body:SetText("")
end
notice = function(title,message,caption,fn)
    detail(title,function() notice(title,message,caption,fn) end)
    body:SetText(message)
    actionText:SetText(caption or "돌아가기")
    action:SetScript("OnClick",fn or leaveDetails)
    action:Show()
end
local function favoriteIndex(name)
    for i,v in ipairs(data.favorites) do if v == name then return i end end
end
local function selectDestination(name)
    if not app.placeAllowed(name) then return end
    destinationCard.city,destinationCard.portal=name,false
    local index = favoriteIndex(name)
    notice("목적지", "",
        index and "즐겨찾기에서 삭제" or "즐겨찾기에 추가",function()
            if index then table.remove(data.favorites,index)
            else table.insert(data.favorites,1,name) end
            if returnToProfile then info() else passenger() end
        end)
    snapshot=function() return function() selectDestination(name) end end
    showPlace(destinationCard.picture,name)
    destinationCard.title:SetText(name)
    destinationCard:Show()
end
local rows, matches, options, offset, choose = {}, {}, {}, 0, nil
for i=1,9 do
    local y = 50+(i-1)*41
    local row = hit(list,10,y,262,40,function()
        local name=matches[offset+i]
        if app.placeAllowed(name) then choose(name) end
    end,"WakaoResult"..i)
    row.picture = place(row:CreateTexture(nil,"ARTWORK"),5,4,32,32)
    row.title = label(row,46,0,212,40,"",13,ink,"LEFT")
    box(list,14,y+40,254,1,gray)
    rows[i] = row
end
local count = label(list,70,425,142,40,"",12,ink)
local function render()
    for i,row in ipairs(rows) do
        local v = matches[offset+i]
        row:SetShown(v ~= nil)
        if v then showPlace(row.picture,v=="현재 위치 자동" and app.zone or v) end
        row.title:SetText(v or "")
    end
    count:SetText(#matches == 0 and "결과 없음" or
        string.format("%d / %d",offset/9+1,math.ceil(#matches/9)))
end
local function filter()
    local q = input:GetText():gsub("[%s:]","")
    if q=="공격대" then q="레이드" end
    offset, matches = 0, {}
    for _,v in ipairs(options) do
        local key = searchKeys[v] or v:gsub("%s","")
        if app.placeAllowed(v) and key:find(q,1,true) then matches[#matches+1] = v end
    end
    render()
end
input:SetScript("OnTextChanged",filter)
for _, delta in ipairs({-9,9}) do
    local x = delta < 0 and 8 or 204
    label(list,x,425,70,40,delta < 0 and "이전" or "다음",12,blue)
    hit(list,x,425,70,40,function()
        if offset+delta >= 0 and offset+delta < #matches then offset=offset+delta; render() end
    end,delta<0 and "WakaoPreviousPage" or "WakaoNextPage")
end
browse = function(title,items,callback,focus)
    detail(title)
    snapshot=function()
        local text,start=input:GetText(),offset
        return function()
            browse(title,items,callback,false)
            input:SetText(text)
            filter()
            offset=math.min(start,math.max(0,math.floor((#matches-1)/9)*9))
            render()
        end
    end
    options, choose = items or destinations, callback or selectDestination
    list:Show()
    input:SetText("")
    filter()
    if focus then input:SetFocus() end
end
local portalDestinations={
    "스톰윈드","아이언포지","다르나서스",
    "오그리마","언더시티","썬더 블러프",
}
local passengerPortals
local function selectPortal(city)
    if not app.placeAllowed(city) then return end
        destinationCard.city,destinationCard.portal=city,true
        notice("마법사 차원문","", "다른 목적지 보기",passengerPortals)
        snapshot=function() return function() selectPortal(city) end end
        showPlace(destinationCard.picture,city)
        destinationCard.title:SetText(city.." 차원문  /  선불")
        destinationCard:Show()
        portalHint:Show()
end
passengerPortals=function()
    browse("차원문 목적지 (선불)",portalDestinations,selectPortal)
end
local function search() browse("목적지 검색",nil,nil,true) end
local function favorites()
    if #data.favorites == 0 then
        notice("즐겨찾기","목적지를 검색해서 즐겨찾기에 추가해 보세요.","목적지 검색",search)
    else browse("즐겨찾기",data.favorites) end
end
local function history() app.recent() end
local function alerts() if app.inbox then app.inbox() else notice("알림","새 알림이 없어요.") end end
local guideSteps = {
    {
        {"목적지 선택", "검색창에 지명을 입력하거나 대도시, 던전, 레이드, 필드에서 목적지를 고르세요."},
        {"기사 선택", "이용하기를 누르면 기사를 자동으로 찾아요. 목록에서 기사를 선택하거나 자동 호출을 눌러 주세요."},
        {"소환 요청", "목적지와 요금을 확인하고 소환을 요청하세요. 기사 한 명에게만 요청이 전달돼요."},
        {"소환 대기", "기사 이름을 확인한 뒤 파티 초대를 수락하세요. 소환 창에서 목적지도 확인하세요."},
        {"요금 지불", "목적지에 도착한 뒤 기사와 거래창을 여세요. 상대 이름을 확인하고 요청할 때 확인한 요금만 지불하세요."},
        {"거래 완료와 평가", "골드 거래가 끝났는지 확인한 후 기사에게 평가를 남겨 주세요."},
    },
    {
        {"기사 모드 전환", "홈에서 기사 모드를 선택하세요. 출근하려면 출근 버튼을 따로 눌러 주세요."},
        {"출근 준비", "소환할 장소와 요금을 설정하세요. 소환에 필요한 인원과 재료도 미리 확인하세요."},
        {"출근", "출근하면 같은 진영의 지도에 기사 정보가 표시돼요. 콜 멈추기나 퇴근으로 공유를 멈출 수 있어요."},
        {"호출 접수", "먼저 도착한 호출 한 건만 받아요. 처리 중인 호출이 끝나면 새 호출을 받을 수 있어요."},
        {"소환 진행", "같은 파티의 승객을 직접 소환하세요. 승객이 목적지에 도착했는지 확인하세요."},
        {"요금 수령과 평가", "승객이 목적지에 도착한 뒤 요청 당시의 요금을 거래창에서 받으세요. 거래 완료 후 파티를 떠나기 전에 승객을 평가하세요."},
    },
    {
        {"차원문 목적지 선택","지도 보기에서 목적지 검색을 누르고 대도시를 고르세요. 차원문(선불)을 선택하면 내 주변의 기사가 보여요."},
        {"마법사와 만나기","차원문은 마법사가 있는 곳에 열려요. 만날 장소와 요금을 정하고 그곳으로 이동하세요."},
        {"파티와 목적지 확인","마법사와 같은 파티에 들어가세요. 상대 캐릭터 이름과 도착할 도시, 요금을 다시 확인하세요."},
        {"차원문 열기 전 선불 결제","마법사와 거래창을 열고 약속한 골드를 먼저 건네세요. 거래가 완료되면 차원문을 열어 달라고 하세요."},
        {"차원문 이용","차원문에 마우스를 올려 도착할 도시를 확인하세요. 목적지가 맞으면 우클릭해서 이동하세요."},
        {"이동이 안 될 때","파티에 있는지 확인하고 마법사에게 알려 주세요. 이미 결제했다면 같은 요금을 다시 보내지 마세요."},
        {"거래 유의사항","소환은 후불이지만 차원문은 항상 선불이에요. 와카오 T는 골드를 보관하거나 거래를 대신하지 않아요."},
    },
    {
        {"차원문 서비스 선택","기사 모드에서 차원문(선불)을 선택하세요. 주문 습득 여부는 확인하지 않으니 직접 열 수 있는 도시를 골라 주세요."},
        {"목적지와 요금 설정","열어 줄 차원문의 도착 도시를 고르고 1인당 요금을 저장하세요. 차원문 시약도 확인하세요."},
        {"출근과 만남 장소","승객을 만날 곳에서 출근하세요. 현재 위치가 출발지예요. 지역이 바뀌면 콜 대기가 멈춰요."},
        {"승객과 파티 구성","같은 파티의 승객과 같은 장소에서 만나세요. 도착 도시와 요금을 함께 확인하세요."},
        {"선불 수령 확인","승객과 거래창을 열고 약속한 골드를 받으세요. 거래가 끝나고 골드가 들어온 뒤에만 차원문을 여세요."},
        {"차원문 열기","목적지에 맞는 차원문 주문을 직접 시전하세요. 혼자 이동하는 순간이동 주문과 구분하세요."},
        {"이동 확인","승객이 차원문을 이용할 때까지 파티를 유지하세요. 이동하지 못했다면 다시 결제받기 전에 상황을 확인하세요."},
    },
}
local precautions = {"이용 시 유의사항",
    "소환 전에 골드를 요구하거나 지불하지 마세요. 요청 당시의 요금으로 직접 거래하세요. 와카오 T는 골드를 보관하거나 중개하지 않아요."}
local function guide()
    detail("소환 및 차원문 가이드")
    guidePage:Show()
end
do
    local tabs,steps = {},{}
    local role,expanded
    box(guidePage,10,43,262,56,{1,.96,.79})
    local rule=label(guidePage,10,47,262,23,"",13,ink)
    local hint=label(guidePage,10,70,262,22,"",11,ink)
    local explanation=place(CreateFrame("Frame","WakaoGuideExplanation",guidePage),10,0,262,80)
    box(explanation,0,0,262,80,{.955,.967,1})
    local copy=label(explanation,10,3,242,74,"",12,ink,"LEFT")
    copy:SetWordWrap(true)
    local function draw()
        rule:SetText(role>2 and "차원문은 열기 전에 선불 결제" or "소환은 목적지 도착 후 후불 결제")
        hint:SetText(role>2 and "마법사와 같은 장소에서 직접 거래하세요." or "소환이 완료되지 않으면 요금은 없어요.")
        for i,tab in ipairs(tabs) do
            tab.title:SetTextColor(unpack(i==role and blue or ink))
            tab.mark:SetShown(i==role)
        end
        local y=105
        explanation:Hide()
        for i,row in ipairs(steps) do
            local entry=guideSteps[role][i] or precautions
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT",10,-y)
            row.title:SetText(entry[1])
            row.symbol:SetText(expanded==i and "-" or "+")
            row.title:SetTextColor(unpack(expanded==i and blue or ink))
            y=y+36
            if expanded==i then
                explanation:ClearAllPoints()
                explanation:SetPoint("TOPLEFT",10,-y)
                copy:SetText(entry[2])
                explanation:Show()
                y=y+80
            end
        end
    end
    for i,title in ipairs({"소환 이용","소환 기사","포탈 이용","포탈 기사"}) do
        local tab=hit(guidePage,10+(i-1)*65.5,0,65.5,36,function()
            role,expanded=i,1
            draw()
        end,"WakaoGuideTab"..i)
        tab.title=label(tab,0,0,65.5,33,title,11,ink)
        tab.mark=box(tab,0,33,65.5,3,blue)
        tabs[i]=tab
    end
    for i=1,7 do
        local row=hit(guidePage,10,0,262,36,function()
            if expanded==i then expanded=nil else expanded=i end
            draw()
        end,"WakaoGuideStep"..i)
        label(row,0,0,34,36,i==7 and "!" or string.format("%02d",i),11,blue)
        row.title=label(row,37,0,193,36,"",13,ink,"LEFT")
        row.symbol=label(row,230,0,32,36,"+",16,blue)
        box(row,0,35,262,1,gray)
        steps[i]=row
    end
    label(guidePage,4,441,274,36,"두 사람이 완료를 누르면 서로 평가할 수 있어요.",10,ink):SetWordWrap(true)
    guidePage:SetScript("OnShow",function()
        role,expanded=1,1
        draw()
    end)
end
-- Profile.tga contains illustrations only. Player identity comes from the client.
function app.buildProfile(profile,brand,titles,roles,customTotals)
    local function sprite(x,y,w,h,u,v,sw,sh)
        local t=place(profile:CreateTexture(nil,"ARTWORK"),x,y,w,h)
        t:SetTexture(media.."Profile")
        t:SetTexCoord(u/512,(u+sw)/512,v/512,(v+sh)/512)
        return t
    end
    label(profile,12,0,124,40,"내 정보",18,ink,"LEFT")
    if brand then
        local mark=place(profile:CreateTexture(nil,"ARTWORK"),153,10,20,20)
        mark:SetTexture(media.."Phone")
        mark:SetTexCoord(100/256,157/256,333/512,391/512)
        label(profile,178,0,101,40,brand,13,ink,"LEFT")
    else
        logo(profile,175,10,20)
        label(profile,200,0,78,40,"WAKAO T",13,ink,"LEFT")
    end
    local sky={.87,.93,1}
    box(profile,0,41,282,107,sky)
    sprite(202,41,80,107,5,5,158,214)
    local mist=place(profile:CreateTexture(nil,"ARTWORK",nil,1),202,41,48,107)
    if mist.SetGradient and CreateColor then
        mist:SetColorTexture(1,1,1)
        mist:SetGradient("HORIZONTAL",CreateColor(.87,.93,1,1),CreateColor(.87,.93,1,0))
    end
    local function circle(size,order)
        local t=place(profile:CreateTexture(nil,"ARTWORK",nil,order),46-size/2,94-size/2,size,size)
        local mask=profile:CreateMaskTexture()
        mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask","CLAMPTOBLACKADDITIVE","CLAMPTOBLACKADDITIVE")
        mask:SetAllPoints(t)
        t:AddMaskTexture(mask)
        return t
    end
    circle(76,1):SetColorTexture(1,1,1)
    local ring=circle(72,2)
    local portrait=circle(66,3)
    local playerName=label(profile,92,54,171,26,"",16,ink,"LEFT")
    local levelClass=label(profile,92,80,156,20,"",12,ink,"LEFT")
    local affiliation=label(profile,92,96,145,32,"",11,ink,"LEFT")
    affiliation:SetWordWrap(true)
    local function updateIdentity()
        if not profile:IsShown() then return end
        local className,token=UnitClass("player")
        local c=RAID_CLASS_COLORS and RAID_CLASS_COLORS[token]
        if c then ring:SetColorTexture(c.r,c.g,c.b) else ring:SetColorTexture(unpack(blue)) end
        playerName:SetText(UnitName("player") or "")
        levelClass:SetText(string.format("Lv. %d  ·  %s",UnitLevel("player"),className or ""))
        local realm,guild=GetRealmName() or "",GetGuildInfo("player")
        affiliation:SetText(guild and guild~="" and realm.."  ·  "..guild or realm)
        if SetPortraitTexture then SetPortraitTexture(portrait,"player")
        else portrait:SetTexture(media.."Icon") end
    end
    profile:SetScript("OnShow",updateIdentity)
    profile:RegisterEvent("UNIT_PORTRAIT_UPDATE")
    profile:RegisterEvent("UNIT_LEVEL")
    profile:RegisterEvent("PLAYER_GUILD_UPDATE")
    profile:SetScript("OnEvent",function(_,event,unit)
        if event=="PLAYER_GUILD_UPDATE" or unit=="player" then updateIdentity() end
    end)
    label(profile,11,152,238,28,"나의 이용 현황",14,ink,"LEFT")
    box(profile,140,187,1,104,gray)
    local totals,stars={},{}
    if customTotals then
        totals=customTotals(profile,titles)
    else
        box(profile,10,238,262,1,gray)
        for i,title in ipairs(titles) do
            local col,row=(i-1)%2,math.floor((i-1)/2)
            local x,y=12+col*136,181+row*57
            sprite(x,y+5,46,46,173+col*104,5+row*104,94,94)
            label(profile,x+53,y+6,75,19,title,11,ink,"LEFT")
            totals[i]=label(profile,x+53,y+25,75,22,row==0 and "0회" or "0골드",15,ink,"LEFT")
        end
    end
    box(profile,8,300,266,32,pale)
    for i,role in ipairs(roles) do
        local x=14+(i-1)*132
        label(profile,x,301,118,14,role,10,ink,"LEFT")
        stars[i]=label(profile,x+66,315,56,16,"평가 없음",10,ink,"LEFT")
        stars["bar"..i]=app.starBar(profile,x,317,12,1)
        stars["bar"..i](0)
    end
    return totals,stars,sprite
end
local totals,stars,sprite=app.buildProfile(profile,nil,
    {"소환 이용","소환 제공","총지출","총수익"},{"승객 평점","기사 평점"})
local shift={}
info=function()
    resetPages()
    sheet:Hide()
    rider:Hide()
    driver:Hide()
    profile:Show()
end

local function ledger()
    app.ledger()
end
for i,item in ipairs({{"이용내역",history},{"수익 및 지출 내역",ledger},{"즐겨찾는 목적지",favorites}}) do
    local y=339+(i-1)*42
    sprite(14,y+10,22,22,5+(i-1)*72,237,62,62)
    label(profile,47,y,204,42,item[1],13,ink,"LEFT")
    sprite(258,y+13,9,16,225,237,30,62)
    if i<3 then box(profile,10,y+41,262,1,gray) end
    hit(profile,8,y,266,41,item[2],"WakaoProfileRow"..i)
end
local function navigation(p,dark)
    local shift = dark and 616 or 0
    local tabs = {
        {"이용자 모드",80,passenger}, {"기사 모드",72,operator},
        {"이용내역",65,history}, {"즐겨찾기",65,favorites},
    }
    local nav = {function() browse("전체 목적지") end,operator,passenger,alerts,info}
    if p==profile then
        sprite(0,472,282,43,5,321,502,74)
    else
        art(p,0,472,282,43,34+shift,1102,604+shift,1187)
        local x,selected,accent=0,dark and 2 or 1,dark and {1,.84,.12} or blue
        for i,tab in ipairs(tabs) do
            local title,width,fn=unpack(tab)
            local button=hit(p,x,106,width,35,fn,(dark and "WakaoDTab" or "WakaoPTab")..i)
            label(button,0,0,width,33,title,13,i==selected and accent or (dark and white or ink))
            if i==selected then box(button,4,33,width-8,2,accent) end
            x=x+width
        end
    end
    box(p,0,470,282,1,dark and card or gray)
    for i,fn in ipairs(nav) do
        local prefix = p==profile and "WakaoProfile" or (dark and "WakaoDriver" or "WakaoPassenger")
        hit(p,(i-1)*56.4,471,56.4,49,fn,prefix.."Nav"..i)
    end
end
navigation(rider,false)
navigation(driver,true)
navigation(profile,false)

art(rider,6,4,270,40,43,97,595,179)
hit(rider,6,4,147,40,search,"WakaoSearchOpen")
hit(rider,153,4,55,40,function()
    local bind = GetBindLocation and GetBindLocation()
    if bind and bind ~= "" then selectDestination(bind) else notice("귀환지","귀환지를 확인할 수 없어요.") end
end)
hit(rider,208,4,68,40,favorites)
local function banner(page,color,y,h,x,left,top,right,bottom)
    box(page,8,y,266,h,color)
    local picture=left and art(page,x,y,274-x,h,left,top,right,bottom)
        or place(page:CreateTexture(nil,"ARTWORK"),x,y,274-x,h)
    if CreateColor then
        local fade=place(page:CreateTexture(nil,"ARTWORK",nil,1),x,y,36,h)
        if fade.SetGradient then
            fade:SetColorTexture(1,1,1)
            fade:SetGradient("HORIZONTAL",CreateColor(color[1],color[2],color[3],1),
                CreateColor(color[1],color[2],color[3],0))
        end
    end
    return picture
end
local scenery=banner(rider,pale,49,54,135)
scenery:SetTexture(media.."Places")
scenery:Hide()
local zoneArt={}
for name,id in pairs(placeArt) do zoneArt[(name:gsub("%s",""))]=id end
for name,id in pairs({
    ["스톰윈드시"]=1,Stormwind=1,StormwindCity=1,Ironforge=2,Darnassus=3,
    Orgrimmar=4,Undercity=5,ThunderBluff=6,TheBarrens=46,
    Gadgetzan=86,BootyBay=87,Everlook=88,Ratchet=89,
    ["혈투의전장"]=29,["검은바위첨탑"]=31,
}) do zoneArt[name]=id end
local function zoneSlot(name)
    return name and zoneArt[(name:gsub("%s",""))]
end
local lastSlot
local function updateBanner(zone,sub)
    local id=zoneSlot(sub) or zoneSlot(zone)
    if id==lastSlot then return end
    lastSlot=id
    if not id then scenery:Hide() return end
    -- Center-crop a square destination tile to the 139 x 54 banner.
    local x,y=(id-1)%12*170,math.floor((id-1)/12)*170
    local half=84*54/139
    scenery:SetTexCoord((x+1)/2048,(x+169)/2048,(y+85-half)/2048,(y+85+half)/2048)
    scenery:Show()
end
logo(rider,16,65,22)
label(rider,44,57,84,19,"WAKAO T",12,ink,"LEFT")
local origin = label(rider,44,76,96,17,"",10,ink,"LEFT")
label(rider,8,148,94,23,"소환·포탈 가이드 >",10,ink)
local stone=place(rider:CreateTexture(nil,"ARTWORK"),13,171,84,84)
stone:SetTexture(media.."GuideStone")
hit(rider,8,148,94,108,guide,"WakaoOpenGuide")
local services = {
    {272,390,378,464}, {386,390,491,464}, {500,390,598,464},
    {279,506,366,577}, {503,506,590,577}
}
for i,uv in ipairs(services) do
    local width = i<=3 and 56 or 84
    local x,y = 106+((i-1)%3)*width,148+math.floor((i-1)/3)*55
    local group = groups[i]
    local caption = group and group[1] or "최근 이용"
    local w = i <= 3 and 44 or 38
    art(rider,x+(width-w)/2,y,w,31,unpack(uv))
    label(rider,x,y+31,width,19,caption,10,ink)
    local fn = history
    if group then
        fn=function() browse(group[1],{unpack(group,2)}) end
    end
    hit(rider,x,y,width,53,fn,"WakaoCategory"..i)
end
app.registerSettings("taxi","와카오 T",{
    sound=true,startSound=true,requestSound=true,master=false,
    worldMap=true,drivers=true,coords=true,allowSharing=true,shareLocation=true,shareDestination=true,
},{
        {"알림",
            {"sound","와카오 T 알림음","앱 전체의 알림음을 켜거나 꺼요."},
            {"requestSound","매칭 알림음","기사와 이용자가 매칭되면 한 번 울려요."},
            {"startSound","출근 알림음","출근할 때 한 번 울려요. 콜 재개는 무음이에요."},
            {"master","재생 채널","주 음량 또는 효과음 설정을 따라요."}},
        {"지도",
            {"worldMap","월드맵 연동","월드맵 핀과 지역 선택 버튼을 표시해요."},
            {"drivers","기사 표시","내 주변과 목적지 지도에 기사와 요금을 표시해요."},
            {"coords","내 좌표 표시","앱 지도에 현재 좌표를 표시해요."},
            {"allowSharing","기사 정보 공유","출근하면 같은 진영에만 서비스와 요금을 알려요."}},
        {"위치 공유",
            {"shareLocation","내 주변 위치 공유","같은 지역의 아군에게 내 위치를 표시해요."},
            {"shareDestination","소환 목적지 위치 공유","내 소환 장소를 찾는 다른 지역 아군에게 위치를 표시해요."}},
    }
)
settingsIcon=app.buildSettings(settingsScreen,systemBars,place,box,hit,label,function()
    icon:Hide()
    if app.eats then app.eats.hide() end
end)
label(rider,5,257,134,26,"전체 목적지",12,ink)
hit(rider,5,257,134,26,function() browse("전체 목적지") end,"WakaoAllPlaces")
box(rider,140,262,1,16,gray)
label(rider,142,257,134,26,"지도 보기",12,blue)
hit(rider,142,257,134,26,function() app.openMap() end,"WakaoMapOpen")
local mapButton=hit(destinationCard,4,335,254,38,function()
    app.openMap(destinationCard.city,destinationCard.portal)
end,"WakaoPlaceMap")
box(mapButton,0,0,254,38,{1,.84,.12})
label(mapButton,0,0,254,38,"이용하기",14,ink)
box(rider,-1,284,284,6,gray)
label(rider,11,292,170,30,"즐겨찾기",13,ink,"LEFT")
label(rider,224,292,46,30,"관리",11,blue,"RIGHT")
hit(rider,218,292,60,30,favorites)
local shortcuts = {}
for i=1,5 do
    local b=hit(rider,8+(i-1)*54,325,51,57,function()
        local v=shortcuts[i].destination
        if v then selectDestination(v) end
    end,"WakaoShortcut"..i)
    b.pic=place(b:CreateTexture(nil,"ARTWORK"),7,0,37,37)
    b.caption=label(b,0,37,51,20,"",10,ink)
    shortcuts[i]=b
end
local short = {["눈망루 마을"]="눈망루",["썬더 블러프"]="썬더",["붉은십자군 수도원"]="수도원"}
local function compact(name)
    local text = short[name] or name
    local chars = {}
    for c in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        chars[#chars+1]=c
        if #chars > 4 then return table.concat(chars,"",1,3).."…" end
    end
    return text
end
updateShortcuts = function()
    for i,b in ipairs(shortcuts) do
        local v = data.favorites[i]
        b.destination = v
        b:SetShown(v ~= nil)
        if v then
            b.caption:SetText(compact(v))
            showPlace(b.pic,v)
        end
    end
end
box(rider,-1,385,284,6,gray)
label(rider,11,393,250,29,"와카오 T 꿀팁",13,ink,"LEFT")
art(rider,8,423,266,40,47,998,592,1080)
hit(rider,8,393,266,70,guide)

art(driver,44,0,238,42,740,88,1221,172)
logo(driver,12,7,28)
hit(driver,234,0,48,42,alerts)
banner(driver,card,44,60,94,857,174,1213,300)
local here=label(driver,14,51,96,22,"",13,white,"LEFT")
label(driver,14,74,90,20,"현재 위치",11,pale,"LEFT")
-- Only settings persist. A new login or UI reload starts off duty.
local duty = "off"
local activePlace,activeOrigin
local portal=false
local function settings()
    return portal and data.portal or data
end
local function playCallSound(key)
    if not app.option("sound","taxi") or not app.option(key,"taxi") then return end
    local channel=app.option("master","taxi") and "Master" or "SFX"
    if PlaySoundFile then
        local played,handle=PlaySoundFile(media.."Call.ogg",channel)
        if played~=false then return played,handle end
    end
    return PlaySound(SOUNDKIT.READY_CHECK,channel)
end
box(driver,6,146,270,34,card)
local status=label(driver,144,304,121,28,"",10,{1,.83,.25},"RIGHT")
box(driver,6,180,270,64,card)
box(driver,14,211,254,1,{.25,.30,.41})
local placeLabel=label(driver,15,180,94,31,"",12,white,"LEFT")
local feeLabel=label(driver,15,212,94,31,"",12,white,"LEFT")
local destination=label(driver,107,180,157,31,"",12,white,"RIGHT")
local fee=label(driver,107,212,157,31,"",12,white,"RIGHT")
local function canEdit()
    if duty ~= "active" then return true end
    notice("근무 중","장소와 요금은 일시정지한 뒤 변경할 수 있어요.")
    return false
end
local function canOffer(city)
    if not app.placeAllowed(city) then return false end
    for _,v in ipairs(portalDestinations) do if v==city then return true end end
    return false
end
local function setPlace()
    if not canEdit() then return end
    if portal then
        return browse("차원문 목적지 (선불)",portalDestinations,function(city)
            data.portal.place=city
            operator()
        end)
    end
    local names={"현재 위치 자동"}
    for _,v in ipairs(destinations) do names[#names+1]=v end
    browse("소환 장소",names,function(v)
        if v == names[1] then data.place=nil else data.place=v end
        operator()
    end)
end
local serviceMarks={}
for i,caption in ipairs({"소환 (후불)","차원문 (선불)"}) do
    local button=hit(driver,6+(i-1)*135,146,135,34,function()
        if portal==(i==2) or not canEdit() then return end
        portal=i==2
        if portal and not canOffer(data.portal.place) then data.portal.place=nil end
        app.refresh()
    end,i==1 and "WakaoSummonService" or "WakaoPortalService")
    label(button,0,0,135,31,caption,12,white)
    serviceMarks[i]=box(button,6,31,123,2,{1,.84,.12})
end
hit(driver,6,180,270,31,setPlace,"WakaoSetPlace")
local function saveFee()
    local value=feeInput:GetText()
    if not value:match("^%d+$") or #value > 7 then
        fareError:SetText("0부터 9,999,999까지 숫자로 입력해 주세요.")
        return
    end
    if portal and tonumber(value)==0 then
        fareError:SetText("차원문은 1골드 이상 선불이에요.")
        return
    end
    settings().fee=tonumber(value).." 골드"
    operator()
end
feeInput:SetScript("OnEnterPressed",saveFee)
local function setFee()
    if not canEdit() then return end
    detail(portal and "차원문 요금 (선불)" or "소환 요금")
    local cfg=settings()
    farePanel:Show()
    farePlace:SetText(cfg.place or (portal and "목적지 미설정" or app.zone))
    fareLabel:SetText(portal and "승객 1명당 차원문 요금" or "승객 1명당 소환 요금")
    paymentRule:SetText(portal and "차원문은 반드시 선불이에요." or "소환 완료 후에만 요금을 받으세요.")
    paymentHint:SetText(portal and "골드를 받은 뒤 차원문을 열어 주세요." or "0골드로 저장하면 무료 소환이에요.")
    freePreset:SetShown(not portal)
    fareError:SetText("")
    feeInput:SetText(cfg.fee and cfg.fee:match("^%d+") or "")
    feeInput:SetFocus()
    actionText:SetText("요금 저장")
    action:SetScript("OnClick",saveFee)
    action:Show()
end
hit(driver,6,212,270,32,setFee,"WakaoSetFee")
local function fareText()
    local value=settings().fee
    return value=="0 골드" and "무료" or value or "미설정"
end
local function startDuty()
    if portal and not canOffer(data.portal.place) then return setPlace() end
    if not settings().fee or (portal and not settings().fee:match("^[1-9]%d* 골드$")) then return setFee() end
    if portal and (not app.zone or app.zone=="") then return notice("차원문","현재 위치를 확인한 뒤 다시 시도하세요.") end
    local target=settings().place or app.zone
    if not target or target=="" then return setPlace() end
    if not app.localServiceAllowed(app.zone) then
        return notice("출근","현재 위치에서는 우리 진영의 서비스를 제공할 수 없어요.")
    end
    if not app.placeAllowed(target) then
        return notice("목적지 선택","우리 진영이 이용할 수 있는 장소를 선택해 주세요.","장소 선택",setPlace)
    end
    local startingShift=duty=="off"
    duty,activePlace,activeOrigin="active",target,app.zone
    showWaiting(true)
    if startingShift and duty=="active" then playCallSound("startSound") end
end
local function dutyButton(x,w,title,fn,name,color)
    local b=hit(driver,x,249,w,42,fn,name)
    box(b,0,0,w,42,color)
    label(b,0,0,w,42,title,14,color==card and white or ink)
    return b
end
local yellow={1,.84,.12}
local start=dutyButton(6,270,"출근",startDuty,"WakaoStart",yellow)
local reopen=dutyButton(6,270,"콜 대기 화면",function() showWaiting() end,"WakaoReopen",yellow)
box(driver,6,301,270,126,card)
label(driver,16,304,125,28,"오늘의 근무 현황",14,white,"LEFT")
for i,title in ipairs({"오늘 수익","소환 완료","시간당 수익","평균 평점"}) do
    local x,y=15+((i-1)%2)*132,333+math.floor((i-1)/2)*46
    local u,v=({696,969,696,969})[i],i<3 and 780 or 874
    art(driver,x,y+10,21,21,u,v,u+43,v+43)
    label(driver,x+28,y,95,19,title,11,pale,"LEFT")
    if i==4 then
        shift.bar=app.starBar(driver,x+28,y+24,11,1)
        shift.bar(0)
        shift[i]=label(driver,x+90,y+18,44,24,"평가 없음",10,white,"LEFT")
    else
        shift[i]=label(driver,x+28,y+18,95,24,i==2 and "0회" or "0골드",14,white,"LEFT")
    end
end
box(driver,6,433,270,31,card)
label(driver,16,433,250,31,"호출 현황",12,white,"LEFT")
app.badge=label(driver,175,433,89,31,"출근 전",11,pale,"RIGHT")
hit(driver,6,433,270,31,function() app.calls() end)

local refreshWaiting
do
    local charcoal,muted={.17,.19,.23},{.71,.74,.79}
    local duration,barWidth=5,168
    local elapsed=0
    local function illuminate()
        -- Keep the panel lit after the first pass. Only the bar repeats.
        local t=app.option("reduceMotion") and 1 or elapsed/duration
        local fill=1-math.abs(1-t%2)
        waiting.glow:SetSize(math.max(1,260*math.min(1,t)),182)
        waiting.progress:SetSize(math.max(1,barWidth*fill),6)
    end
    showWaiting=function(starting)
        resetPages()
        if starting==true then elapsed=0 end
        returnToWaiting=false
        sheet:Hide()
        driver:Hide()
        waiting:Show()
        app.refresh()
    end
    logo(waiting,12,6,24)
    label(waiting,43,0,98,36,"WAKAO T",13,white,"LEFT")

    box(waiting,10,41,262,184,charcoal)
    box(waiting,11,42,260,182,{.042,.048,.061})
    waiting.glow=box(waiting,11,42,1,182,{.16,.13,.055})
    app.callTitle=label(waiting,12,80,258,42,"",26,yellow)
    local rail=box(waiting,57,132,barWidth,6,{.32,.29,.19})
    waiting.progress=box(waiting,57,132,1,6,yellow)
    waiting.progress:SetDrawLayer("ARTWORK")
    waiting:SetScript("OnUpdate",function(_,dt)
        if duty~="active" or app.option("reduceMotion") then return end
        elapsed=elapsed+dt
        illuminate()
    end)
    -- Reserve two lines for long routes so wrapping never displaces the fare.
    local route=label(waiting,15,145,252,42,"",13,white)
    route:SetWordWrap(true)
    local amount=label(waiting,15,188,252,26,"",14,white)
    local pause=hit(waiting,10,238,262,58,function()
        duty="paused"
        app.refresh()
    end,"WakaoPause")
    box(pause,0,0,262,58,{.84,.85,.88})
    label(pause,0,0,262,58,"콜 멈추기",20,ink)
    local resume=hit(waiting,10,238,262,58,startDuty,"WakaoResume")
    box(resume,0,0,262,58,yellow)
    label(resume,0,0,262,58,"콜 받기",19,ink)
    label(waiting,10,343,130,42,"호출 보기",14,muted)
    box(waiting,140,355,1,18,charcoal)
    label(waiting,142,343,130,42,"서비스 설정",14,muted)
    hit(waiting,10,343,130,42,function()
        app.calls()
    end,"WakaoCalls")
    hit(waiting,142,343,130,42,function()
        if canEdit() then operator() end
    end,"WakaoDutySettings")

    local track=box(waiting,10,458,262,54,charcoal)
    local hint=label(waiting,60,458,202,54,"밀어서 퇴근",17,white)
    local handle=place(CreateFrame("Button","WakaoStop",waiting),14,462,48,46)
    box(handle,0,0,48,46,{.35,.38,.43})
    label(handle,0,0,48,46,">",24,white)
    handle:RegisterForDrag("LeftButton")
    local originX
    local function position(dx)
        handle:ClearAllPoints()
        handle:SetPoint("TOPLEFT",14+dx,-462)
        hint:SetShown(dx<25)
        track:SetColorTexture(.17+dx/900,.19+dx/1100,.23,1)
    end
    local function reset()
        originX=nil
        handle:SetScript("OnUpdate",nil)
        position(0)
    end
    local function distance()
        return math.max(0,math.min(206,(GetCursorPosition()-originX)/handle:GetEffectiveScale()))
    end
    handle:SetScript("OnMouseDown",function(_,button)
        if button=="LeftButton" then originX=GetCursorPosition() end
    end)
    handle:SetScript("OnDragStart",function()
        originX=originX or GetCursorPosition()
        handle:SetScript("OnUpdate",function() position(distance()) end)
    end)
    handle:SetScript("OnDragStop",function()
        local finish=originX and distance()>=186
        reset()
        if finish then
            duty,activePlace="off",nil
            operator()
        end
    end)
    waiting:SetScript("OnHide",reset)
    refreshWaiting=function(name)
        local active=duty=="active"
        if portal then
            route:SetText(name.." > "..(data.portal.place or "목적지 선택"))
        else
            route:SetText(active and activePlace or data.place or name)
        end
        local price=fareText():gsub(" 골드","골드")
        amount:SetText(portal and "차원문 "..price or price)
        waiting.glow:SetShown(active)
        waiting.progress:SetShown(active)
        if active then illuminate() end
        pause:SetShown(active)
        resume:SetShown(not active)
        rail:SetShown(active)
    end
end

-- Resolve service locations only inside the travel app.
local hubs={
    ["오그리마"]=true, Orgrimmar=true, ["스톰윈드"]=true, ["스톰윈드 시"]=true,
    ["Stormwind City"]=true, Stormwind=true, ["아이언포지"]=true, Ironforge=true,
    ["썬더 블러프"]=true, ["Thunder Bluff"]=true, ["언더시티"]=true, Undercity=true,
    ["다르나서스"]=true, Darnassus=true, ["가젯잔"]=true, Gadgetzan=true,
    ["무법항"]=true, ["Booty Bay"]=true, ["눈망루 마을"]=true, Everlook=true,
    ["톱니항"]=true, Ratchet=true, ["불모의 땅"]=true, ["불모의땅"]=true, ["The Barrens"]=true,
}
local function serviceZone()
    local name=GetRealZoneText() or ""
    local _,kind=IsInInstance()
    if kind=="party" or kind=="raid" then return name end
    local sub=GetSubZoneText()
    if hubs[sub] then return sub,sub end
    if hubs[name] then return name,sub end
    local area=GetZoneText()
    return hubs[area] and area or name,sub
end
function app.pauseForZone()
    -- The network stops both kinds of sharing even when the phone is closed.
    if duty=="active" then
        duty="paused"
        app.refresh()
    end
end
function app.refresh(clockText)
    local sub
    if screen:IsShown() then app.zone,sub=serviceZone() end
    if duty=="active" and (portal or not data.place) and activeOrigin~=app.zone then duty="paused" end
    if app.syncRide then app.syncRide(duty) end
    if app.eats and app.eats.visible() then
        app.eats.refresh()
    elseif not screen:IsShown() and not settingsScreen:IsShown() then return end
    local time = clockText or app.phoneTime()
    for _,clock in ipairs(clocks) do clock:SetText(time) end
    if not screen:IsShown() then return end
    local name = app.zone ~= "" and app.zone or "위치 확인 중"
    if rider:IsShown() then
        updateBanner(app.zone,sub)
        origin:SetText(zoneSlot(sub) and sub or name)
    end
    here:SetText(name)
    local visibility=app.recruiting and "같은 진영에 공유 중" or "근무 중 (나만 보기)"
    if app.dispatch and app.dispatch.trip then visibility="호출 처리 중" end
    status:SetText(duty=="active" and visibility or duty=="paused" and "일시정지" or "출근 전")
    start:SetShown(duty=="off")
    reopen:SetShown(duty~="off")
    if waiting:IsShown() then refreshWaiting(name) end
    serviceMarks[1]:SetShown(not portal)
    serviceMarks[2]:SetShown(portal)
    placeLabel:SetText(portal and "차원문 목적지" or "소환 장소")
    feeLabel:SetText(portal and "선불 요금" or "소환 요금")
    destination:SetText((settings().place or ((portal or not app.localServiceAllowed(app.zone)) and "목적지 선택" or name.." (자동)")).."  >")
    fee:SetText(fareText().."  >")
end
local function launch()
    data=app.taxiProfile(WakaoDB)
    if not data then
        print("와카오 T · 진영을 확인한 후 다시 열어 주세요.")
        return
    end
    if app.eats then app.eats.hide() end
    settingsScreen:Hide()
    settingsIcon:Hide()
    icon:Hide()
    screen:Show()
    passenger()
end
app.mountMap(sheet,detail,browse,
    place,label,hit,box,destinations,function()
        if duty=="active" and app.placeAllowed(activePlace) and app.localServiceAllowed(app.zone) and (portal or data.place or app.zone==activePlace) then
            return activePlace,portal,settings().fee
        end
    end,function(city,isPortal)
        if not phone:IsShown() then phone:Show() end
        if not (screen:IsShown() and sheet:IsShown() and app.mapPanel:IsShown()) then launch() end
        if isPortal then selectPortal(city) else selectDestination(city) end
    end,portalDestinations)
if app.mountRides then
    app.mountRides({media=media,sheet=sheet,screen=screen,phone=phone,detail=detail,
        label=label,hit=hit,box=box,place=place,launch=launch,notice=notice,
        playMatchSound=function() playCallSound("requestSound") end,
        totals=totals,stars=stars,shift=shift,profile=profile,driver=driver,
        browse=browse,selectCity=selectDestination,selectPortal=selectPortal,showPlace=showPlace,
        back=leaveDetails,home=passenger,operator=operator})
end
icon = hit(phone,32,381,76,97,launch,"WakaoTaxiIcon")
icon:SetFrameLevel(phone:GetFrameLevel()+1)
if app.mountEats then
    app.eats=app.mountEats(phoneScreen,systemBars,place,box,label,hit,function()
        icon:Hide()
        settingsIcon:Hide()
    end)
end
