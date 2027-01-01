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
    if self==WakaoRidePanel or self==WakaoLabRidePanel then
        if layer=="BACKGROUND" then self.testHeader=t end
    end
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
STANDARD_TEXT_FONT="client-font"
function frame:SetFont(path,size,flags)
    self.font,self.size,self.flags=path,size,flags
end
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
local callClips=0
function PlaySoundFile(path,channel)
    assert(path=="Interface\\AddOns\\Wakao\\Call.ogg",path)
    callClips=callClips+1
    return PlaySound(SOUNDKIT.READY_CHECK,channel)
end
local function checkEmptyInbox(panel,empty)
    assert(empty and empty:IsShown(),"missing the approved empty inbox bell")
    assert(empty.icon.path=="Interface\\AddOns\\Wakao\\InboxBell")
    assert(empty.icon.w==64 and empty.icon.h==64 and empty.icon.point[2]==109 and empty.icon.point[3]==-176)
    assert(not panel.testHeader:IsShown(),"empty inbox should not show the navy box")
    local lines=0
    for _,t in ipairs(texts) do
        if t.parent==empty then
            assert(t.text=="새로운 알림이 없습니다." and t.size==14 and t.point[3]==-243)
            lines=lines+1
        elseif t.parent==panel then
            assert(not t:IsShown(),"unexpected shared heading or helper in empty inbox")
        end
    end
    assert(lines==1)
end
local function checkMatch(panel,view,first,second,t,slot)
    assert(view and view:IsShown() and not panel.testHeader:IsShown(),"replace the navy match header with destination artwork")
    assert(view.picture.slot==slot and view.city.text==t.city and view.peer.text==t.peer)
    assert(view.role.text==(t.provider and "이용자" or "기사"))
    assert(view.service.text==(t.kind=="P" and "차원문 · 선불" or t.fee==0 and "소환" or "소환 · 후불"))
    assert(view.fare.text==(t.fee==0 and "무료" or t.fee.."골드"))
    local function bottom(widget) return -widget.point[3]+widget.h end
    assert(view.picture.w==view.picture.h and view.picture.w>=120 and view.picture.point[2]*2+view.picture.w==panel.w)
    assert(bottom(view.picture)<=-view.city.point[3] and bottom(view.city)<=-view.service.point[3])
    assert(bottom(view.service)<=-view.peer.point[3] and bottom(view.peer)<=-view.fare.point[3])
    assert(bottom(view.fare)<=-view.status.point[3] and bottom(view.status)<=-view.warning.point[3])
    assert(bottom(view.warning)<=-first.point[3] and bottom(first)<=-second.point[3] and bottom(second)<=panel.h)
    assert(first:IsShown() and second:IsShown() and view.warning:IsShown())
end
local function checkInbox(panel,header,row,count,slot)
    assert(header and header:IsShown() and not panel.testHeader:IsShown(),"light inbox with no dark panel")
    assert(header.icon.path=="Interface\\AddOns\\Wakao\\InboxBell" and header.count.text==count.."건")
    assert(row:IsShown() and row.notice:IsShown() and row.notice.picture.slot==slot)
    assert(row.notice.peer.text~="" and not row.notice.route.text:find("골드"))
    assert(header.h<=-row.point[3] and row.notice.picture.w==row.notice.picture.h)
    assert(row.notice.picture.point[2]+row.notice.picture.w<=row.text.point[2])
    assert(row.notice.peer.h-row.notice.peer.point[3]<=row.h)
    if row.remove and row.remove:IsShown() then
        assert(row.text.point[2]+row.text.w<=row.remove.point[2] and row.remove.point[2]+row.remove.w<=row.w)
    end
