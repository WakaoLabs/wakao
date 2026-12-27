local addon, app = ...
local sections,byID={},{}
-- Apps register independent settings before ADDON_LOADED. No app is enabled by registration.
function app.registerSettings(id,title,defaults,pages,onChange)
    assert(not byID[id] and #pages>0 and #pages<=3)
    local section={id=id,title=title,defaults=defaults,pages=pages,onChange=onChange}
    sections[#sections+1]=section
    byID[id]=section
end
app.registerSettings("phone","공통",{
    minimap=true,locked=false,reduceMotion=false,scale=100,
},{
        {"화면",
            {"scale","휴대폰 크기","누를 때마다 크기가 바뀌어요."},
            {"locked","휴대폰 위치 고정","드래그로 이동하지 않아요."},
            {"minimap","미니맵 아이콘","숨겨도 /와카오 로 열 수 있어요."},
            {"reduceMotion","동작 줄이기","지도 파동과 대기 막대를 멈춰요."},
            {"position","위치 초기화","휴대폰과 미니맵 아이콘을 옮겨요."}},
})
local function loadPreferences(db)
    if type(db.apps)~="table" then db.apps={} end
    for _,s in ipairs(sections) do
        if s.id=="phone" then s.values=db
        else
            if type(db.apps[s.id])~="table" then db.apps[s.id]={} end
            s.values=db.apps[s.id]
            if s.id=="taxi" then
                for key in pairs(s.defaults) do
                    if s.values[key]==nil then s.values[key]=db[key] end
                    db[key]=nil
                end
            end
        end
    end
end
function app.option(key,id)
    local s=byID[id or "phone"]
    local value=s.values and s.values[key]
    if s.id=="phone" and key=="scale" then
        if value==85 or value==115 then return value end
    elseif type(value)=="boolean" then return value end
    return s.defaults[key]
end
local media = "Interface\\AddOns\\" .. addon .. "\\"
local phone = CreateFrame("Frame", "WakaoPhone", UIParent)
phone:Hide()
phone:SetSize(304, 594)
phone:SetFrameStrata("DIALOG")
phone:SetClampedToScreen(true)
phone:SetMovable(true)
phone:EnableMouse(true)
phone:RegisterForDrag("LeftButton")
table.insert(UISpecialFrames, "WakaoPhone")

local background = phone:CreateTexture(nil, "BACKGROUND")
background:SetAllPoints(phone)
background:SetColorTexture(0.035, 0.087, 0.22, 1)

local landscape = phone:CreateTexture(nil, "BORDER")
-- Extend behind the status bar and fade into the navy base beneath the icons.
landscape:SetPoint("TOP", 0, -8)
landscape:SetSize(286, 426)

-- Blend into the launcher dock without changing the wallpaper art.
local fade=phone:CreateTexture(nil,"ARTWORK")
fade:SetPoint("TOP",0,-318)
fade:SetSize(286,116)
if fade.SetGradient and CreateColor then
    fade:SetColorTexture(1,1,1)
    fade:SetGradient("VERTICAL",CreateColor(.035,.087,.22,1),CreateColor(.035,.087,.22,0))
end

-- Keep the clock readable against bright skies without a rectangular panel.
local shade = phone:CreateTexture(nil, "ARTWORK")
shade:SetPoint("TOP", 0, -8)
shade:SetSize(286, 224)
if shade.SetGradient and CreateColor then
    shade:SetColorTexture(1, 1, 1)
    shade:SetGradient("VERTICAL", CreateColor(0.02, 0.04, 0.14, 0), CreateColor(0.02, 0.04, 0.14, 0.60))
end

-- Transparent display cutout keeps the bezel and controls above the scenery.
local shell = phone:CreateTexture(nil, "ARTWORK", nil, 1)
shell:SetAllPoints(phone)
shell:SetTexture(media .. "Phone")

local lastTexture
local function updateLandscape(hour)
    local faction=UnitFactionGroup("player")
    if faction~="Alliance" and faction~="Horde" then
        landscape:Hide()
        return
    end
    local phase=hour>=6 and hour<18 and "Morning" or "Evening"
    local texture=faction..phase
    if texture~=lastTexture then
        landscape:SetTexture(media..texture)
        lastTexture=texture
    end
    landscape:Show()
end

local function label(x, y, width, size)
    local text = phone:CreateFontString(nil, "OVERLAY")
    text:SetFont(STANDARD_TEXT_FONT, size, "")
    text:SetTextColor(1, 1, 1)
    text:SetShadowColor(0.02, 0.04, 0.14, 0.6)
    text:SetShadowOffset(0, -1)
    text:SetPoint("TOP", x, -y)
    text:SetWidth(width)
    text:SetWordWrap(false)
    text:SetJustifyH("CENTER")
    return text
end

local status = label(-109, 18, 56, 14)
local clock = label(0, 81, 240, 52)
-- Korea Standard Time from Unix seconds, independent of the realm's day/night cycle.
function app.phoneTime()
    local stamp=GetServerTime and GetServerTime()
    if not stamp or stamp<=0 then stamp=time and time() end
    local hour,minute
    if stamp and stamp>0 then
        local minutes=math.floor(stamp/60)+9*60
        hour,minute=math.floor(minutes/60)%24,minutes%60
    else
        hour,minute=GetGameTime()
    end
    return string.format("%02d:%02d",hour,minute),hour
end
local function refresh()
    local value,hour=app.phoneTime()
    status:SetText(value)
    clock:SetText(value)
    if app.refresh then app.refresh(value) end
    updateLandscape(hour)
end

local dragging
local function stopDrag(self)
    if not dragging then return end
    dragging = false
    self:StopMovingOrSizing()
    local x, y = self:GetCenter()
    if not x or not y then return end
    local scale=self:GetScale()
    WakaoDB.position = { x = x*scale / UIParent:GetWidth(), y = y*scale / UIParent:GetHeight() }
end

local function restore()
    local pos = WakaoDB.position
    phone:ClearAllPoints()
    if type(pos) == "table" and type(pos.x) == "number" and type(pos.y) == "number"
        and pos.x >= 0 and pos.x <= 1 and pos.y >= 0 and pos.y <= 1 then
        phone:SetPoint("CENTER", UIParent, "BOTTOMLEFT",
            pos.x * UIParent:GetWidth()/phone:GetScale(), pos.y * UIParent:GetHeight()/phone:GetScale())
    else
        phone:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -36, 90)
    end
end

phone:SetScript("OnDragStart", function(self)
    if app.option("locked") then return end
    dragging = true
    self:StartMoving()
end)
phone:SetScript("OnDragStop", stopDrag)
phone:SetScript("OnHide", function(self)
    stopDrag(self)
    if app.close then app.close() end
end)
phone:SetScript("OnShow", function()
    restore()
    refresh()
end)
local elapsed = 0
phone:SetScript("OnUpdate", function(_, delta)
    elapsed = elapsed + delta
    if elapsed >= 1 then
        elapsed = 0
        refresh()
    end
end)

local function toggle()
    if phone:IsShown() then phone:Hide() else phone:Show() end
end

local function tooltip(button, title, help)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText(title)
        GameTooltip:AddLine(help, 1, 1, 1)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function roundLayer(button, layer, size)
    local texture = button:CreateTexture(nil, layer)
    texture:SetSize(size, size)
    texture:SetPoint("CENTER")
    local mask = button:CreateMaskTexture()
    mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(texture)
    texture:AddMaskTexture(mask)
    return texture
end

local function createLauncher()
    local button = CreateFrame("Button", "WakaoMinimapButton", Minimap)
    button:SetSize(27, 27)
    button:SetFrameLevel(Minimap:GetFrameLevel() + 8)
    roundLayer(button, "BACKGROUND", 27):SetColorTexture(0.14, 0.08, 0.03)
    roundLayer(button, "ARTWORK", 25):SetColorTexture(0.90, 0.69, 0.31)
    roundLayer(button, "OVERLAY", 22):SetTexture(media .. "Icon")
    button:SetHighlightTexture(136477, "ADD") -- UI-Minimap-ZoomButton-Highlight

    -- Store the angle in radians so the icon stays on the rim after a resize.
    local angle = WakaoDB.minimapAngle
    if type(angle) ~= "number" or not (math.abs(angle) <= math.pi) then
        angle = math.rad(135)
    end
    local function position()
        local radius = math.min(Minimap:GetWidth(), Minimap:GetHeight()) / 2 + 3
        button:ClearAllPoints()
        button:SetPoint("CENTER", Minimap, "CENTER", radius * math.cos(angle), radius * math.sin(angle))
    end
    local function followCursor()
        local cx, cy = Minimap:GetCenter()
        if not cx or not cy then return end
        local x, y = GetCursorPosition()
        local scale = Minimap:GetEffectiveScale()
        local dx, dy = x / scale - cx, y / scale - cy
        if dx * dx + dy * dy < 1 then return end
        angle = math.atan2(dy, dx)
        position()
    end
    position()
    Minimap:HookScript("OnSizeChanged", position)
    button:SetScript("OnShow", position)
    function app.applyPreferences()
        button:SetShown(app.option("minimap"))
        phone:SetScale(app.option("scale")/100)
        if phone:IsShown() then restore() end
        if app.mapSharing and app.mapSharing() and not app.option("allowSharing","taxi") then
            app.toggleMapSharing()
        end
        if app.refresh then app.refresh() end
    end
    function app.resetPosition()
        WakaoDB.position,WakaoDB.minimapAngle=nil,nil
        angle=math.rad(135)
        position()
        restore()
    end
    local dragged = false
    button:RegisterForClicks("LeftButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetScript("OnMouseDown", function() dragged = false end)
    button:SetScript("OnDragStart", function(self)
        dragged = true
        GameTooltip:Hide()
        self:SetScript("OnUpdate", followCursor)
    end)
    local function finish(self)
        self:SetScript("OnUpdate", nil)
        if dragged then WakaoDB.minimapAngle = angle end
    end
    button:SetScript("OnDragStop", finish)
    button:SetScript("OnHide", finish)
    button:SetScript("OnClick", function()
        if not dragged then toggle() end
    end)
    tooltip(button, "Wakao", "좌클릭: 휴대폰 열기 / 닫기\n왼쪽 드래그: 미니맵 테두리 따라 이동")
end

-- Match the two active navigation glyphs along the bottom of Phone.tga.
local function closeButton(name, title, x)
    local button = CreateFrame("Button", name, phone)
    button:SetPoint("BOTTOM", x, 11)
    button:SetSize(58, 32)
    button:RegisterForClicks("LeftButtonUp")
    button:SetScript("OnClick", function()
        if app.back and app.back(name == "WakaoHomeButton") then return end
        phone:Hide()
    end)
    tooltip(button, title, "앱에서 돌아가기 / 휴대폰 닫기")
end

closeButton("WakaoHomeButton", "홈", 0)
closeButton("WakaoBackButton", "뒤로 가기", 77)

phone:RegisterEvent("ADDON_LOADED")
phone:SetScript("OnEvent", function(self, _, name)
    if name ~= addon then return end
    self:UnregisterEvent("ADDON_LOADED")
    if type(WakaoDB) ~= "table" then WakaoDB = {} end
    if type(WakaoDB.preferences)~="table" then WakaoDB.preferences={} end
    loadPreferences(WakaoDB.preferences)
    SLASH_WAKAOPHONE1 = "/wakao"
    SLASH_WAKAOPHONE2 = "/와카오"
    SlashCmdList.WAKAOPHONE = toggle
    createLauncher()
    app.applyPreferences()
end)

function app.buildSettings(settingsScreen,systemBars,place,box,hit,label,hideApps)
    local white,ink,blue,gray={1,1,1},{.05,.08,.16},{.09,.26,.91},{.92,.93,.96}
    local settingsIcon
    box(settingsScreen,-1,-26,284,576,white)
    systemBars(settingsScreen,false)
    label(settingsScreen,0,0,42,42,"<",18,blue)
    hit(settingsScreen,0,0,42,42,app.close)
    label(settingsScreen,44,0,224,42,"휴대폰 설정",15,ink,"LEFT")
    box(settingsScreen,0,42,282,1,gray)
    local prefs=place(CreateFrame("Frame","WakaoSettings",settingsScreen),0,43,282,483)
    local section,selected,buttons,tabs,rows=sections[1],1,{},{},{}
    local function draw()
        local pages=section.pages
        for i,s in ipairs(sections) do
            local width=264/#sections
            local btn=buttons[i]
            if not btn then
                btn=hit(prefs,0,0,1,1,function()
                    section,selected=s,1
                    draw()
                end,"WakaoSettingsGroup"..i)
                btn.title=label(btn,0,0,1,1,s.title,12,ink)
                btn.mark=box(btn,2,36,1,3,blue)
                buttons[i]=btn
            end
            btn:ClearAllPoints()
            place(btn,9+(i-1)*width,2,width,40)
            btn.title:SetSize(width,36)
            btn.title:SetTextColor(unpack(s==section and blue or ink))
            btn.mark:SetSize(width-4,3)
            btn.mark:SetShown(s==section)
        end
        for i,tab in ipairs(tabs) do
            tab:SetShown(pages[i]~=nil)
            if pages[i] then
                local width=264/#pages
                tab:ClearAllPoints()
                place(tab,9+(i-1)*width,49,width,31)
                tab.fill:SetSize(width-2,31)
                tab.fill:SetColorTexture(unpack(i==selected and ink or gray))
                tab.title:SetText(pages[i][1])
                tab.title:SetSize(width-2,31)
                tab.title:SetTextColor(unpack(i==selected and white or ink))
            end
        end
        for i,b in ipairs(rows) do
            local item=pages[selected][i+1]
            b:SetShown(item~=nil)
            if item then
                local key=item[1]
                local v=app.option(key,section.id)
                local muted=section.id=="taxi" and selected==1 and i>1 and not app.option("sound","taxi")
                b.title:SetText(item[2])
                b.help:SetText(item[3])
                local value=v and "켜짐" or "꺼짐"
                if key=="scale" then value=v.."%"
                elseif key=="position" then value="복원"
                elseif key=="master" then value=v and "주 음량" or "효과음" end
                b.value:SetText(value)
                local on=not muted and (v or key=="position" or key=="master")
                b.fill:SetColorTexture(unpack(on and blue or gray))
                b.value:SetTextColor(unpack(on and white or ink))
            end
        end
    end
    for i=1,3 do
        local tab=hit(prefs,0,0,1,1,function()
            selected=i
            draw()
        end,"WakaoSettingsTab"..i)
        tab.fill=box(tab,0,0,1,1,gray)
        tab.title=label(tab,0,0,1,1,"",12,ink)
        tabs[i]=tab
    end
    for i=1,5 do
        local b=hit(prefs,10,85+(i-1)*61,262,61,function()
            local key=section.pages[selected][i+1][1]
            if key=="position" then
                app.resetPosition()
            elseif key=="scale" then
                section.values.scale=({[85]=100,[100]=115,[115]=85})[app.option(key)]
            else
                section.values[key]=not app.option(key,section.id)
            end
            app.applyPreferences()
            if section.onChange then section.onChange(key,app.option(key,section.id)) end
            draw()
        end,"WakaoSetting"..i)
        b.title=label(b,3,7,193,24,"",13,ink,"LEFT")
        b.help=label(b,3,31,198,29,"",10,{.31,.36,.46},"LEFT")
        b.help:SetWordWrap(true)
        b.fill=box(b,204,18,55,29,gray)
        b.value=label(b,204,18,55,29,"",11,ink)
        box(b,0,60,262,1,gray)
        rows[i]=b
    end
    label(prefs,5,390,272,30,"변경 사항은 바로 적용되고 자동 저장돼요.",11,ink)
    local done=hit(prefs,12,427,258,42,app.close,"WakaoSettingsDone")
    box(done,0,0,258,42,{1,.84,.12})
    label(done,0,0,258,42,"완료",14,ink)
    local function openSettings()
        hideApps()
        settingsIcon:Hide()
        section,selected=sections[1],1
        draw()
        settingsScreen:Show()
        app.refresh()
    end
    -- Match the rightmost app in Phone.tga, one row above it.
    settingsIcon=hit(phone,197,279,76,97,openSettings,"WakaoOpenSettings")
    settingsIcon:SetFrameLevel(phone:GetFrameLevel()+1)
    local wrench=place(settingsIcon:CreateTexture(nil,"ARTWORK"),3,5,70,70)
    wrench:SetTexture(media.."Settings")
    local caption=label(settingsIcon,0,76,76,20,"설정",12,white)
    caption:SetShadowColor(.02,.04,.14,.95)
    caption:SetShadowOffset(0,-1)
    return settingsIcon
end
