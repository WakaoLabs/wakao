-- Run with Lua 5.1 from the repository root.
local function noop() end
local frame = {}
for method in string.gmatch([[
    SetFrameStrata SetClampedToScreen SetMovable EnableMouse RegisterForDrag
    SetTexture SetVertexColor SetTexCoord SetFont SetWidth SetWordWrap SetJustifyH SetAllPoints SetTextColor SetShadowColor SetShadowOffset
    ClearAllPoints SetFrameLevel SetNormalTexture SetHighlightTexture
    RegisterEvent UnregisterEvent SetDrawLayer
]], "%S+") do frame[method] = noop end

function CreateFrame(_, name, parent)
    local f = setmetatable({ scripts = {}, parent = parent }, { __index = frame })
    if name then _G[name] = f end
    return f
end
function frame:CreateLine() error("Do not redraw launcher icons") end
frame.SetThickness, frame.SetStartPoint, frame.SetEndPoint = noop, noop, noop
local landscape, scenery
function frame:CreateTexture(_, layer)
    local t = CreateFrame()
    if layer == "BORDER" then landscape = t end
    return t
end
function frame:SetTexture(path) self.path = path end
function frame:CreateMaskTexture() return CreateFrame() end
function frame:AddMaskTexture(mask) assert(mask.path:find("TempPortraitAlphaMask")) end
function frame:HookScript(event, fn) self.scripts[event] = fn end
function frame:GetEffectiveScale() return 0.75 end
function frame:GetScale() return self.scale or 1 end
function frame:SetScale(value) self.scale=value end
GameTooltip = { Hide = noop }
local cursorX, cursorY
function GetCursorPosition() return cursorX * 0.75, cursorY * 0.75 end
function frame:SetTexCoord(l,r,t,b)
    if type(self.path)=="number" then
        assert(l==0 and t==0 and r>0 and r<=1 and b>0 and b<=1)
        return
    end
    assert(l > 0 and r < 1 and t > 0 and b < 1)
    if self.path=="Interface\\AddOns\\Wakao\\Places" then
        if self.w==139 and self.h==54 then
            assert(math.abs((r-l)/(b-t)-139/54)<0.0001)
            scenery=self
            self.zoneID=1+(l*2048-1)/170+12*math.floor((t+b)*1024/170)
            return
        end
        assert((r-l)*2048==168 and (b-t)*2048==168)
        self.slot=1+(l*2048-1)/170+12*(t*2048-1)/170
    else self.slot=nil end
    self.tile = (r-l > 0.95 and b-t > 0.95) and "full" or math.floor(l * 4) + 4 * math.floor(t * 3)