end
local function checkRating(panel,receipt,score,submit,skip,r,slot)
    assert(receipt and receipt:IsShown() and not panel.testHeader:IsShown(),"light rating with no dark panel")
    assert(receipt.picture.slot==slot and receipt.city.text==r.city and receipt.peer.text:find(r.peer,1,true))
    assert(receipt.peer.text:find(r.provider and "이용자" or "기사",1,true))
    assert(receipt.service.text:find(r.kind=="P" and "차원문" or "소환"))
    assert(receipt.service.text:find(r.fee==0 and "무료" or r.fee.."골드"))
    assert(score:IsShown() and score.parent==receipt and submit:IsShown() and skip:IsShown())
    assert(receipt.peer.h-receipt.peer.point[3]<=-score.point[3])
    assert(score.h-score.point[3]<=-receipt.message.point[3])
    assert(receipt.message.h-receipt.message.point[3]<=-submit.point[3])
    assert(submit.h-submit.point[3]<=-skip.point[3] and skip.h-skip.point[3]<=panel.h)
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
    assert(loadfile("Wakao/EatsOrders.lua"))("Wakao",app)
    assert(loadfile("Wakao/Eats.lua"))("Wakao",app)
    assert(loadfile("Wakao/Taxi.lua"))("Wakao",app)
    if withApps then
        app.registerSettings("wamong","와몽",{sound=true},{{"알림",{"sound","앱 알림음","독립 설정 테스트"}}})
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
function UnitFactionGroup(unit) assert(unit=="player" or unit=="party1"); return faction end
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
do
    assert(taxiApp.placeAllowed("오그리마") and not taxiApp.placeAllowed("스톰윈드 시"))
    local db={taxi={favorites={"스톰윈드","오그리마","무법항"},place="스톰윈드",fee="3 골드",portal={place="오그리마"}}}
    local h=taxiApp.taxiProfile(db)
    assert(table.concat(h.favorites,",")=="오그리마,무법항" and h.place==nil and h.portal.place=="오그리마")
    faction="Alliance"
    local a=taxiApp.taxiProfile(db)
    assert(a.place=="스톰윈드" and not a.portal.place and table.concat(a.favorites,",")=="스톰윈드,무법항")
    assert(a.fee=="3 골드" and a~=h and a.portal~=h.portal and #db.taxi.favorites==3)
    faction=nil
    assert(not taxiApp.taxiProfile(db) and not taxiApp.placeAllowed("무법항"))
    faction="Horde"
    assert(taxiApp.taxiProfile(db)==h)
    print("PASS: separate faction favorites, driver routes, fees and safe legacy migration")
end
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
assert(WakaoDB.taxiByFaction.Horde.mode=="rider")
click(WakaoBackButton)
assert(WakaoPassenger:IsShown())
click(WakaoSearchOpen)
assert(not WakaoGuide:IsShown())
print("PASS: guide tabs, all 28 rows, accordion, bounds, back and search")
WakaoTaxiSearch:SetText("가젯")
WakaoTaxiSearch.scripts.OnTextChanged()
click(WakaoResult1)
click(WakaoTaxiAction)
assert(WakaoDB.taxiByFaction.Horde.favorites[1]=="가젯잔")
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
    assert(not WakaoDB.taxiByFaction.Horde.fee and WakaoDetails:IsShown())
end
click(WakaoFare0)
WakaoFeeInput.scripts.OnEnterPressed()
assert(WakaoDB.taxiByFaction.Horde.fee=="0 골드" and contains("무료  >"))
assert(plays==0 and callClips==0,"opening the fare picker must not sound like a shift start")
click(WakaoStart)
assert(WakaoWaiting:IsShown() and not WakaoDetails:IsShown() and contains("공유 꺼짐"))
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
assert(plays==1 and callClips==1,"successful shift start should play Call.ogg once")
click(WakaoDutySettings)
assert(WakaoDetails:IsShown() and not WakaoDriver:IsShown())
assert(contains("장소와 요금은 일시정지한 뒤 변경할 수 있어요."))
click(WakaoTaxiAction)
assert(WakaoWaiting:IsShown() and WakaoPause:IsShown() and plays==1)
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
assert(WakaoDriver:IsShown() and plays==1)
click(WakaoSetFee)
assert(not WakaoFarePanel:IsShown())
click(WakaoBackButton)
click(WakaoReopen)
sub="톱니항"
f.scripts.OnUpdate(f,1)
assert(WakaoResume:IsShown() and contains("톱니항 (자동)  >"))
click(WakaoResume)
assert(plays==1 and bar:IsShown() and bar.w==1,"resuming duty must be silent")
assert(WakaoPause:IsShown())
click(WakaoPause)
assert(not bar:IsShown() and plays==1)
assert(WakaoResume:IsShown())
click(WakaoDutySettings)
sub=""
f.scripts.OnUpdate(f,1)
click(WakaoSetPlace)
click(WakaoResult2)
assert(WakaoDB.taxiByFaction.Horde.place=="오그리마")
click(WakaoSetFee)
click(WakaoFare3)
click(WakaoTaxiAction)
assert(WakaoDB.taxiByFaction.Horde.fee=="3 골드")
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
assert(plays==1 and callClips==1 and not taxiApp.recruiting)
assert(WakaoStart:IsShown() and not WakaoWaiting:IsShown())
click(WakaoSetFee)
click(WakaoFare10)
WakaoFeeInput.scripts.OnEscapePressed()
assert(WakaoDB.taxiByFaction.Horde.fee=="3 골드")
print("PASS: driver statistics, free and paid fares, validation, cancel, pause, resume, stop")
click(WakaoStart)
assert(WakaoWaiting:IsShown() and not WakaoDB.taxiByFaction.Horde.active)
click(WakaoBackButton)
assert(WakaoDriver:IsShown())
click(WakaoReopen)
click(WakaoHomeButton)
click(WakaoTaxiIcon)
assert(WakaoPassenger:IsShown() and not WakaoWaiting:IsShown())
assert(plays==2 and callClips==2,"a new shift gets a new alert, reopening the screen does not")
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
WakaoDB.taxiByFaction.Horde.mode="driver"
click(WakaoTaxiIcon)
assert(WakaoPassenger:IsShown() and not WakaoDriver:IsShown())
click(WakaoPTab2)
assert(WakaoDriver:IsShown())
assert(WakaoStart:IsShown() and WakaoDB.taxiByFaction.Horde.fee=="3 골드" and WakaoDB.taxiByFaction.Horde.place=="오그리마")
click(WakaoDTab1)
click(WakaoPTab4)
click(WakaoResult1)
click(WakaoTaxiAction)
assert(#WakaoDB.taxiByFaction.Horde.favorites==0)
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
do
local slots,art={},{}
for _,side in ipairs({"Alliance","Horde"}) do
faction=side
click(WakaoHomeButton)
click(WakaoTaxiIcon)
local all,seen={},{}
for i,total in ipairs({3,30,3,side=="Horde" and 76 or 78}) do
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
    assert(count==total,side.." category "..i.." got "..count.." expected "..total)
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
for _,v in ipairs({"발굴 현장: 저습지","달라란","가라앉은 도시","크롤도크 보루","알카즈 감옥","검은아귀 요새","구체자의 정원"}) do
    assert(seen[v]==2,v)
end
for _,v in ipairs({"하이잘 산","강물터","제프라스 섬","셴드랄라스"}) do assert(seen[v]==4,v) end
click(WakaoSearchOpen)
for i=1,2 do
    assert(query("레이드")=="오닉시아의 둥지,지하굴,하이잘 정상")
    assert(query("공격대")=="오닉시아의 둥지,지하굴,하이잘 정상")
    assert(query("하이잘")=="하이잘 정상,하이잘 산")
    assert(query("십자로")==(side=="Horde" and "크로스로드" or ""))
    assert(query("무법항")=="무법항")
    if side=="Horde" then
        assert(not seen["스톰윈드"] and not seen["영주의 전당"] and not seen["아우버다인"] and not seen["파홀드 성채"])
        assert(seen["오그리마"] and seen["성난불길 협곡"] and seen["로그마"])
    else
        assert(not seen["오그리마"] and not seen["성난불길 협곡"] and not seen["로그마"])
        assert(seen["스톰윈드"] and seen["영주의 전당"] and seen["아우버다인"] and seen["파홀드 성채"])
    end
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
assert(WakaoDB.taxiByFaction[side].place=="지하굴")
print("PASS: faction destinations, pagination, role parity, aliases and raid selection")
click(WakaoDTab1)
for _,name in ipairs(all) do
    click(WakaoSearchOpen)
    query(name)
    local row
    for i,v in ipairs(results()) do if v==name then row=_G["WakaoResult"..i] end end
    local id=row and row.picture.slot
    assert(id and (not slots[id] or slots[id]==name) and (not art[name] or art[name]==id),name)
    slots[id],art[name]=name,id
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
assert(#WakaoDB.taxiByFaction[side].favorites==0)
for i=1,5 do
    local shortcut = _G["WakaoShortcut"..i]
    assert(not shortcut:IsShown() and shortcut.destination==nil)
end
end
for i=1,139 do assert(slots[i],"missing destination "..i) end
end
print("PASS: 139 unique artwork slots across search, detail, shortcut and favorites")
faction="Alliance"
local allPortals="스톰윈드,아이언포지,다르나서스"
click(WakaoHomeButton)
click(WakaoTaxiIcon)
assert(contains("이용자 모드"))
assert(not WakaoCategory6 and WakaoCategory4.w==84 and WakaoCategory5.w==84)
click(WakaoCategory5)
assert(contains("아직 완료한 소환이 없어요."))
click(WakaoBackButton)
click(WakaoPTab4)
assert(contains("목적지를 검색해서 즐겨찾기에 추가해 보세요."))
click(WakaoBackButton)
click(WakaoMapOpen)
assert(not WakaoMapSummon and not WakaoMapPortal,"remove the duplicate map destination buttons")
assert(WakaoMapHere and WakaoMapWorld and WakaoMapThere.caption.text=="목적지 검색")
click(WakaoMapThere)
assert(query("대도시")==allPortals)
click(WakaoResult1)
assert(WakaoMapPanel:IsShown() and not WakaoPlaceCard:IsShown(),"map search opens the selected map directly")
assert(WakaoRideSummon.check:IsShown() and WakaoRidePortal:IsShown())
click(WakaoRidePortal)
assert(WakaoRidePortal.check:IsShown())
click(WakaoBackButton)
assert(WakaoTaxiSearch:GetText()=="대도시")
click(WakaoBackButton)
assert(WakaoMapPanel:IsShown())
click(WakaoBackButton)
assert(not taxiApp.destinationMap("오그리마"))
faction="Horde"
click(WakaoHomeButton)
click(WakaoTaxiIcon)
allPortals="오그리마,언더시티,썬더 블러프"
click(WakaoMapOpen)
click(WakaoMapThere)
assert(query("대도시")==allPortals)
assert(query("다르나")=="" and query("스톰윈드")=="" and query("아이언포지")=="")
assert(query("언더")=="언더시티")
click(WakaoResult1)
assert(WakaoMapPanel:IsShown() and contains("언더시티  ·  서비스 선택") and not WakaoPlaceCard:IsShown())
click(WakaoBackButton)
assert(WakaoTaxiSearch:GetText()=="언더")
click(WakaoBackButton)
click(WakaoBackButton)
click(WakaoPTab2)
click(WakaoPortalService)
assert(WakaoDriver:IsShown() and not WakaoDetails:IsShown())
click(WakaoStart)
assert(query("")==allPortals)
click(WakaoResult1)
assert(WakaoDB.taxiByFaction.Horde.portal.place=="오그리마")
click(WakaoStart)
assert(WakaoFarePanel:IsShown() and not WakaoFare0:IsShown())
WakaoFeeInput:SetText("0")
click(WakaoTaxiAction)
assert(not WakaoDB.taxiByFaction.Horde.portal.fee and WakaoDetails:IsShown())
WakaoFeeInput:SetText("2")
click(WakaoTaxiAction)
assert(WakaoDB.taxiByFaction.Horde.portal.fee=="2 골드" and WakaoDB.taxiByFaction.Horde.fee=="3 골드")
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
print("PASS: single map search, both factions, portal dispatch without learned spells, prepaid fare and separate summon settings")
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
    GetChannelRosterInfo=function(row,index)
        assert(row==1)
        return index==1 and "나-테스트" or "기사-테스트"
    end,
    RegisterAddonMessagePrefix=function(k) return k=="WakaoRide3H" or k=="WakaoEats3H" end,
    SendAddonMessage=function(k,msg,ch)
        assert(k=="WakaoRide3H" and ch=="PARTY")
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
    GetMapInfo=function(id) return id==1453 and {name="스톰윈드"} or id==1414 and {name="칼림도어"} or id==1413 and zone or city end,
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
local function rideTitle(title)
    for _,label in ipairs(texts) do
        if label.parent==WakaoDetails and label.text==title then return true end
    end
end
click(WakaoPassengerNav4)
assert(rideTitle("알림") and contains("새로운 알림이 없습니다.") and not WakaoDispatch1:IsShown(),"empty notifications must not open the ledger")
checkEmptyInbox(WakaoRidePanel,WakaoInboxEmpty)
print("PASS: simple bell, one centered message, no box or helper in empty inbox")
click(WakaoBackButton)
click(WakaoMapOpen)
assert(WakaoMapPanel:IsShown() and contains("불모의 땅"))
assert(taxiApp.destinationMap("톱니항")==1413 and taxiApp.destinationMap("통곡의 동굴")==1413)
assert(taxiApp.destinationMap("성난불길 협곡")==1454 and not taxiApp.destinationMap("미등록 지역"))
local function partyPacket(sender,packet)
    WakaoMapChannel.scripts.OnEvent(WakaoMapChannel,"CHAT_MSG_ADDON","WakaoRide3H",packet,"PARTY",sender)
    WakaoMapPanel.scripts.OnUpdate(WakaoMapPanel,.6)
end
partyPacket("외부","D|P|오그리마|3|1413|0")
assert(not contains("지도에 표시된 파티 기사 1명"))
partyPacket("기사","D|P|오그리마|3|1413|0")
assert(contains("지도에 표시된 파티 기사 1명") and #packets==0)
do
    local saved,side=UnitFactionGroup,"Alliance"
    UnitFactionGroup=function(unit)
        if unit=="party1" then return side end
        return saved(unit)
    end
    local function refreshRoster()
        WakaoMapChannel.scripts.OnEvent(WakaoMapChannel,"GROUP_ROSTER_UPDATE")
        partyPacket("기사","D|P|오그리마|3|1413|0")
        WakaoMapChannel.scripts.OnEvent(WakaoMapChannel,"CHAT_MSG_ADDON","WakaoRide3H","G|D|P|오그리마|3|1413|0","WHISPER","기사")
        WakaoMapPanel.scripts.OnUpdate(WakaoMapPanel,.6)
        assert(not WakaoMapView.nearby.party1:IsShown() and not taxiApp.dispatch.ads["기사-테스트"])
        assert(#taxiApp.dispatch:offers("오그리마",true)==0)
    end
    refreshRoster()
    side=nil
    refreshRoster()
    UnitFactionGroup=saved
    partyPacket("기사","D|P|오그리마|3|1413|0")
    assert(WakaoMapView.nearby.party1:IsShown() and WakaoMapView.nearby.party1.tip:find("기사-테스트",1,true))
    print("PASS: party map removes opposing and unknown factions, restores same-faction full name")
end
now=35
WakaoMapPanel.scripts.OnUpdate(WakaoMapPanel,.6)
assert(not contains("지도에 표시된 파티 기사 1명"))
assert(not contains("이용할 목적지를 선택해 주세요."))
click(WakaoMapThere)
assert(query("오그리마"):find("오그리마",1,true)==1)
click(WakaoResult1)
assert(WakaoMapPanel:IsShown() and contains("목적지 지역  ·  오그리마") and not WakaoPlaceCard:IsShown())
assert(not WakaoMapView.nearby.party1:IsShown(),"do not reuse the pin from the origin")
assert(WakaoRideSummon.check:IsShown() and WakaoRidePortal:IsShown())
click(WakaoRidePortal)
assert(WakaoMapPanel:IsShown() and WakaoRidePortal:IsShown() and WakaoRidePortal.check:IsShown())
assert(not WakaoMapBoth and not WakaoMapClear)
click(WakaoRideCall)
assert(#packets==0)
click(WakaoBackButton)
partyPacket("기사","D|P|스톰윈드|2|1413|0")
assert(not taxiApp.dispatch.ads["기사-테스트"])
partyPacket("기사","D|S|아이언포지|1||0")
assert(not taxiApp.dispatch.ads["기사-테스트"])
assert(WakaoRidePortal.price.text=="기사 없음")
partyPacket("기사","D|P|오그리마|3|1413|0")
assert(WakaoRidePortal.price.text=="1명  ·  3골드")
click(WakaoRideSummon)
assert(WakaoRideSummon.check:IsShown() and WakaoRideSummon.price.text=="기사 없음")
click(WakaoRidePortal)
click(WakaoRideCall)
assert(WakaoDispatch6:IsShown() and WakaoDispatch6.text.text=="새로고침")
click(WakaoDispatch2)
click(WakaoDispatch1)
assert(#packets==1 and packets[1]:find("@기사%-테스트|R|") and taxiApp.dispatch.trip)
local rideID=taxiApp.dispatch.trip.id
do
    local sounds,clips=plays,callClips
    assert(WakaoRidePanel.testHeader:IsShown() and not WakaoInboxEmpty:IsShown())
    partyPacket("기사","@나-테스트|A|"..rideID)
    checkMatch(WakaoRidePanel,WakaoRideMatch,WakaoDispatch1,WakaoDispatch2,taxiApp.dispatch.trip,4)
    assert(WakaoRideMatch.status.text:find("먼저 결제"))
    assert(WakaoDispatch1.text.text=="거래 완료")
    assert(WakaoRideAlert:IsShown() and WakaoRideAlert.text.text=="매칭 완료   ·   기사-테스트","missing rider match notice")
    assert(plays==sounds+1 and callClips==clips+1,"rider must hear Call.ogg once on a party match")
    partyPacket("기사","@나-테스트|A|"..rideID)
    assert(plays==sounds+1,"duplicate accept should not replay the sound")
    click(WakaoDispatch1)
    assert(not WakaoRideAlert:IsShown())
end
partyPacket("기사","@나-테스트|F|"..rideID)
assert(not WakaoRideMatch:IsShown())
checkRating(WakaoRidePanel,WakaoRideReceipt,WakaoScore4,WakaoDispatch2,WakaoDispatch3,taxiApp.dispatch:stats().records[1],4)
assert(WakaoRideReceipt.service.text:find("선불"))
click(WakaoDispatch2)
assert(WakaoRideReceipt.message.text:find("1점부터 5점"))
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
assert(not WakaoScore4:IsShown() and WakaoDispatch2.text.text=="4점 다시 전송")
assert(WakaoRideReceipt.message.text:find("수신 확인"))
partyPacket("기사","@나-테스트|Y|"..rideID.."|4")
assert(taxiApp.dispatch:stats().records[1].sent==4)
assert(not WakaoScore4:IsShown() and not WakaoDispatch2:IsShown() and WakaoRideReceipt.message.text:find("4점으로 평가"))
print("PASS: light rating layout, artwork, payment, score change and read-only review")
click(WakaoBackButton)
assert(WakaoMapPanel:IsShown())
packets={}
click(WakaoRideSummon)
click(WakaoBackButton)
assert(not WakaoPlaceCard:IsShown())
assert(WakaoResult1.title.text=="오그리마" and WakaoTaxiSearch:GetText()=="오그리마")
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
function WorldMapFrame:GetMapID() return 1453 end
WakaoMapTicker.scripts.OnUpdate(WakaoMapTicker,.5)
assert(not WakaoWorldDestination:IsShown(),"enemy world map must not offer a destination")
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
query("오그리마")
click(WakaoResult1)
click(WakaoStart)
assert(taxiApp.mapSharing() and not WakaoMapShare and WakaoWaiting:IsShown(),"show on party map without a share button")
assert(#packets==1 and packets[1]=="D|S|오그리마|3||0","publish fare immediately on start")
taxiApp.refresh()
assert(#packets==1,"refresh must not repeat availability")
local priorSounds=plays
partyPacket("기사","@다른기사-테스트|R|123-1|S|오그리마|3|")
partyPacket("기사","@나-테스트|R|123-2|S|오그리마|9|")
assert(plays==priorSounds)
partyPacket("기사","@나-테스트|R|123-3|S|오그리마|3|")
partyPacket("기사","@나-테스트|R|123-3|S|오그리마|3|")
assert(plays==priorSounds)
assert(taxiApp.badge.text=="호출 도착" and taxiApp.dispatch:advert()=="-")
assert(packets[#packets]=="-")
print("PASS: service selection, matching party offers, targeted call, fare validation and duplicate suppression")
click(WakaoPause)
assert(not taxiApp.mapSharing() and not taxiApp.dispatch.trip and not WakaoRideAlert:IsShown())
print("PASS: map tiles, separate zone views, world map, missing position, automatic party markers, sender check, expiry and pause")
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
assert(WakaoSetting3.title.text=="출근 알림음" and WakaoSetting4.title.text=="재생 채널")
click(WakaoSetting3)
assert(not taxiApp.option("startSound","taxi") and taxiApp.option("requestSound","taxi"))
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
do
    local clips=callClips
    taxiApp.onDispatch("matched",{provider=true,peer="승객"})
    assert(plays==before+1 and callClips==clips+1,"driver should hear Call.ogg at match")
    local normal=PlaySoundFile
    PlaySoundFile=function() return false end
    taxiApp.onDispatch("matched",{provider=false,peer="기사"})
    assert(plays==before+2,"a failed sound file falls back once")
    PlaySoundFile=normal
    swipe(200)
    click(WakaoStart)
    assert(WakaoWaiting:IsShown() and plays==before+2 and callClips==clips+1,"muting shift alerts keeps match audio")
end
assert(taxiApp.mapSharing() and packets[#packets]=="D|S|오그리마|3||0")
click(WakaoPause)
assert(not taxiApp.mapSharing() and packets[#packets]=="-")
click(WakaoResume)
assert(taxiApp.mapSharing() and packets[#packets]=="D|S|오그리마|3||0")
swipe(200)
assert(not taxiApp.mapSharing() and packets[#packets]=="-","off duty must withdraw the party marker")
click(WakaoStart)
assert(taxiApp.mapSharing())
print("PASS: automatic map sharing only while active, including pause, resume, stop and restart")
click(WakaoHomeButton)
click(WakaoOpenSettings)
click(WakaoSettingsGroup2)
click(WakaoSetting2)
taxiApp.onDispatch("matched",{provider=true,peer="승객"})
assert(plays==before+2,"match preference also mutes the driver")
click(WakaoSetting2)
click(WakaoSetting1)
taxiApp.onDispatch("matched",{provider=false,peer="기사"})
assert(plays==before+2 and WakaoRideAlert:IsShown(),"muting all sounds preserves the rider banner")
click(WakaoSettingsTab2)
for i=1,4 do click(_G["WakaoSetting"..i]) end
click(WakaoSettingsTab3)
assert(WakaoSetting1.title.text=="내 주변 위치 공유" and WakaoSetting2.title.text=="소환 목적지 위치 공유")
assert(taxiApp.option("shareLocation","taxi") and taxiApp.option("shareDestination","taxi"))
click(WakaoSetting1)
assert(not taxiApp.option("shareLocation","taxi") and taxiApp.option("shareDestination","taxi"))
click(WakaoSetting2)
assert(not taxiApp.option("shareLocation","taxi") and not taxiApp.option("shareDestination","taxi"))
assert(not taxiApp.mapSharing() and packets[#packets]=="-")
WakaoMapTicker.scripts.OnUpdate(WakaoMapTicker,.5)
assert(not WakaoWorldDestination:IsShown())
click(WakaoBackButton)
assert(not WakaoTaxi:IsShown() and WakaoOpenSettings:IsShown())
click(WakaoTaxiIcon)
click(WakaoMapOpen)
assert(contains("기사 표시가 꺼져 있어요."))
f:Hide()
f=login()
assert(f:GetScale()==1.15 and not WakaoMinimapButton:IsShown() and not taxiApp.option("sound","taxi"))
SlashCmdList.WAKAOPHONE()
click(WakaoOpenSettings)
click(WakaoSetting3)
assert(WakaoMinimapButton:IsShown() and not taxiApp.option("allowSharing","taxi"))
assert(not taxiApp.option("shareLocation","taxi") and not taxiApp.option("shareDestination","taxi"),"explicit location opt-outs survive login")
click(WakaoHomeButton)
assert(f:IsShown() and not WakaoPhoneSettings:IsShown())
click(WakaoTaxiIcon)
assert(WakaoPassenger:IsShown() and WakaoDB.taxiByFaction.Horde.fee=="3 골드")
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
    local alerts=0
    function PlaySound(path,ch)
        assert(path==SOUNDKIT.READY_CHECK and ch=="SFX")
        alerts=alerts+1
        return true
    end
    local transmissions={}
    function IsInGroup(cat) return group and not cat end
    C_PartyInfo={InviteUnit=function(target)
        assert(target=="기사-테스트")
        invites=invites+1
    end}
    function C_ChatInfo.SendAddonMessage(prefix,msg,channel,target)
        assert(prefix=="WakaoRide3H")
        assert((channel=="WHISPER" and target=="기사-테스트") or (group and channel=="PARTY"))
        transmissions[#transmissions+1]=msg
        return 0
    end
    local function whisper(packet)
        WakaoMapChannel.scripts.OnEvent(WakaoMapChannel,"CHAT_MSG_ADDON","WakaoRide3H",packet,"WHISPER","기사")
    end
    local function roster(join)
        group=join
        WakaoMapChannel.scripts.OnEvent(WakaoMapChannel,"GROUP_ROSTER_UPDATE")
    end
    SlashCmdList.WAKAOPHONE()
    click(WakaoTaxiIcon)
    click(WakaoSearchOpen)
    query("오그리마")
    click(WakaoResult1)
    click(WakaoPlaceMap)
    click(WakaoRideCall)
    assert(not WakaoLookup and not WakaoDispatch6:IsShown(),"no character-name search in the solo list")
    assert(not WakaoDispatch1:IsShown() and not taxiApp.dispatch.trip)
    local count=1
    function GetChannelName(channel)
        if channel=="WakaoTHorde" then return 7,channel end
        return 0
    end
    function GetNumDisplayChannels() return 1 end
    function GetChannelDisplayInfo() return "WakaoTHorde",false,false,7,count end
    local function refresh(dt)
        now=now+dt
        WakaoMapChannel.scripts.OnUpdate(WakaoMapChannel,dt)
        WakaoRidePanel.scripts.OnUpdate(WakaoRidePanel,dt)
    end
    refresh(1)
    assert(#transmissions==0 and not WakaoDispatch1:IsShown())
    assert(contains("호출 가능한 기사를 찾고 있어요."))
    count=2
    refresh(2)
    assert(transmissions[1]=="?")
    for _,prefix in ipairs({"WakaoRide2","WakaoRide3A"}) do
        WakaoMapChannel.scripts.OnEvent(WakaoMapChannel,"CHAT_MSG_ADDON",prefix,"D|S|오그리마|1||0","WHISPER","기사")
        assert(not taxiApp.dispatch.ads["기사-테스트"])
    end
    whisper("D|S|스톰윈드|3||0")
    assert(not taxiApp.dispatch.ads["기사-테스트"])
    whisper("D|S|오그리마|3||0")
    refresh(.5)
    assert(WakaoDispatch1.text.text=="자동 호출" and not WakaoDispatch6:IsShown())
    assert(WakaoDispatch2.text.text:find("기사-테스트",1,true) and not taxiApp.dispatch.trip)
    click(WakaoDispatch2)
    assert(WakaoDispatch1.text.text=="기사 호출")
    click(WakaoDispatch1)
    local id=taxiApp.dispatch.trip.id
    whisper("A|"..id)
    assert(taxiApp.dispatch.trip.phase=="joining" and not WakaoDispatch1:IsShown())
    local beforeMatchClip=callClips
    assert(alerts==0 and not WakaoRideAlert:IsShown(),"waiting for invitation is not a match")
    f:Hide()
    roster(true)
    assert(alerts==1 and not f:IsShown() and WakaoRideAlert:IsShown())
    assert(WakaoRideAlert.text.text=="매칭 완료   ·   기사-테스트")
    roster(true)
    assert(alerts==1 and callClips==beforeMatchClip+1)
    click(WakaoRideAlert)
    assert(f:IsShown() and WakaoRidePanel:IsShown() and not WakaoRideAlert:IsShown())
    assert(WakaoDispatch1.text.text=="거래 완료")
    print("PASS: matching alerts the rider once after joining and opens the trip from a closed phone")
    click(WakaoHomeButton)
    click(WakaoTaxiIcon)
    click(WakaoPassengerNav4)
    assert(rideTitle("알림") and WakaoDispatch1.text.text:find("매칭 완료"))
    assert(not WakaoDispatch1Delete or not WakaoDispatch1Delete:IsShown())
    click(WakaoDispatch1)
    assert(rideTitle("매칭 완료"))
    checkMatch(WakaoRidePanel,WakaoRideMatch,WakaoDispatch1,WakaoDispatch2,taxiApp.dispatch.trip,4)
    assert(WakaoRideMatch.status.text:find("도착"))
    taxiApp.onDispatch("sendError",taxiApp.dispatch.trip)
    assert(WakaoRideMatch.status.text:find("전송하지 못"))
    click(WakaoDispatch2)
    assert(not WakaoRideMatch:IsShown() and WakaoDispatch1.point[3]==-136)
    print("PASS: match artwork, portal and summon payments, alert, inbox, error, cancel and rating layout")
    assert(not taxiApp.dispatch.trip)
    click(WakaoHomeButton)
    click(WakaoTaxiIcon)
    click(WakaoPassengerNav4)
    assert(rideTitle("알림") and WakaoDispatch1.text.text:find("거래 취소"))
    checkInbox(WakaoRidePanel,WakaoInboxHeader,WakaoDispatch1,2,4)
    assert(WakaoDispatch1.notice.route.text:find("오그리마") and not WakaoDispatch1.text.text:find("골드"))
    click(WakaoDispatch1)
    assert(WakaoDispatch1.text.text=="알림 지우기")
    assert(not WakaoRidePanel.testHeader:IsShown() and WakaoRideReceipt:IsShown() and not WakaoInboxHeader:IsShown())
    click(WakaoDispatch1)
    assert(rideTitle("알림") and WakaoDispatch1.text.text:find("거래 완료"))
    checkInbox(WakaoRidePanel,WakaoInboxHeader,WakaoDispatch1,1,4)
    assert(WakaoDispatch1.notice.route.text:find("오그리마") and WakaoDispatch1.text.text:find("평점 등록 완료"))
    assert(not WakaoRideReceipt:IsShown())
    print("PASS: light inbox, active, cancelled and single completed notification")
    assert(not WakaoDispatch2:IsShown() and #taxiApp.dispatch:ledgerRecords()==1)
    click(WakaoBackButton)
    click(WakaoPassengerNav5)
    click(WakaoProfileRow2)
    assert(rideTitle("수익 및 지출 내역") and WakaoDispatch1.text.text:find("지출"))
    click(WakaoHomeButton)
    print("PASS: distinct notification title, active match, cancellation, rating and profile ledger")
    roster(false)
    click(WakaoTaxiIcon)
    do
        local function updatePins(seconds)
            refresh(seconds)
            WakaoMapPanel.scripts.OnUpdate(WakaoMapPanel,seconds)
            return WakaoMapView.nearby and WakaoMapView.nearby[1]
        end
        WakaoDB.preferences.apps.taxi.drivers=false
        click(WakaoMapOpen)
        local disabled=#transmissions
        updatePins(1)
        assert(#transmissions==disabled and contains("기사 표시가 꺼져 있어요."))
        WakaoDB.preferences.apps.taxi.drivers=true
        updatePins(35)
        assert(transmissions[#transmissions]=="?","the overview map must discover drivers without a destination")
        whisper("D|S|가젯잔|3||0")
        whisper("L|1413|250|300")
        local pin=updatePins(.5)
        assert((not pin or not pin:IsShown()) and transmissions[#transmissions]=="L?|1413","ignore unsolicited coordinates")
        whisper("L|1454|200|200")
        whisper("L|1413|1001|200")
        whisper("L|1413|0|0")
        whisper("L|1413|100|200|junk")
        pin=updatePins(.5)
        assert(not pin or not pin:IsShown(),"wrong zone or malformed position")
        whisper("L|1413|500|300")
        pin=updatePins(.5)
        assert(pin:IsShown() and pin.title.text=="W" and pin.price.text=="3골드" and pin.point[4]==135)
        assert(contains("지도에 표시된 주변 기사 1명"))
        local n=#transmissions
        click(pin)
        assert(rideTitle("직접 호출") and WakaoDispatch1.text.text=="기사 호출" and #transmissions==n)
        assert(not taxiApp.dispatch.trip)
        refresh(4)
        assert(#transmissions==n,"no location polls behind the confirmation")
        click(WakaoDispatch2)
        assert(WakaoMapPanel:IsShown() and not WakaoRidePanel:IsShown())
        updatePins(.5)
        assert(transmissions[#transmissions]=="L?|1413")
        whisper("L|1413|600|300")
        pin=updatePins(.5)
        assert(pin:IsShown() and pin.point[4]==162)
        whisper("L|-")
        assert(not updatePins(.5):IsShown(),"sharing switched off")
        whisper("D|P|오그리마|5|1413|0")
        updatePins(4.5)
        whisper("L|1413|650|280")
        pin=updatePins(.5)
        assert(pin:IsShown() and pin.title.text=="P" and pin.price.text=="5골드")
        updatePins(12.5)
        assert(not pin:IsShown(),"stale positions must vanish even if an offer is still live")
        whisper("L|1413|650|280")
        pin=updatePins(.5)
        assert(pin:IsShown())
        click(pin)
        whisper("-")
        click(WakaoDispatch1)
        assert(not taxiApp.dispatch.trip,"withdrawn offers cannot be called")
        click(WakaoBackButton)
        assert(WakaoMapPanel:IsShown() and not updatePins(.5):IsShown())
        click(WakaoMapThere)
        query("오그리마")
        click(WakaoResult1)
        assert(WakaoMapPanel:IsShown() and not WakaoPlaceCard:IsShown() and contains("목적지 지역  ·  오그리마"))
        local before=#transmissions
        whisper("D|S|가젯잔|1||0")
        updatePins(.5)
        assert(#transmissions==before,"do not query unrelated drivers on the destination map")
        whisper("D|S|오그리마|2||0")
        updatePins(.5)
        assert(transmissions[#transmissions]=="L?|1454|오그리마")
        assert(contains("위치를 공유한 기사만 지도에 표시돼요."))
        whisper("L|1413|550|200")
        assert(not updatePins(.5):IsShown())
        whisper("L|1454|550|200")
        pin=updatePins(.5)
        assert(pin:IsShown() and pin.title.text=="W" and pin.price.text=="2골드")
        click(pin)
        assert(rideTitle("직접 호출") and not taxiApp.dispatch.trip)
        click(WakaoBackButton)
        assert(WakaoMapPanel:IsShown() and pin:IsShown())
        click(WakaoRidePortal)
        assert(contains("내 주변  ·  불모의 땅") and not pin:IsShown())
        whisper("L|1454|350|250")
        assert(not updatePins(.5):IsShown())
        click(WakaoRideSummon)
        assert(contains("목적지 지역  ·  오그리마") and pin:IsShown())
        whisper("-")
        assert(not updatePins(.5):IsShown())
        click(WakaoBackButton)
        assert(WakaoTaxiSearch:GetText()=="오그리마")
        print("PASS: destination search, remote summon pin, direct confirmation, portal origin and search restore")
        click(WakaoHomeButton)
        local sent=#transmissions
        refresh(5)
        assert(sent==#transmissions,"map closed")
        click(WakaoTaxiIcon)
        print("PASS: solo map discovery, scoped replies, W/P prices, movement, expiry, withdrawal, confirm and back")
    end
    click(WakaoPTab2)
    do
        local sounds,clips=alerts,callClips
        click(WakaoStart)
        assert(taxiApp.recruiting and not WakaoOutside and taxiApp.badge.text=="호출 가능")
        now=now+5
        whisper("?")
        assert(transmissions[#transmissions]=="D|S|오그리마|3||0")
        click(WakaoPause)
        assert(not taxiApp.recruiting and transmissions[#transmissions]=="-")
        local last=#transmissions
        now=now+5
        whisper("?")
        assert(#transmissions==last,"paused drivers must stop taking outside calls")
        click(WakaoResume)
        assert(taxiApp.recruiting and alerts==sounds+1 and callClips==clips+1)
        local prefs=WakaoDB.preferences.apps.taxi
        prefs.allowSharing=false
        taxiApp.applyPreferences()
        assert(not taxiApp.recruiting)
        prefs.allowSharing=true
        taxiApp.applyPreferences()
        assert(taxiApp.recruiting,"restoring sharing must restore outside calls during active duty")
        WakaoMapChannel.scripts.OnEvent(WakaoMapChannel,"ZONE_CHANGED_NEW_AREA")
        taxiApp.refresh()
        assert(not taxiApp.recruiting and WakaoResume:IsShown(),"zone change must require a manual resume")
        click(WakaoResume)
        assert(taxiApp.recruiting)
        swipe(200)
        assert(not taxiApp.recruiting and WakaoStart:IsShown())
        click(WakaoStart)
        assert(taxiApp.recruiting and alerts==sounds+2 and callClips==clips+2)
        print("PASS: shift start audio, quiet resume, automatic calls, sharing permission and stop")
    end
    now=now+5
    whisper("?")
    assert(transmissions[#transmissions]=="D|S|오그리마|3||0")
    do
        local settings=WakaoDB.preferences.apps.taxi
        local n=#transmissions
        assert(taxiApp.option("shareLocation","taxi") and taxiApp.option("shareDestination","taxi"))
        WakaoMapChannel.scripts.OnEvent(WakaoMapChannel,"CHAT_MSG_ADDON","WakaoRide3A","L?|1413","WHISPER","기사")
        assert(#transmissions==n,"opposing faction cannot receive a position")
        whisper("L?|1413")
        assert(#transmissions==n+1 and transmissions[n+1]=="L|1413|250|500","same-faction pin after start")
        settings.shareLocation=false
        refresh(.5)
        n=#transmissions
        now=now+5
        whisper("L?|1413")
        assert(#transmissions==n,"disabled location sharing")
        settings.shareLocation=true
        whisper("L?|1454")
        assert(#transmissions==n,"different map")
        now=now+5
        whisper("L?|1413")
        assert(#transmissions==n+1 and transmissions[n+1]=="L|1413|250|500")
        whisper("L?|1413")
        assert(#transmissions==n+1,"location response throttle")
        settings.shareLocation=false
        refresh(.5)
        assert(transmissions[#transmissions]=="L|-","turning location off withdraws the pin")
        settings.shareLocation=true
        now=now+5
        whisper("L?|1413")
        assert(transmissions[#transmissions]=="L|1413|250|500")
        print("PASS: automatic same-faction driver location, same-zone only, per-viewer rate limit and opt-out")
    end
    local beforeRequest,driverClips=alerts,callClips
    whisper("R|555-1|S|오그리마|3|")
    assert(invites==0 and WakaoRideAlert:IsShown() and taxiApp.badge.text=="호출 도착")
    assert(alerts==beforeRequest and callClips==driverClips,"a new request is not a match")
    assert(transmissions[#transmissions]=="-")
    now=now+5
    whisper("L?|1413")
    assert(transmissions[#transmissions]=="-","a reserved driver must not share a position")
    WakaoDB.preferences.apps.taxi.shareLocation=false
    click(WakaoCalls)
    assert(WakaoDispatch1.text.text=="수락 및 파티 초대")
    click(WakaoDispatch1)
    assert(invites==1 and taxiApp.badge.text=="거래 중")
    whisper("M|555-1")
    assert(WakaoDispatch1.text.text=="파티 다시 초대")
    assert(alerts==beforeRequest and callClips==driverClips,"no driver alert until party join")
    roster(true)
    assert(alerts==beforeRequest+1 and callClips==driverClips+1 and not WakaoRideAlert:IsShown())
    roster(true)
    partyPacket("기사","@나-테스트|M|555-1")
    assert(alerts==beforeRequest+1,"no duplicate alert for driver")
    assert(callClips==driverClips+1)
    print("PASS: identical Call.ogg for driver and rider, no double sound, SFX and Master")
    partyPacket("기사","@나-테스트|C|555-1")
    click(WakaoDispatch1)
    assert(WakaoScore5:IsShown())
    partyPacket("기사","@나-테스트|V|555-1|5")
    partyPacket("기사","@나-테스트|V|555-1|1")
    local stats=taxiApp.dispatch:stats()
    assert(stats.driver.points==5 and stats.driver.votes==1 and stats.driver.gold==3)
    assert(taxiApp.badge.text=="호출 가능")
    click(WakaoScore3)
    click(WakaoDispatch2)
    partyPacket("기사","@나-테스트|Y|555-1|3")
    assert(stats.records[1].sent==3 and not WakaoScore5:IsShown())
    click(WakaoDispatch3)
    click(WakaoDriverNav4)
    assert(rideTitle("알림") and WakaoDispatch1.text.text:find("거래 완료") and not WakaoDispatch1.text.text:find("수입"))
    assert(WakaoDispatch2Delete and WakaoDispatch2Delete:IsShown(),"missing rider notification delete action")
    assert(not (WakaoDispatch1Delete and WakaoDispatch1Delete:IsShown()),"driver income is protected")
    local sent=#transmissions
    click(WakaoDispatch2Delete)
    click(WakaoBackButton)
    assert(rideTitle("알림") and WakaoDispatch2.notice.route.text:find("오그리마") and WakaoDispatch2Delete:IsShown())
    click(WakaoDispatch2Delete)
    assert(WakaoDispatch2.text.text=="삭제 확인")
    assert(not WakaoRidePanel.testHeader:IsShown() and WakaoRideReceipt:IsShown() and not WakaoInboxHeader:IsShown())
    click(WakaoDispatch2)
    assert(WakaoDispatch1.notice.route.text:find("오그리마") and not WakaoDispatch2:IsShown())
    assert(rideTitle("알림"))
    assert(#transmissions==sent and stats.rider.trips==1 and stats.rider.gold==3)
    assert(#stats.records==2 and stats.records[2].sent==4 and stats.driver.gold==3)
    partyPacket("기사","@나-테스트|V|"..rideID.."|5")
    partyPacket("기사","@나-테스트|V|"..rideID.."|5")
    assert(stats.rider.points==5 and stats.rider.votes==1,"late rating must count exactly once")
    click(WakaoBackButton)
    click(WakaoDriverNav5)
    assert(contains("5.0점 (1)"))
    f:Hide()
    f=login()
    assert(taxiApp.dispatch:stats().driver.votes==1)
    SlashCmdList.WAKAOPHONE()
    click(WakaoTaxiIcon)
    click(WakaoPassengerNav4)
    assert(rideTitle("알림") and WakaoDispatch1.notice.route.text:find("오그리마") and not WakaoDispatch2:IsShown())
    click(WakaoBackButton)
    click(WakaoPassengerNav5)
    click(WakaoProfileRow2)
    assert(WakaoDispatch1.text.text:find("오그리마") and not WakaoDispatch2:IsShown())
    assert(contains("총수익 3골드  ·  총지출 3골드"))
    click(WakaoDispatch1)
    assert(contains("3점으로 평가했어요.") and not WakaoDispatch2:IsShown())
    f:Hide()
    print("PASS: rider-only deletion in inbox and ledger, relog, late rating and existing votes")
    GetChannelName,GetNumDisplayChannels,GetChannelDisplayInfo=nil,nil,nil
    print("PASS: solo directory only, empty list, automatic discovery, direct choice, invite, party join, cancel, double confirmation and saved ratings")
end

do
    local prevSend,prevSound,prevTell=C_ChatInfo.SendAddonMessage,PlaySoundFile,ChatFrame_SendTell
    local oldGroup,oldRaid,oldZone=IsInGroup,IsInRaid,GetRealZoneText
    local function forbidden() error("Unexpected party API") end
    IsInGroup,IsInRaid=forbidden,forbidden
    GetRealZoneText=function() return "가젯잔" end
    local out,sounds,tell={},0,nil
    local visible=true
    function GetChannelName(channel)
        assert(channel=="WakaoEatsHorde")
        return 8,channel
    end
    function GetNumDisplayChannels() return 1 end
    function GetChannelDisplayInfo() return "WakaoEatsHorde",false,false,8,visible and 2 or 1 end
    ChatFrame_SendTell=function(name) tell=name end
    C_ChatInfo.SendAddonMessage=function(k,m,ch,target)
        assert(k=="WakaoEats3H" and ch=="WHISPER" and target=="기사-테스트")
        out[#out+1]=m
        return 0
    end
    PlaySoundFile=function(path,ch)
        assert(path=="Interface\\AddOns\\Wakao\\EatsOrder.ogg" and ch=="SFX")
        sounds=sounds+1
        return true
    end
    local function receive(m,ch)
        WakaoEatsNet.scripts.OnEvent(WakaoEatsNet,"CHAT_MSG_ADDON","WakaoEats3H",m,ch or "WHISPER","기사-테스트")
    end
    local opts=WakaoDB.preferences.apps.eats
    local old=opts.sound
    opts.sound=true
    SlashCmdList.WAKAOPHONE()
    click(WakaoEatsIcon)
    assert(WakaoEatsHome:IsShown() and not WakaoTaxiIcon:IsShown())
    local dockLabels={["홈"]=0,["진행 중"]=0,["주문내역"]=0,["내 정보"]=0}
    local count=0
    for _,v in ipairs(texts) do
        local p=v.parent
        while p and p~=WakaoEats and p~=WakaoEatsProfile do p=p.parent end
        if p==WakaoEats then
            count=count+1
            assert(v.font==STANDARD_TEXT_FONT and v.flags=="" and (v.size==12 or v.size==13 or v.size==14 or v.size==16))
            if dockLabels[v.text] and v.parent and v.parent.caption==v and v.parent.parent==WakaoEatsHome then
                assert(v.size==12 and v.point[2]==0 and v.point[3]==-27 and v.w==70 and v.h==18)
                dockLabels[v.text]=dockLabels[v.text]+1
            end
            if v.parent==WakaoEatsSearch then assert(v.size==WakaoEatsSearch.size) end
        end
    end
    assert(count>60 and not contains("마법사 물빵  >") and contains("영약·비약"))
    assert(WakaoEatsHome.banner.w==270 and WakaoEatsHome.banner.h==91)
    for i,name in ipairs({"홈","진행 중","주문내역","내 정보"}) do
        local b=_G["WakaoEatsNav"..i]
        assert(b.caption.text==name and b.point[2]==1+70*(i-1))
    end
    local oldMini=GetMinimapZoneText
    GetMinimapZoneText=function() return "세나리온 의회" end
    click(WakaoEatsNav1)
    assert(contains("세나리온 의회"))
    GetMinimapZoneText=oldMini
    click(WakaoEatsNav1)
    for _,n in pairs(dockLabels) do assert(n==1) end
    print("PASS: Eats client font, text sizes, original artwork, location and dock alignment",count)
    WakaoEatsSearch:SetText("  상급 치유 물약 10개 ")
    WakaoEatsSearch.scripts.OnEnterPressed(WakaoEatsSearch)
    assert(WakaoEatsItem:GetText()=="상급 치유 물약 10개")
    WakaoEatsOtherNote:SetText("은행 앞")
    click(WakaoEatsOtherNext)
    assert(not WakaoEatsFavorite and not WakaoEatsSaved)
    click(WakaoBackButton)
    assert(WakaoEatsOther:IsShown() and WakaoEatsOtherNote:GetText()=="은행 앞")
    click(WakaoEatsOtherNext)
    click(WakaoEatsSearchSellers)
    WakaoEatsName:SetText("기사")
    click(WakaoEatsLookup)
    assert(out[1]=="Q")
    for _,prefix in ipairs({"WakaoEats2","WakaoEats3A"}) do
        WakaoEatsNet.scripts.OnEvent(nil,"CHAT_MSG_ADDON",prefix,"AD|2|0|0|0|가젯잔","WHISPER","기사-테스트")
    end
    receive("AD|2|0|0|0|스톰윈드")
    assert(not WakaoEatsSend:IsShown())
    visible=false
    now=now+1
    receive("AD|2|0|0|0|가젯잔")
    assert(not WakaoEatsSend:IsShown(),"unlisted seller")
    visible=true
    now=now+1
    receive("AD|0|0|0|0|가젯잔")
    click(WakaoEatsSend)
    local id=assert(out[2]:match("^REQ|([0-9%-]+)|O|0|0|0|%-|상급 치유 물약 10개|은행 앞|가젯잔$"))
    click(WakaoBackButton)
    click(WakaoEatsNav2)
    assert(WakaoEatsProgress:IsShown() and contains("진행 중인 주문") and WakaoEatsCancel:IsShown())
    receive("YES|"..id)
    assert(WakaoEatsAction1.caption.text:find("선택하기"))
    click(WakaoEatsAction1)
    assert(out[3]=="PICK|"..id)
    receive("LINK|"..id)
    click(WakaoEatsAction1)
    assert(tell=="기사-테스트")
    click(WakaoEatsAction2)
    click(WakaoBackButton)
    click(WakaoEatsNav2)
    assert(not WakaoEatsAction2:IsShown() and WakaoEatsAction1:IsShown())
    receive("DONE|"..id)
    assert(WakaoEatsRating:IsShown())
    click(WakaoEatsScore5)
    click(WakaoEatsRate)
    assert(out[#out]=="RATE|"..id.."|5")
    receive("RACK|"..id.."|5")
    click(WakaoEatsFinish)
    click(WakaoEatsNav2)
    assert(WakaoEatsOrderHome:IsShown() and not WakaoEatsCancel:IsShown() and not WakaoEatsAction1:IsShown())
    click(WakaoEatsOrderHome)
    click(WakaoEatsNav3)
    click(WakaoEatsPick1)
    assert(WakaoEatsItem:GetText()=="상급 치유 물약 10개" and WakaoEatsOtherNote:GetText()=="")
    click(WakaoBackButton)
    click(WakaoBackButton)
    click(WakaoEatsRecent)
    assert(WakaoEatsItem:GetText()=="상급 치유 물약 10개")
    click(WakaoBackButton)
    click(WakaoEatsMage)
    click(WakaoEatsFoodNext)
    assert(WakaoEatsFood:IsShown())
    click(WakaoEatsCount13)
    click(WakaoEatsCount22)
    click(WakaoEatsFoodNext)
    assert(contains("마법사 물빵\n\n물 20개 + 빵 1개"))
    click(WakaoBackButton)
    click(WakaoBackButton)
    assert(not WakaoEatsToggle and not WakaoEatsInbox and not WakaoEatsQuick5)
    local original=faction
    faction="Horde"
    click(WakaoEatsNav1)
    assert(WakaoEatsHome.banner.path:match("EatsHorde$"))
    faction="Alliance"
    click(WakaoEatsNav1)
    assert(WakaoEatsHome.banner.path:match("EatsAlliance$"))
    faction=original
    click(WakaoEatsQuick3)
    for i,title in ipairs({"영약","비약"}) do
        click(_G["WakaoEatsAlchemy"..i])
        assert(WakaoEatsItem:GetText()==title)
        click(WakaoBackButton)
    end
    click(WakaoBackButton)
    click(WakaoEatsQuick4)
    assert(WakaoEatsItem:GetText()=="음식")
    click(WakaoBackButton)
    local portraits=portraitUpdates
    click(WakaoEatsNav4)
    assert(WakaoEatsProfile:IsShown() and not WakaoProfile:IsShown() and portraitUpdates==portraits+1)
    local function profileText(value)
        for _,v in ipairs(texts) do if v.parent==WakaoEatsProfile and v.text==value then return true end end
    end
    for _,v in ipairs({"내 정보","WAPANG EATS","별빛나그네","Lv. 60  ·  흑마법사","구매자 평점","판매자 평점","1회","구매 완료","판매 완료"}) do
        assert(profileText(v),v)
    end
    assert(not profileText("예상 지출") and not profileText("예상 매출") and not WakaoEatsProfileRow3)
    for _,prefix in ipairs({"WakaoEatsProfileRow","WakaoEatsTotal"}) do
        for i=1,2 do
            click(_G[prefix..i])
            assert(WakaoEatsLogRow1:IsShown()==(i==1))
            click(WakaoBackButton)
            assert(WakaoEatsProfile:IsShown())
        end
    end
    click(WakaoEatsProfileNav1)
    assert(WakaoEatsHome:IsShown())
    click(WakaoEatsNav4)
    print("PASS: Eats shared portrait, separate stats, profile rows and return navigation")
    click(WakaoBackButton)
    local before=#out
    receive("Q")
    assert(#out==before)
    WakaoEatsSearch:SetText("입력 유지")
    click(WakaoEatsToSeller)
    assert(WakaoEatsHome:IsShown() and not WakaoEatsShop:IsShown() and WakaoEatsToSeller.caption.text=="구매자 모드")
    click(WakaoEatsToSeller)
    assert(WakaoEatsHome:IsShown() and WakaoEatsSearch:GetText()=="입력 유지" and WakaoEatsToSeller.caption.text=="판매자 모드")
    click(WakaoEatsToSeller)
    click(WakaoEatsRecent)
    assert(WakaoEatsShop:IsShown() and not WakaoEatsHome:IsShown())
    receive("Q")
    assert(#out==before)
    click(WakaoEatsShopLog)
    assert(not WakaoEatsLogRow1:IsShown())
    click(WakaoBackButton)
    click(WakaoEatsShopInfo)
    click(WakaoEatsSetup)
    click(WakaoEatsSavePrices)
    assert(contains("물 무료 · 빵 무료\n배달비 무료 · 기타는 협의"))
    click(WakaoEatsSetup)
    click(WakaoEatsNegotiate)
    assert(contains("금액은 귓속말로 협의하세요."))
    click(WakaoBackButton)
    click(WakaoEatsDuty)
    click(WakaoHomeButton)
    click(WakaoEatsIcon)
    assert(WakaoEatsHome:IsShown())
    click(WakaoEatsRecent)
    assert(WakaoEatsShop:IsShown() and not WakaoEatsToBuyer:IsShown())
    receive("Q","PARTY")
    local n=#out
    for _,prefix in ipairs({"WakaoEats2","WakaoEats3A"}) do
        WakaoEatsNet.scripts.OnEvent(nil,"CHAT_MSG_ADDON",prefix,"Q","WHISPER","기사-테스트")
    end
    visible=false
    now=now+1
    receive("Q")
    visible=true
    now=now+1
    local previous=faction
    faction=nil
    receive("Q")
    faction=previous
    assert(#out==n,"unknown, unlisted, opposing or legacy discovery")
    receive("Q")
    assert(#out==n+1)
    local req="REQ|777-1|O|0|0|0|-|물약|은행 앞|가젯잔"
    receive(req,"PARTY")
    WakaoEatsNet.scripts.OnEvent(nil,"CHAT_MSG_ADDON","WakaoEats3A",req,"WHISPER","기사-테스트")
    assert(sounds==0)
    receive(req)
    now=now+6
    receive(req)
    assert(sounds==1)
    click(WakaoEatsIncoming1)
    click(WakaoEatsAccept)
    click(WakaoBackButton)
    click(WakaoEatsDuty)
    assert(WakaoEatsProgress:IsShown() and not WakaoEatsAction1:IsShown())
    receive("PICK|777-1")
    click(WakaoEatsAction1)
    assert(tell=="기사-테스트")
    click(WakaoEatsCancel)
    click(WakaoEatsCancel)
    assert(WakaoEatsRating:IsShown() and not WakaoEatsRate:IsShown())
    click(WakaoEatsFinish)
    opts.sound=false
    receive("REQ|777-2|O|0|0|0|-|음식||가젯잔")
    assert(sounds==1 and WakaoEatsIncoming1.caption.text:find("음식"))
    click(WakaoEatsDuty)
    assert(out[#out]=="NO|777-2" and not WakaoEatsIncoming1:IsShown())
    click(WakaoEatsShopLog)
    assert(WakaoEatsLogRow1.caption.text:find("판매") and not WakaoEatsLogRow2:IsShown())
    click(WakaoBackButton)
    click(WakaoEatsToBuyer)
    assert(WakaoEatsHome:IsShown() and not WakaoEatsShop:IsShown())
    now=now+6
    receive("REQ|777-3|O|0|0|0|-|음식||가젯잔")
    assert(out[#out]=="NO|777-3")
    click(WakaoHomeButton)
    GetChannelName,GetNumDisplayChannels,GetChannelDisplayInfo=nil,nil,nil
    print("PASS: Eats faction channels, private lookup, roster, foreign and legacy messages")
    IsInGroup,IsInRaid,GetRealZoneText=oldGroup,oldRaid,oldZone
    assert(not WakaoEats:IsShown() and WakaoTaxiIcon:IsShown())
    click(WakaoTaxiIcon)
    assert(not WakaoEatsIcon:IsShown())
    click(WakaoHomeButton)
    click(WakaoOpenSettings)
    assert(not WakaoEatsIcon:IsShown())
    click(WakaoHomeButton)
    f:Hide()
    C_ChatInfo.SendAddonMessage,PlaySoundFile,ChatFrame_SendTell=prevSend,prevSound,prevTell
    opts.sound=old
    print("PASS: Eats WHISPER order, seller, checkout, rating, reorder, sound and navigation")
end