end
frame.SetColorTexture, frame.SetGradient = noop, noop
function CreateColor(...) return {...} end
local sub, instance, area = "", "none", ""
function GetSubZoneText() return sub end
function IsInInstance() return instance ~= "none", instance end
function GetZoneText() return area end
local texts = {}
function frame:CreateFontString()
    local t = CreateFrame(nil,nil,self)
    texts[#texts + 1] = t
    return t
end
function frame:SetText(value) self.text = value end
function frame:GetText() return self.text end
function frame:GetScript(event) return self.scripts[event] end
function frame:SetShown(v) if v then self:Show() else self:Hide() end end
frame.SetAutoFocus, frame.SetMaxLetters, frame.SetFocus, frame.ClearFocus, frame.SetNumeric = noop, noop, noop, noop, noop
function frame:SetSize(w,h) self.w,self.h = w,h end
function frame:GetWidth() return self.w end
function frame:GetHeight() return self.h end
function frame:GetFrameLevel() return 1 end
function frame:SetPoint(...) self.point = {...} end
function frame:SetScript(event, fn) self.scripts[event] = fn end
function frame:RegisterForClicks(click) self.click = click end
function frame:IsShown() return self.visible end
function frame:Show() self.visible = true; if self.scripts.OnShow then self.scripts.OnShow(self) end end
function frame:Hide()
    self.visible = false
    if self.scripts.OnHide then self.scripts.OnHide(self) end
end
function frame:StartMoving() self.moving = true end
function frame:StopMovingOrSizing() self.moving = false end
function frame:GetCenter() return 600, 450 end
function UnitGUID() return "Mock-Player" end
function GetGameTime() return 9, 5 end
function GetRealZoneText() return "오그리마" end
UIParent, Minimap = CreateFrame(), CreateFrame()
UIParent:SetSize(1200,900)
Minimap:SetSize(140,140)
local taxiApp,plays=nil,0
SOUNDKIT={READY_CHECK=8960}
function PlaySound(path,channel)
    assert(path==SOUNDKIT.READY_CHECK and channel=="SFX")
    plays=plays+1
    return true
end
local function login(withApps)
    UISpecialFrames, SlashCmdList = {}, {}
    local app = {}
    taxiApp=app
    assert(loadfile("Wakao/Wakao.lua"))("Wakao",app)
    for _,file in ipairs({"Dispatch","Discovery","Party","RideUI"}) do
        assert(loadfile("Wakao/"..file..".lua"))("Wakao",app)
    end
    assert(loadfile("Wakao/Map.lua"))("Wakao",app)
    assert(loadfile("Wakao/Taxi.lua"))("Wakao",app)
    if withApps then
        for _,entry in ipairs({{"eats","와팡이츠"},{"wamong","와몽"}}) do
            app.registerSettings(entry[1],entry[2],{sound=true},{{"알림",{"sound","앱 알림음","독립 설정 테스트"}}})
        end
    end
    local f = WakaoPhone
    f.scripts.OnEvent(f, "ADDON_LOADED", "Other")
    assert(not SlashCmdList.WAKAOPHONE)
    f.scripts.OnEvent(f, "ADDON_LOADED", "Wakao")
    assert(not f:IsShown() and UISpecialFrames[1] == "WakaoPhone")
    assert(SLASH_WAKAOPHONE1 == "/wakao" and SLASH_WAKAOPHONE2 == "/와카오")
    assert(WakaoMinimapButton.click == "LeftButtonUp")
    return f
end
local faction="Alliance"
function UnitFactionGroup(unit) assert(unit=="player"); return faction end
local f = login()
SlashCmdList.WAKAOPHONE()
assert(f:IsShown() and f.point[1] == "BOTTOMRIGHT")
assert(texts[2].text == "09:05" and taxiApp.zone == nil)
for _,s in ipairs(texts) do
    if s.parent==f then assert(s==texts[1] or s==texts[2],"phone home should only show clocks") end
end
function GetGameTime() return 12, 34 end
function GetRealZoneText() return "서부 몰락지대" end
f.scripts.OnUpdate(f, 1)
assert(texts[1].text == "12:34" and texts[2].text == "12:34")
do
    local stamp=86400+15*3600-1
    function GetServerTime() return stamp end
    f.scripts.OnUpdate(f,1)
    assert(texts[1].text=="23:59" and texts[2].text=="23:59")
    stamp=stamp+1
    f.scripts.OnUpdate(f,1)
    assert(texts[1].text=="00:00" and texts[2].text=="00:00")
    stamp=21*3600
    f.scripts.OnUpdate(f,1)
    assert(texts[2].text=="06:00" and landscape.path:find("Morning"))
    stamp=0
    function time() return 9*3600 end
    f.scripts.OnUpdate(f,1)
    assert(texts[2].text=="18:00" and landscape.path:find("Evening"))
    GetServerTime,time=nil,nil
end
assert(taxiApp.zone == nil)
local hour, region
function GetGameTime() return hour, 0 end
function GetRealZoneText() return region end
local function noLocation() error("phone home requested player location") end
local real,zone,subzone,inside=GetRealZoneText,GetZoneText,GetSubZoneText,IsInInstance
GetRealZoneText,GetZoneText,GetSubZoneText,IsInInstance=noLocation,noLocation,noLocation,noLocation
for _,side in ipairs({"Alliance","Horde"}) do
    faction=side
    for _,h in ipairs({5,6,17,18,0}) do
        hour=h
        f.scripts.OnUpdate(f,1)
        local phase=(h==6 or h==17) and "Morning" or "Evening"
        assert(landscape:IsShown() and landscape.path=="Interface\\AddOns\\Wakao\\"..side..phase)
    end
end
faction=nil
f.scripts.OnUpdate(f,1)
assert(not landscape:IsShown())
faction="Horde"
f.scripts.OnUpdate(f,1)
assert(landscape:IsShown())
GetRealZoneText,GetZoneText,GetSubZoneText,IsInInstance=real,zone,subzone,inside
region,sub="타나리스",""
print("PASS: four faction wallpapers, 06/18 boundaries, unknown faction, no home zone reads")
WakaoMinimapButton.scripts.OnClick()
assert(not f:IsShown())
WakaoMinimapButton.scripts.OnClick()
f.scripts.OnDragStart(f)
assert(f.moving)
f.scripts.OnDragStop(f)
assert(not f.moving and WakaoDB.position.x == 0.5 and WakaoDB.position.y == 0.5)
_G[UISpecialFrames[1]]:Hide()
assert(not f:IsShown())
UIParent:SetSize(1600,1000)
f = login()
SlashCmdList.WAKAOPHONE()
assert(f.point[1] == "CENTER" and f.point[4] == 800 and f.point[5] == 500)
f.scripts.OnDragStart(f)
SlashCmdList.WAKAOPHONE()
assert(not f.moving)
WakaoDB.position = { x = "bad" }
SlashCmdList.WAKAOPHONE()
assert(f.point[1] == "BOTTOMRIGHT")
for _, button in ipairs({ WakaoHomeButton, WakaoBackButton }) do
    assert(button.parent == f and button.click == "LeftButtonUp")
    button.scripts.OnClick(button)
    assert(not f:IsShown())
    SlashCmdList.WAKAOPHONE()
end
assert(WakaoHomeButton.point[2] == 0 and WakaoBackButton.point[2] == 77)
print("PASS: home and back navigation")
f:Hide()
local b = WakaoMinimapButton
assert(b.point[4] < 0 and b.point[5] > 0)
b.scripts.OnMouseDown(b)
b.scripts.OnDragStart(b)
for _, xy in ipairs({{700,450},{600,510},{550,450},{600,420},{600,450}}) do
    cursorX, cursorY = xy[1], xy[2]
    b.scripts.OnUpdate(b)
    local x, y = b.point[4], b.point[5]
    assert(math.abs(x*x + y*y - 73*73) < 0.001)
    assert(math.abs(x*(cursorY-450)-y*(cursorX-600)) < 0.001)
    assert(x*(cursorX-600)+y*(cursorY-450) >= 0)
end
b.scripts.OnDragStop(b)
b.scripts.OnClick(b)
assert(not b.scripts.OnUpdate and not f:IsShown())
assert(math.abs(WakaoDB.minimapAngle + math.pi/2) < 0.001)
b.scripts.OnMouseDown(b)
b.scripts.OnClick(b)
assert(f:IsShown())
f = login()
assert(WakaoMinimapButton.point[5] == -73)
Minimap:SetSize(200,200)
Minimap.scripts.OnSizeChanged()
assert(WakaoMinimapButton.point[5] == -103)
print("PASS: minimap masks, scaled cursor, ring, drag vs click, login and resize")
print("PASS: load, slash aliases, minimap, clock, ESC registration, drag, reload, invalid position")
local function click(b)
    local p = b
    while p do
        assert(p.visible ~= false, "hidden button or ancestor")
        p=p.parent
    end
    b.scripts.OnClick(b)
end
SlashCmdList.WAKAOPHONE()
click(WakaoTaxiIcon)
assert(WakaoPassenger:IsShown() and not WakaoDriver:IsShown())
do
    function GetServerTime() return 86400+65*60 end
    f.scripts.OnUpdate(f,1)
    local clocks,homeClocks=0,0
    for _,s in ipairs(texts) do
        if s.text=="10:05" then
            clocks=clocks+1
            if s.parent==f then homeClocks=homeClocks+1 end
        end
    end
    assert(clocks>2 and homeClocks==2)
    GetServerTime=nil
    print("PASS: KST midnight, wallpaper boundaries, fallback and shared app clocks")
end
assert(scenery:IsShown() and scenery.zoneID==53)
for _,sample in ipairs({
    {"불모의땅","",46},{"불모의 땅","십자로",90},{"불모의 땅","톱니항",89},
    {"스톰윈드 시","",1},{"오닉시아의 둥지","톱니항",39,"raid"},
    {"","",false},{"타나리스","",53},
}) do
    region,sub,instance=sample[1],sample[2],sample[4] or "none"
    f.scripts.OnUpdate(f,1)
    assert((scenery:IsShown() and scenery.zoneID or false)==sample[3],region)
end
print("PASS: location banner crop, region, subzone, raid, missing location and recovery")
local guild = "달빛여행단"
local portraitUpdates=0
function UnitName(unit) assert(unit=="player"); return "별빛나그네" end
function UnitClass(unit) assert(unit=="player"); return "흑마법사","WARLOCK" end
function UnitLevel(unit) assert(unit=="player"); return 60 end
function GetGuildInfo(unit) assert(unit=="player"); return guild end
function GetRealmName() return "테스트서버" end
function SetPortraitTexture(t,unit) assert(unit=="player"); portraitUpdates=portraitUpdates+1 end
RAID_CLASS_COLORS={WARLOCK={r=.5,g=.2,b=.8}}
function GetServerTime() return 1700000000 end
local function contains(value)
    for _,s in ipairs(texts) do if s.text==value then return true end end
end
click(WakaoPassengerNav5)
assert(WakaoProfile:IsShown() and not WakaoPassenger:IsShown())
for _,value in ipairs({"0회","0골드","평가 없음"}) do
    local count=0
    for _,s in ipairs(texts) do
        if s.parent==WakaoProfile and s.text==value then count=count+1 end
    end
    assert(count==2,value)
end
assert(contains("별빛나그네") and contains("Lv. 60  ·  흑마법사") and contains("테스트서버  ·  달빛여행단"))
assert(portraitUpdates==1)
WakaoProfile.scripts.OnEvent(WakaoProfile,"UNIT_PORTRAIT_UPDATE","target")
assert(portraitUpdates==1)
guild=nil
WakaoProfile.scripts.OnEvent(WakaoProfile,"PLAYER_GUILD_UPDATE")
assert(contains("테스트서버") and not contains("테스트서버  ·  달빛여행단"))
for i=1,3 do
    click(_G["WakaoProfileRow"..i])
    assert(WakaoDetails:IsShown() and not WakaoProfile:IsShown())
    click(WakaoBackButton)
    assert(WakaoProfile:IsShown() and not WakaoDetails:IsShown())
end
click(WakaoProfileNav3)
assert(WakaoPassenger:IsShown() and not WakaoProfile:IsShown())
click(WakaoOpenGuide)
assert(WakaoGuide:IsShown() and contains("소환이 완료되지 않으면 요금은 없어요."))
for role=1,4 do
    click(_G["WakaoGuideTab"..role])
    assert(WakaoGuideExplanation:IsShown())
    click(WakaoGuideStep1)
    assert(not WakaoGuideExplanation:IsShown())
    for i=1,7 do
        click(_G["WakaoGuideStep"..i])
        assert(WakaoGuideExplanation:IsShown())
        assert(-WakaoGuideExplanation.point[3]+WakaoGuideExplanation.h <= 441)
        if i==5 and role==1 then assert(contains("요금 지불")) end
        if i==6 and role==2 then assert(contains("요금 수령과 평가")) end
        if role>2 then assert(contains("차원문은 열기 전에 선불 결제")) end
        if i==4 and role==3 then assert(contains("차원문 열기 전 선불 결제")) end
        if i==5 and role==4 then assert(contains("선불 수령 확인")) end
    end
end
assert(WakaoDB.taxi.mode=="rider")
click(WakaoBackButton)
assert(WakaoPassenger:IsShown())
click(WakaoSearchOpen)
assert(not WakaoGuide:IsShown())
print("PASS: guide tabs, all 28 rows, accordion, bounds, back and search")
WakaoTaxiSearch:SetText("가젯")
WakaoTaxiSearch.scripts.OnTextChanged()
click(WakaoResult1)
click(WakaoTaxiAction)
assert(WakaoDB.taxi.favorites[1]=="가젯잔")
click(WakaoPTab2)
assert(WakaoDriver:IsShown() and not WakaoPassenger:IsShown())
click(WakaoDriverNav5)
click(WakaoProfileRow3)
click(WakaoResult1)
assert(WakaoDetails:IsShown())
click(WakaoBackButton)
assert(WakaoResult1.title.text=="가젯잔" and not WakaoPlaceCard:IsShown())
click(WakaoBackButton)
assert(WakaoProfile:IsShown())
click(WakaoBackButton)
assert(WakaoDriver:IsShown() and not WakaoProfile:IsShown())
print("PASS: profile, live portrait, guild, both modes, history, ledger, favorites and return")
local stats={}
for _,s in ipairs(texts) do
    if s.parent==WakaoDriver then stats[s.text]=(stats[s.text] or 0)+1 end
end
assert(stats["0골드"]==2 and stats["0회"]==1 and stats["평가 없음"]==1 and not stats["—"])
click(WakaoStart)
assert(WakaoFarePanel:IsShown())
for _,v in ipairs({"","-1","1.5","12345678"}) do
    WakaoFeeInput:SetText(v)
    click(WakaoTaxiAction)
    assert(not WakaoDB.taxi.fee and WakaoDetails:IsShown())
end
click(WakaoFare0)
WakaoFeeInput.scripts.OnEnterPressed()
assert(WakaoDB.taxi.fee=="0 골드" and contains("무료  >"))
click(WakaoStart)
assert(WakaoWaiting:IsShown() and not WakaoDetails:IsShown() and contains("콜 대기중"))
local function checkWaitingFare(expected)
    local found=false
    for _,s in ipairs(texts) do
        if s.parent==WakaoWaiting then
            assert(not s.text:find("선불") and not s.text:find(".  .  .",1,true))
            if s.text==expected then found=true end
        end
    end
    assert(found,expected)
end
checkWaitingFare("무료")
assert(not WakaoPreviewCall and not WakaoDutyNews and not WakaoDutyMenu)
assert(plays==1 and taxiApp.onIncomingCall() and plays==2)
click(WakaoDutySettings)
assert(WakaoDetails:IsShown() and not WakaoDriver:IsShown())
assert(contains("장소와 요금은 일시정지한 뒤 변경할 수 있어요."))
click(WakaoTaxiAction)
assert(WakaoWaiting:IsShown() and WakaoPause:IsShown() and plays==2)
local bar=WakaoWaiting.progress
assert(bar.w==1)
for i,width in ipairs({42,84,126,168,126,84,42,1,42}) do
    for _,dt in ipairs({.125,.375,.25,.5}) do
        WakaoWaiting.scripts.OnUpdate(WakaoWaiting,dt)
    end
    assert(bar.w==width and bar.h==6)
    assert(WakaoWaiting.glow.w==math.min(260,65*i))
end
click(WakaoCalls)
assert(WakaoDetails:IsShown())
click(WakaoBackButton)
assert(WakaoWaiting:IsShown())
assert(WakaoPause:IsShown() and not WakaoStart:IsShown())
assert(not WakaoDutyBack and not contains("< 뒤로가기"))
click(WakaoBackButton)
assert(WakaoDriver:IsShown() and plays==2)
click(WakaoSetFee)
assert(not WakaoFarePanel:IsShown())
click(WakaoBackButton)
click(WakaoReopen)
sub="톱니항"
f.scripts.OnUpdate(f,1)
assert(WakaoResume:IsShown() and contains("톱니항 (자동)  >"))
click(WakaoResume)
assert(plays==3 and bar:IsShown() and bar.w==1)
assert(WakaoPause:IsShown())
click(WakaoPause)
assert(not bar:IsShown() and not taxiApp.onIncomingCall() and plays==3)
assert(WakaoResume:IsShown())
click(WakaoDutySettings)
sub=""
f.scripts.OnUpdate(f,1)
click(WakaoSetPlace)
click(WakaoResult2)
assert(WakaoDB.taxi.place=="스톰윈드")
click(WakaoSetFee)
click(WakaoFare3)
click(WakaoTaxiAction)
assert(WakaoDB.taxi.fee=="3 골드")
click(WakaoReopen)
click(WakaoResume)
assert(WakaoPause:IsShown())
local function swipe(dx)
    cursorX=100
    local s=WakaoStop.scripts
    s.OnMouseDown(WakaoStop,"LeftButton")
    s.OnDragStart(WakaoStop)
    cursorX=100+dx
    s.OnUpdate(WakaoStop)
    s.OnDragStop(WakaoStop)
end
swipe(110)
assert(WakaoWaiting:IsShown() and WakaoStop.point[2]==14)
swipe(200)
assert(not taxiApp.onIncomingCall() and plays==4)
assert(WakaoStart:IsShown() and not WakaoWaiting:IsShown())
click(WakaoSetFee)
click(WakaoFare10)
WakaoFeeInput.scripts.OnEscapePressed()
assert(WakaoDB.taxi.fee=="3 골드")
print("PASS: driver statistics, free and paid fares, validation, cancel, pause, resume, stop")
click(WakaoStart)
assert(WakaoWaiting:IsShown() and not WakaoDB.taxi.active)
click(WakaoBackButton)
assert(WakaoDriver:IsShown())
click(WakaoReopen)
click(WakaoHomeButton)
click(WakaoTaxiIcon)
assert(WakaoPassenger:IsShown() and not WakaoWaiting:IsShown())
assert(taxiApp.onIncomingCall() and plays==6)
click(WakaoPTab2)
click(WakaoReopen)
assert(WakaoWaiting:IsShown())
print("PASS: direct dispatch screen, calls, pause, settings, reopen, scaled slide cancellation and checkout")
assert(WakaoPause:IsShown())
click(WakaoHomeButton)
assert(f:IsShown() and not WakaoTaxi:IsShown())
f:Hide()
f=login()
SlashCmdList.WAKAOPHONE()
WakaoDB.taxi.mode="driver"
click(WakaoTaxiIcon)
assert(WakaoPassenger:IsShown() and not WakaoDriver:IsShown())
click(WakaoPTab2)
assert(WakaoDriver:IsShown())
assert(WakaoStart:IsShown() and WakaoDB.taxi.fee=="3 골드" and WakaoDB.taxi.place=="스톰윈드")
click(WakaoDTab1)
click(WakaoPTab4)
click(WakaoResult1)
click(WakaoTaxiAction)
assert(#WakaoDB.taxi.favorites==0)
click(WakaoBackButton)
assert(not WakaoTaxi:IsShown())
print("PASS: taxi launch, destinations, favorites, driver settings, tabs, persistence and back")
click(WakaoTaxiIcon)
local function results()
    local names={}
    for i=1,9 do
        local b=_G["WakaoResult"..i]
        if b:IsShown() then names[#names+1]=b.title.text end
    end
    return names
end
local function query(term)
    WakaoTaxiSearch:SetText(term)
    WakaoTaxiSearch.scripts.OnTextChanged()
    return table.concat(results(),",")
end
local all,seen={},{}
for i,total in ipairs({6,32,3,98}) do
    click(_G["WakaoCategory"..i])
    if i==3 then assert(table.concat(results(),",")=="오닉시아의 둥지,지하굴,하이잘 정상") end
    local first=results()[1]
    local count=0
    for page=1,math.ceil(total/9) do
        for _,name in ipairs(results()) do
            assert(not seen[name],name)
            seen[name]=i
            all[#all+1]=name
            count=count+1
        end
        click(WakaoNextPage)
    end
    assert(count==total)
    if total>9 then
        local lastPage=table.concat(results(),",")
        click(WakaoResult1)
        click(WakaoBackButton)
        assert(not WakaoPlaceCard:IsShown() and table.concat(results(),",")==lastPage)
    end
    for page=1,math.ceil(total/9) do click(WakaoPreviousPage) end
    assert(results()[1]==first)
    click(WakaoBackButton)
end
for _,v in ipairs({"영주의 전당","로데론의 폐허","발굴 현장: 저습지","달라란","가라앉은 도시","크롤도크 보루","알카즈 감옥","검은아귀 요새","구체자의 정원"}) do
    assert(seen[v]==2,v)
end
for _,v in ipairs({"하이잘 산","강물터","제프라스 섬","셴드랄라스"}) do assert(seen[v]==4,v) end
click(WakaoSearchOpen)
for i=1,2 do
    assert(query("레이드")=="오닉시아의 둥지,지하굴,하이잘 정상")
    assert(query("공격대")=="오닉시아의 둥지,지하굴,하이잘 정상")
    assert(query("하이잘")=="하이잘 정상,하이잘 산")
    assert(query("십자로")=="크로스로드")
    assert(query("가라앉은사원")=="아탈학카르 신전")
    for _,v in ipairs({"줄구룹","화산 심장부","검은날개 둥지"}) do assert(query(v)=="") end
    for _,v in ipairs(all) do assert(query(v):find(v,1,true),v) end
    if i==1 then
        click(WakaoBackButton)
        click(WakaoPTab2)
        click(WakaoSetPlace)
    end
end
query("지하굴")
click(WakaoResult1)
assert(WakaoDB.taxi.place=="지하굴")
print("PASS: 139 Forever destinations, pagination, role parity, aliases and raid selection")
click(WakaoDTab1)
for id,name in ipairs(all) do
    click(WakaoSearchOpen)
    query(name)
    local row
    for i,v in ipairs(results()) do if v==name then row=_G["WakaoResult"..i] end end
    assert(row and row.picture.slot==id,name)
    click(row)
    assert(WakaoPlaceCard:IsShown() and WakaoPlaceCard.title.text==name)
    assert(WakaoPlaceCard.picture.slot==id,name)
    click(WakaoTaxiAction)
    assert(WakaoShortcut1:IsShown() and WakaoShortcut1.pic.slot==id,name)
    assert(not WakaoShortcut2:IsShown())
    click(WakaoPTab4)
    assert(WakaoResult1.picture.slot==id and not WakaoPlaceCard:IsShown())
    click(WakaoResult1)
    assert(WakaoPlaceCard.picture.slot==id)
    click(WakaoTaxiAction)
end
assert(#WakaoDB.taxi.favorites==0)
for i=1,5 do
    local shortcut = _G["WakaoShortcut"..i]
    assert(not shortcut:IsShown() and shortcut.destination==nil)
end
print("PASS: 139 unique artwork slots across search, detail, shortcut and favorites")
faction="Alliance"
local allPortals="스톰윈드,아이언포지,다르나서스,오그리마,언더시티,썬더 블러프"
assert(contains("이용자 모드"))
assert(not WakaoCategory6 and WakaoCategory4.w==84 and WakaoCategory5.w==84)
click(WakaoCategory5)
assert(contains("아직 완료한 소환이 없어요."))
click(WakaoBackButton)
click(WakaoPTab4)
assert(contains("목적지를 검색해서 즐겨찾기에 추가해 보세요."))
click(WakaoBackButton)
click(WakaoMapOpen)
click(WakaoMapPortal)
assert(query("")==allPortals)
click(WakaoResult1)
assert(WakaoPlaceCard.title.text=="스톰윈드 차원문  /  선불")
assert(contains("이용하기") and not contains("지도에서 보기"))
click(WakaoTaxiAction)
click(WakaoBackButton)
assert(WakaoPlaceCard:IsShown())
click(WakaoBackButton)
click(WakaoBackButton)
assert(WakaoMapPanel:IsShown())
click(WakaoBackButton)
faction="Horde"
click(WakaoMapOpen)
click(WakaoMapPortal)
assert(query("")==allPortals)
assert(query("다르나")=="다르나서스")
click(WakaoResult1)
assert(WakaoPlaceCard.title.text=="다르나서스 차원문  /  선불")
click(WakaoBackButton)
assert(WakaoTaxiSearch:GetText()=="다르나")
click(WakaoBackButton)
click(WakaoBackButton)
click(WakaoPTab2)
click(WakaoPortalService)
assert(WakaoDriver:IsShown() and not WakaoDetails:IsShown())
click(WakaoStart)
assert(query("")==allPortals)
click(WakaoResult1)
assert(WakaoDB.taxi.portal.place=="스톰윈드")
click(WakaoStart)
assert(WakaoFarePanel:IsShown() and not WakaoFare0:IsShown())
WakaoFeeInput:SetText("0")
click(WakaoTaxiAction)
assert(not WakaoDB.taxi.portal.fee and WakaoDetails:IsShown())
WakaoFeeInput:SetText("2")
click(WakaoTaxiAction)
assert(WakaoDB.taxi.portal.fee=="2 골드" and WakaoDB.taxi.fee=="3 골드")
click(WakaoStart)
checkWaitingFare("차원문 2골드")
click(WakaoDutySettings)
assert(WakaoDetails:IsShown() and not WakaoDriver:IsShown())
click(WakaoBackButton)
assert(WakaoWaiting:IsShown())
click(WakaoPause)
click(WakaoDutySettings)
click(WakaoSummonService)
click(WakaoSetFee)
assert(WakaoFeeInput:GetText()=="3" and WakaoFare0:IsShown())
print("PASS: both factions, portal dispatch without learned spells, prepaid fare and separate summon settings")
-- Two simulated party members. No real addon messages are sent by this test.
local packets,now={},0
function GetTime() return now end
function IsInGroup(category) return category==nil end
function IsInRaid() return false end
function UnitExists(unit) return unit=="party1" end
function UnitFullName(unit) return unit=="player" and "나" or "기사","테스트" end
function GetServerTime() return 1700000000+math.floor(now) end
function GetNormalizedRealmName() return "테스트" end
C_ChatInfo={
    RegisterAddonMessagePrefix=function(k) return k=="WakaoRide2" end,
    SendAddonMessage=function(k,msg,ch)
        assert(k=="WakaoRide2" and ch=="PARTY")
        packets[#packets+1]=msg
    end,
}
local zone={name="불모의 땅",mapID=1413,mapType=3,parentMapID=1414}
local city={name="오그리마",mapID=1454,mapType=3,parentMapID=1414}
function CreateVector2D(x,y) return {x=x,y=y} end
local available=true
C_Map={
    GetMapChildrenInfo=function() return {zone,city} end,
    GetBestMapForUnit=function() if available then return 1413 end end,
    GetMapInfo=function(id) return id==1414 and {name="칼림도어"} or id==1413 and zone or city end,
    GetWorldPosFromMapPos=function(id,point) return 1,point end,
    GetMapPosFromWorldPos=function(_,point,id) if id==1414 then return id,point end end,
    GetPlayerMapPosition=function(id,unit)
        if id==1413 or id==1414 then return {x=unit=="player" and .25 or .75,y=.5} end
    end,
    GetMapArtLayers=function() return {{layerWidth=1002,layerHeight=668,tileWidth=256,tileHeight=256}} end,
    GetMapArtLayerTextures=function() return {1,2,3,4,5,6,7,8,9,10,11,12} end,
}
f:Hide()
f=login()
SlashCmdList.WAKAOPHONE()
click(WakaoTaxiIcon)
click(WakaoMapOpen)
assert(WakaoMapPanel:IsShown() and contains("불모의 땅"))
local function partyPacket(sender,packet)
    WakaoMapChannel.scripts.OnEvent(WakaoMapChannel,"CHAT_MSG_ADDON","WakaoRide2",packet,"PARTY",sender)
    WakaoMapPanel.scripts.OnUpdate(WakaoMapPanel,.6)
end
partyPacket("외부","D|P|오그리마|3|1413|0")
assert(not contains("지도에 표시된 파티 기사 1명"))
partyPacket("기사","D|P|오그리마|3|1413|0")
assert(contains("지도에 표시된 파티 기사 1명") and #packets==0)
now=35
WakaoMapPanel.scripts.OnUpdate(WakaoMapPanel,.6)
assert(not contains("지도에 표시된 파티 기사 1명"))
click(WakaoMapPortal)
click(WakaoResult4)
click(WakaoPlaceMap)
assert(WakaoMapPanel:IsShown() and WakaoRidePortal:IsShown() and WakaoRidePortal.check:IsShown())
assert(not WakaoMapBoth and not WakaoMapClear)
click(WakaoRideCall)
assert(#packets==0)
click(WakaoBackButton)
partyPacket("기사","D|P|스톰윈드|2|1413|0")
assert(WakaoRidePortal.price.text=="기사 없음")
partyPacket("기사","D|P|오그리마|3|1413|0")
assert(WakaoRidePortal.price.text=="1명  ·  3골드")
click(WakaoRideSummon)
assert(WakaoRideSummon.check:IsShown() and WakaoRideSummon.price.text=="기사 없음")
click(WakaoRidePortal)
click(WakaoRideCall)
click(WakaoDispatch2)
click(WakaoDispatch1)
assert(#packets==1 and packets[1]:find("@기사%-테스트|R|") and taxiApp.dispatch.trip)
local rideID=taxiApp.dispatch.trip.id
partyPacket("기사","@나-테스트|A|"..rideID)
assert(WakaoDispatch1.text.text=="거래 완료")
click(WakaoDispatch1)
partyPacket("기사","@나-테스트|F|"..rideID)
assert(WakaoScore4:IsShown())
do
    local parent=CreateFrame("Frame")
    local tex={}
    local create=parent.CreateTexture
    function parent:CreateTexture(...)
        tex[#tex+1]=create(self,...)
        return tex[#tex]
    end
    local bar=taxiApp.starBar(parent,0,0,20,1)
    bar(3.5)
    assert(tex[6]:IsShown() and tex[8].w==10 and not tex[10]:IsShown())
    bar()
    assert(not tex[8]:IsShown())
end
click(WakaoScore2)
click(WakaoScore4)
assert(contains("4점 / 5점    ·    등록 전까지 바꿀 수 있어요."))
click(WakaoDispatch2)
partyPacket("기사","@나-테스트|Y|"..rideID.."|4")
assert(taxiApp.dispatch:stats().records[1].sent==4)
click(WakaoBackButton)
assert(WakaoMapPanel:IsShown())
packets={}
click(WakaoRideSummon)
click(WakaoBackButton)
assert(WakaoPlaceCard:IsShown() and WakaoPlaceCard.title.text=="오그리마 차원문  /  선불")
click(WakaoBackButton)
assert(WakaoResult4.title.text=="오그리마")
click(WakaoBackButton)
assert(WakaoMapPanel:IsShown())
click(WakaoBackButton)
click(WakaoSearchOpen)
query("톱니항")
click(WakaoResult1)
click(WakaoPlaceMap)
assert(not WakaoRidePortal:IsShown() and WakaoRideSummon.check:IsShown())
partyPacket("기사","D|S|톱니항|0||0")
assert(WakaoRideSummon.price.text=="1명  ·  무료")
WorldMapFrame=CreateFrame()
WorldMapFrame:Show()
WorldMapFrame.ScrollContainer=CreateFrame()
WorldMapFrame.ScrollContainer.Child=CreateFrame()
WorldMapFrame.ScrollContainer.Child:SetSize(1002,668)
function WorldMapFrame:GetMapID() return 1413 end
WakaoMapTicker.scripts.OnUpdate(WakaoMapTicker,.5)
click(WakaoWorldDestination)
assert(WakaoPlaceCard.title.text=="불모의 땅")
click(WakaoPlaceMap)
click(WakaoBackButton)
click(WakaoBackButton)
assert(WakaoMapPanel:IsShown())
click(WakaoBackButton)
click(WakaoBackButton)
assert(WakaoTaxiSearch:GetText()=="톱니항")
click(WakaoBackButton)
click(WakaoMapOpen)
assert(not WakaoRideSummon.parent:IsShown())
available=false
WakaoMapPanel.scripts.OnUpdate(WakaoMapPanel,.6)
assert(contains("이 지역의 지도 정보가 없어요."))
click(WakaoBackButton)
available=true
click(WakaoPTab2)
click(WakaoSetPlace)
query("스톰윈드")
click(WakaoResult1)
click(WakaoStart)
assert(#packets==0)
click(WakaoMapShare)
assert(WakaoDetails:IsShown() and #packets==0)
click(WakaoTaxiAction)
assert(packets[1]=="D|S|스톰윈드|3||0")
local priorSounds=plays
partyPacket("기사","@다른기사-테스트|R|123-1|S|스톰윈드|3|")
partyPacket("기사","@나-테스트|R|123-2|S|스톰윈드|9|")
assert(plays==priorSounds)
partyPacket("기사","@나-테스트|R|123-3|S|스톰윈드|3|")
partyPacket("기사","@나-테스트|R|123-3|S|스톰윈드|3|")
assert(plays==priorSounds+1)
print("PASS: service selection, matching party offers, targeted call, fare validation and duplicate suppression")
click(WakaoPause)
assert(not taxiApp.mapSharing() and #taxiApp.dispatch.queue==0)
print("PASS: map tiles, separate zone views, world map, missing position, opt-in party markers, sender check, expiry and pause")
click(WakaoHomeButton)
assert(WakaoOpenSettings.parent==f and WakaoOpenSettings:IsShown())
assert(WakaoOpenSettings.w==WakaoTaxiIcon.w and WakaoOpenSettings.h==WakaoTaxiIcon.h)
assert(-WakaoOpenSettings.point[3]+WakaoOpenSettings.h<=-WakaoTaxiIcon.point[3])
click(WakaoOpenSettings)
assert(WakaoPhoneSettings:IsShown() and not WakaoTaxi:IsShown() and WakaoSetting1.value.text=="100%")
click(WakaoSetting1)
assert(f:GetScale()==1.15)
click(WakaoSetting2)
f.scripts.OnDragStart(f)
assert(not f.moving)
click(WakaoSetting3)
assert(not WakaoMinimapButton:IsShown())
click(WakaoSetting4)
click(WakaoSetting5)
assert(not WakaoDB.position and not WakaoDB.minimapAngle)
click(WakaoSettingsGroup2)
click(WakaoSetting2)
click(WakaoSetting4)
click(WakaoSettingsDone)
assert(not WakaoPhoneSettings:IsShown() and WakaoTaxiIcon:IsShown())
click(WakaoTaxiIcon)
assert(not WakaoOpenSettings:IsShown())
local before=plays
function PlaySound(path,ch)
    assert(ch=="Master")
    plays=plays+1
    return true
end
click(WakaoPTab2)
click(WakaoReopen)
click(WakaoResume)
assert(plays==before and WakaoWaiting.progress.w==168)
assert(taxiApp.onIncomingCall() and plays==before+1)
click(WakaoMapShare)
click(WakaoTaxiAction)
assert(taxiApp.mapSharing())
click(WakaoHomeButton)
click(WakaoOpenSettings)
click(WakaoSettingsGroup2)
click(WakaoSetting3)
assert(not taxiApp.onIncomingCall())
click(WakaoSetting3)
click(WakaoSetting1)
assert(not taxiApp.onIncomingCall())
click(WakaoSettingsTab2)
for i=1,4 do click(_G["WakaoSetting"..i]) end
assert(not WakaoSetting5:IsShown())
assert(not taxiApp.mapSharing() and packets[#packets]=="-")
WakaoMapTicker.scripts.OnUpdate(WakaoMapTicker,.5)
assert(not WakaoWorldDestination:IsShown())
click(WakaoBackButton)
assert(not WakaoTaxi:IsShown() and WakaoOpenSettings:IsShown())
click(WakaoTaxiIcon)
click(WakaoMapOpen)
assert(contains("파티 기사 표시가 꺼져 있어요."))
f:Hide()
f=login()
assert(f:GetScale()==1.15 and not WakaoMinimapButton:IsShown() and not taxiApp.option("sound","taxi"))
SlashCmdList.WAKAOPHONE()
click(WakaoOpenSettings)
click(WakaoSetting3)
assert(WakaoMinimapButton:IsShown() and not taxiApp.option("allowSharing","taxi"))
click(WakaoHomeButton)
assert(f:IsShown() and not WakaoPhoneSettings:IsShown())
click(WakaoTaxiIcon)
assert(WakaoPassenger:IsShown() and WakaoDB.taxi.fee=="3 골드")
print("PASS: settings, lock, scale, reset, minimap recovery, motion, sounds, maps, sharing and persistence")
f:Hide()
WakaoDB.preferences={scale=85,sound=false,drivers=false}
f=login(true)
SlashCmdList.WAKAOPHONE()
click(WakaoOpenSettings)
assert(not WakaoTaxi:IsShown() and f:GetScale()==.85)
assert(not taxiApp.option("sound","taxi") and not taxiApp.option("drivers","taxi"))
click(WakaoSettingsGroup3)
assert(WakaoSetting1.value.text=="켜짐")
click(WakaoSetting1)
click(WakaoSettingsGroup4)
assert(WakaoSetting1.value.text=="켜짐" and not taxiApp.option("sound","eats"))
click(WakaoSettingsGroup2)
click(WakaoSetting1)
assert(taxiApp.option("sound","taxi") and not taxiApp.option("sound","eats"))
f:Hide()
f=login(true)
assert(not taxiApp.option("sound","eats") and taxiApp.option("sound","wamong"))
print("PASS: phone launcher, legacy migration and independent settings for three registered apps")
do
    local group,invites=false,0
    function PlaySound(path,ch) assert(ch=="SFX");return true end
    local transmissions={}
    function IsInGroup(cat) return group and not cat end
    C_PartyInfo={InviteUnit=function(target)
        assert(target=="기사-테스트")
        invites=invites+1
    end}
    function C_ChatInfo.SendAddonMessage(prefix,msg,channel,target)
        assert(prefix=="WakaoRide2")
        assert((channel=="WHISPER" and target=="기사-테스트") or (group and channel=="PARTY"))
        transmissions[#transmissions+1]=msg
        return 0
    end
    local function whisper(packet)
        WakaoMapChannel.scripts.OnEvent(WakaoMapChannel,"CHAT_MSG_ADDON","WakaoRide2",packet,"WHISPER","기사")
    end
    local function roster(join)
        group=join
        WakaoMapChannel.scripts.OnEvent(WakaoMapChannel,"GROUP_ROSTER_UPDATE")
    end
    SlashCmdList.WAKAOPHONE()
    click(WakaoTaxiIcon)
    click(WakaoSearchOpen)
    query("스톰윈드")
    click(WakaoResult1)
    click(WakaoPlaceMap)
    click(WakaoRideCall)
    click(WakaoDispatch6)
    WakaoLookup:SetText("기사")
    click(WakaoDispatch3)
    assert(transmissions[1]=="?")
    whisper("D|S|스톰윈드|3||0")
    assert(WakaoDispatch1.text.text=="기사 호출")
    click(WakaoDispatch1)
    local id=taxiApp.dispatch.trip.id
    whisper("A|"..id)
    assert(taxiApp.dispatch.trip.phase=="joining" and not WakaoDispatch1:IsShown())
    roster(true)
    assert(WakaoDispatch1.text.text=="거래 완료")
    click(WakaoDispatch2)
    assert(not taxiApp.dispatch.trip)
    click(WakaoHomeButton)
    roster(false)
    click(WakaoTaxiIcon)
    click(WakaoPTab2)
    click(WakaoStart)
    assert(taxiApp.recruiting)
    click(WakaoOutside)
    assert(not taxiApp.recruiting)
    click(WakaoOutside)
    click(WakaoTaxiAction)
    assert(taxiApp.recruiting)
    now=now+5
    whisper("?")
    assert(transmissions[#transmissions]=="D|S|스톰윈드|3||0")
    whisper("R|555-1|S|스톰윈드|3|")
    assert(invites==0 and WakaoRideAlert:IsShown())
    click(WakaoCalls)
    assert(WakaoDispatch1.text.text=="수락 및 파티 초대")
    click(WakaoDispatch1)
    assert(invites==1)
    whisper("M|555-1")
    assert(WakaoDispatch1.text.text=="파티 다시 초대")
    roster(true)
    partyPacket("기사","@나-테스트|C|555-1")
    click(WakaoDispatch1)
    assert(WakaoScore5:IsShown())
    partyPacket("기사","@나-테스트|V|555-1|5")
    partyPacket("기사","@나-테스트|V|555-1|1")
    local stats=taxiApp.dispatch:stats()
    assert(stats.driver.points==5 and stats.driver.votes==1 and stats.driver.gold==3)
    click(WakaoScore3)
    click(WakaoDispatch2)
    partyPacket("기사","@나-테스트|Y|555-1|3")
    assert(stats.records[1].sent==3 and not WakaoScore5:IsShown())
    click(WakaoDispatch3)
    click(WakaoDriverNav5)
    assert(contains("5.0점 (1)"))
    f:Hide()
    f=login()
    assert(taxiApp.dispatch:stats().driver.votes==1)
    print("PASS: real UI paths for named lookup, invite, party join, cancel, double confirmation and saved ratings")
end
