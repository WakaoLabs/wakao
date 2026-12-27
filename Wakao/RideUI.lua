local _,app=...
local navy,blue,gray,yellow,white={.04,.075,.16},{.1,.3,.87},{.93,.95,.99},{1,.84,.12},{1,1,1}
local function rating(side)
    return side.votes>0 and string.format("%.1f점 (%d)",side.points/side.votes,side.votes) or "평가 없음"
end
local function fare(t) return t.fee==0 and "무료" or t.fee.."골드" end
local function service(t) return t.kind=="P" and "차원문 · 선불" or "소환 · 후불" end
local function summary(t)
    return t.city.."  /  "..service(t).."\n"..t.peer.."  ·  "..fare(t)
end
local function button(c,parent,x,y,w,h,id)
    local b=c.hit(parent,x,y,w,h,function(self) if self.run then self.run() end end,id)
    b.bg=c.box(b,0,0,w,h,gray)
    b.text=c.label(b,4,0,w-8,h,"",12,navy)
    b.text:SetWordWrap(true)
    b:Hide()
    local bar
    return function(text,fn,color,score)
        if score and not bar then bar=app.starBar(b,181,17,14,2) end
        if bar then bar(score) end
        b.text:SetSize(score and 170 or w-8,h)
        b.run=fn
        b.text:SetText(text or "")
        b.bg:SetColorTexture(unpack(color or gray))
        b:SetShown(text~=nil)
    end
end
function app.mountRides(c)
    local d=app.dispatch
    local panel=c.place(CreateFrame("Frame","WakaoRidePanel",c.sheet),0,44,282,480)
    app.ridePanel=panel
    panel:Hide()
    c.box(panel,8,6,266,78,navy)
    local info=c.label(panel,14,8,254,73,"",13,white)
    info:SetWordWrap(true)
    local hint=c.label(panel,10,88,262,44,"",11,blue)
    hint:SetWordWrap(true)
    local rows={}
    for i=1,6 do rows[i]=button(c,panel,8,136+55*(i-1),266,49,"WakaoDispatch"..i) end
    local picker=app.starPicker(panel,137)
    local toast=button(c,UIParent,0,0,254,38,"WakaoRideAlert")
    local anchor=WakaoRideAlert
    anchor:ClearAllPoints()
    anchor:SetPoint("TOP",UIParent,"TOP",0,-95)
    anchor:SetFrameStrata("DIALOG")
    local page,record,choice,selection,timeoutAt
    local lookup=c.place(CreateFrame("EditBox","WakaoLookup",panel),17,151,246,34)
    lookup:SetFont(STANDARD_TEXT_FONT,13,"")
    lookup:SetTextColor(unpack(navy))
    lookup:SetMaxLetters(60)
    lookup:SetAutoFocus(false)
    local field=c.box(panel,8,147,266,42,gray)
    lookup:SetScript("OnHide",function(self) self:ClearFocus() end)
    lookup:SetScript("OnEscapePressed",function(self) self:ClearFocus() end)
    local outside=button(c,c.waiting,10,300,262,35,"WakaoOutside")
    local function flip()
        if not app.option("allowSharing","taxi") then return c.notice("기사 검색","설정에서 파티 공유를 허용해 주세요.") end
        if app.recruiting then app.outsideOff=true; app.allowOutside(false); app.refresh(); return end
        c.notice("파티 밖 호출 받기","캐릭터명으로 조회하는 이용자에게 서비스와 요금, 차원문 출발 지역을 알려요. 호출을 수락하면 일반 파티에 초대해요.","호출 받기",function()
            if app.allowOutside(true) then app.outsideOff=false; c.showWaiting()
            else c.notice("기사 등록","출근 상태와 애드온 통신을 확인하세요.") end
        end)
    end
    local function visible()
        return c.phone:IsShown() and c.screen:IsShown() and c.sheet:IsShown() and panel:IsShown()
    end
    app.finding=function()
        return c.phone:IsShown() and c.screen:IsShown() and c.sheet:IsShown() and
            (app.isBooking() or (panel:IsShown() and (page=="drivers" or page=="lookup")))
    end
    local function show(kind,title,body,help)
        if kind~="rating" then record,choice=nil,nil end
        page=kind
        c.detail(title)
        panel:Show()
        lookup:Hide()
        field:Hide()
        info:SetText(body)
        hint:SetText(help or "")
        for _,row in ipairs(rows) do row() end
        picker()
    end
    local function notify(text,fn)
        timeoutAt=GetTime()+12
        toast(text,function()
            toast()
            if not c.phone:IsShown() then c.phone:Show() end
            if not c.screen:IsShown() then c.launch() end
            fn()
        end,yellow)
    end
    local function stats()
        if not WakaoDB or not UnitFullName then return end
        local s=d:stats()
        if not s then return end
        for i,role in ipairs({s.rider,s.driver}) do
            c.totals[i]:SetText(role.trips.."회")
            c.totals[i+2]:SetText(role.gold.."골드")
            c.stars[i]:SetText(rating(role))
            c.stars["bar"..i](role.votes>0 and role.points/role.votes or 0)
        end
        c.shift[1]:SetText(s.daily.."골드")
        c.shift[2]:SetText(s.count.."회")
        c.shift[3]:SetText((s.seconds>0 and math.floor(s.daily*3600/s.seconds) or 0).."골드")
        local avg=s.driver.votes>0 and s.driver.points/s.driver.votes or 0
        c.shift.bar(avg)
        c.shift[4]:SetText(avg>0 and string.format("%.1f",avg) or "평가 없음")
        app.badge:SetText(d.trip and "진행 중" or #d.queue.."명")
    end
    local lastDuty="off"
    function app.syncRide(duty)
        if lastDuty~=duty and duty=="active" and app.option("allowSharing","taxi") and not app.outsideOff then app.allowOutside(true) end
        lastDuty=duty
        if (duty~="active" or not app.option("allowSharing","taxi")) and app.recruiting then app.allowOutside(false) end
        outside(duty=="active" and (app.recruiting and "파티 밖 호출 받기 끄기" or "파티 밖 호출 받기") or nil,flip,app.recruiting and yellow or gray)
        if duty=="off" and d.trip and d.trip.provider then d:cancel() end
        stats()
    end
    local function evaluate(r)
        if record~=r then choice=nil end
        record=r
        show("rating",r.provider and "이용자 평가" or "기사 평가",summary(r),
            r.sent and "평가가 반영됐어요." or r.pending and "상대방의 수신 확인을 기다리고 있어요." or "완료한 거래에 한 번만 평가할 수 있어요.")
        if r.sent or r.pending then
            picker(r.sent or r.pending)
            if r.sent then hint:SetText(r.sent.."점으로 평가했어요.") end
        else
            hint:SetText("별을 눌러 평점을 선택하세요.")
            picker(choice or 0,function(value)
                choice=value
                hint:SetText(value.."점 / 5점    ·    등록 전까지 바꿀 수 있어요.")
            end)
        end
        if not r.sent then
            rows[2](r.pending and (r.pending.."점 다시 전송") or "평점 등록",function()
                if not choice and not r.pending then hint:SetText("1점부터 5점 중 하나를 골라 주세요.")
                elseif not d:rate(r,r.pending or choice) then hint:SetText("상대방이 같은 일반 파티에 있는지 확인하세요.") end
            end,yellow)
        end
        rows[3](r.sent and "닫기" or "건너뛰기",function()
            if r.provider then c.operator() else c.home() end
        end)
    end
    function app.ledger(first)
        first=first or 1
        local s=d:stats()
        show("ledger","수익 및 지출 내역","총수익 "..s.driver.gold.."골드  ·  총지출 "..s.rider.gold.."골드",
            #s.records>0 and "최근 200건까지 보관해요. 거래를 눌러 평가하세요." or "아직 기록된 거래가 없어요.")
        for i=first,math.min(first+3,#s.records) do
            local r=s.records[i]
            rows[i-first+1]((r.provider and "수입   " or "지출   ")..summary(r),function() evaluate(r) end)
        end
        if first>1 then rows[5]("이전",function() app.ledger(first-4) end) end
        if first+4<=#s.records then rows[6]("다음",function() app.ledger(first+4) end) end
    end
    function app.recent()
        local cities,byName={},{}
        for _,r in ipairs(d:stats().records) do
            if not r.provider and not byName[r.city] then
                cities[#cities+1]=r.city
                byName[r.city]=r.kind
            end
        end
        if #cities==0 then return c.notice("이용내역","아직 완료한 소환이 없어요.") end
        c.browse("최근 이용",cities,function(city)
            if byName[city]=="P" then c.selectPortal(city) else c.selectCity(city) end
        end)
    end
    local function waitingText(t)
        return (t.position and "대기 순번 "..t.position.."번  ·  " or "").."응답 대기 "..math.max(0,math.ceil(t.expires-GetTime())).."초"
    end
    local function current()
        local t=d.trip
        if not t then return app.calls() end
        toast()
        if t.phase=="joining" or (t.external and t.phase=="accepting") then
            local text=t.provider and "이용자의 파티 참가를 기다리고 있어요." or "와우 초대창에서 기사 이름을 확인하고 수락하세요."
            show("current","일반 파티 초대",summary(t),t.error or text)
            if t.provider then rows[1]("파티 다시 초대",function() d:invite() end,yellow) end
            rows[2]("호출 취소",function() if d.trip==t then d:cancel() end end)
            return
        end
        if t.phase~="matched" then
            show("current",t.provider and "수락 확인 중" or "기사 응답 대기",summary(t),waitingText(t))
            rows[1]("호출 취소",function() if d.trip==t then d:cancel() end end)
            return
        end
        local rule=t.kind=="P" and "선불 거래 후 차원문 이동" or "소환 도착 후 후불 거래"
        local status=t.mine and "상대방의 완료 확인을 기다리고 있어요." or
            t.theirs and "상대방이 완료했어요. 실제 거래를 확인하세요." or "실제 이동과 거래가 끝나면 완료를 눌러 주세요."
        show("current","매칭 완료",summary(t),rule.."\n"..status)
        if not t.mine then rows[1]("거래 완료",function() if d.trip==t then d:confirm() end end,yellow) end
        rows[2]("거래 취소",function() if d.trip==t then d:cancel() end end)
    end
    function app.calls()
        toast()
        if d.trip then return current() end
        local t=d.queue[1]
        if not t then
            show("queue","콜 리스트","받은 소환 요청이 없어요.","출근 후 일반 파티에 기사 정보를 공유하세요.")
            rows[1]("돌아가기",c.back)
            return
        end
        show("queue","콜 리스트   "..#d.queue.."명",summary(t),"접수 순서대로 한 명씩 진행해요.")
        rows[1](t.external and "수락 및 파티 초대" or "호출 수락",function() d:reply(t,true) end,yellow)
        rows[2]("호출 거절",function() d:reply(t,false) end)
        for i=2,#d.queue do
            local item=d.queue[i]
            rows[i+1](i.."번 대기  ·  "..item.peer.."  /  "..fare(item))
        end
    end
    function app.inbox()
        if d.trip or #d.queue>0 then return app.calls() end
        app.ledger()
    end
    local function choose(candidates,auto)
        local a=candidates[1]
        local text=auto and (a.portal and "같은 지역에서 가까운 기사부터 요청해요." or "대기 인원과 요금이 적은 순서로 요청해요.") or "선택한 기사 한 명에게만 요청해요."
        if auto then
            local max=a.fee
            for _,v in ipairs(candidates) do max=math.max(max,v.fee) end
            text=text.."\n거절·시간 초과 시 다음 기사에게 요청 · 최대 "..max.."골드"
        end
        show("confirm",auto and "자동 호출" or "직접 호출",summary(a),text)
        rows[1]("기사 호출",function()
            if d.trip then return current() end
            if not d:start(candidates) and visible() and page=="confirm" then
                hint:SetText("기사 정보가 바뀌었거나 받은 요청이 있어요.")
            end
        end,yellow)
        rows[2]("호출 취소",function() app.chooseDriver(a.city,a.portal) end)
    end
    local function lookupDriver()
        show("lookup","기사 이름 조회","파티를 맺기 전 기사의 이름을 입력하세요.\n캐릭터명 또는 캐릭터명-서버","기사가 출근하고 파티 밖 호출 받기를 켜야 해요.")
        field:Show()
        lookup:Show()
        lookup:SetFocus()
        local function submit()
            lookup:ClearFocus()
            hint:SetText(app.lookup(lookup:GetText()))
        end
        lookup:SetScript("OnEnterPressed",submit)
        rows[3]("기사 조회",submit,yellow)
        rows[4]("목록으로",function() app.chooseDriver(unpack(selection)) end)
    end
    local lastList
    local function signature(list)
        local parts={}
        for i,a in ipairs(list) do parts[i]=a.peer.."|"..a.fee.."|"..a.wait end
        return table.concat(parts,";")
    end
    function app.chooseDriver(city,portal)
        if not IsInGroup then return end
        if d.trip or #d.queue>0 then return app.calls() end
        selection={city,portal}
        local list=(app.option("drivers","taxi") or not IsInGroup()) and d:offers(city,portal) or {}
        lastList=signature(list)
        show("drivers","기사 선택",city.."  ·  "..(portal and "차원문 선불" or "소환 후불"),
            "이용 가능한 기사 "..#list.."명")
        if #list>0 then rows[1]("자동 호출",function() choose(list,true) end,yellow) end
        local scores={}
        for _,r in ipairs(d:stats().records) do
            if not r.provider and r.sent and not scores[r.peer] then scores[r.peer]=r.sent end
        end
        for i,a in ipairs(list) do
            if i>4 then break end
            local prior=scores[a.peer] and ("   ·   내 평가 "..scores[a.peer].."점") or ""
            rows[i+1](a.peer.."\n"..fare(a).."   ·   대기 "..a.wait.."명"..prior,function() choose({a},false) end,nil,scores[a.peer])
        end
        if IsInGroup and not IsInGroup() then rows[6]("캐릭터명으로 기사 찾기",lookupDriver)
        else rows[6]("새로고침",function() app.chooseDriver(city,portal) end) end
    end
    local messages={cancelled="호출 또는 거래가 취소됐어요.",left="상대방이 파티를 떠났어요.",
        declined="기사가 호출을 거절했어요.",timeout="응답 시간이 지났어요.",unavailable="이용 가능한 기사가 없어요."}
    function app.onDispatch(event,t)
        stats()
        if event=="lookup" and visible() and page=="lookup" then
            if t and selection and t.city==selection[1] and t.portal==selection[2] then
                for _,a in ipairs(d:offers(unpack(selection))) do
                    if a.peer==t.peer then choose({a},false); return end
                end
                hint:SetText("같은 지역에서 만날 수 있는지 확인하세요.")
            else hint:SetText("목적지와 서비스가 다르거나 기사가 대기 중이 아니에요.") end
        elseif event=="lookupTimeout" and visible() and page=="lookup" then
            hint:SetText("응답이 없어요. 이름과 기사 출근 상태를 확인하세요.")
        elseif event=="inviteError" then
            if visible() then hint:SetText(t) else print("[와카오 T] "..t) end
        elseif event=="incoming" then
            if not (visible() and page=="queue") then notify("새 호출   ·   "..t.peer,app.calls) end
        elseif event=="queue" then
            if visible() and page=="queue" and not d.trip then app.calls() end
        elseif event=="waiting" or event=="accepting" or event=="joining" or event=="matched" or event=="confirmed" then
            if visible() and (page=="current" or page=="confirm" or page=="queue") then current()
            elseif event=="matched" or event=="confirmed" or event=="joining" then notify("와카오 T   ·   거래 확인",current) end
        elseif event=="complete" then
            if visible() and page=="current" then evaluate(t)
            else notify("거래 완료   ·   평점 등록",function() evaluate(t) end) end
        elseif event=="ratingSent" or event=="ratingAck" then
            if visible() and page=="rating" and t==record then evaluate(t) end
        elseif event=="sendError" then
            hint:SetText("전송하지 못했어요. 파티 상태를 확인하세요.")
        elseif messages[event] then
            if visible() and (page=="current" or page=="confirm") then
                show("end","호출 종료",messages[event])
                if selection and not (t and t.provider) then
                    rows[1]("기사 목록",function() app.chooseDriver(unpack(selection)) end,yellow)
                else rows[1]("콜 리스트",app.calls,yellow) end
                rows[2]("돌아가기",c.back)
            else print("[와카오 T] "..messages[event]) end
        end
    end
    function app.rideBack()
        if not visible() then return false end
        if page=="current" and d.trip then notify("진행 중인 호출 보기",current) end
        if page~="confirm" and page~="lookup" then return false end
        app.chooseDriver(unpack(selection))
        return true
    end
    local elapsed=0
    panel:SetScript("OnUpdate",function(_,dt)
        elapsed=elapsed+dt
        if elapsed<.5 then return end
        elapsed=0
        if page=="drivers" and selection and (not IsInGroup() or app.option("drivers","taxi")) then
            local list=d:offers(unpack(selection))
            if lastList~=signature(list) then app.chooseDriver(unpack(selection))
            elseif #list==0 and app.discoveryStatus then hint:SetText(app.discoveryStatus) end
        end
        local t=d.trip
        if page=="current" and t and t.phase=="waiting" then hint:SetText(waitingText(t)) end
        if page=="current" and t and t.phase=="joining" then
            local text=t.provider and "파티 참가 대기" or "와우 초대창에서 기사 이름을 확인하고 수락하세요."
            hint:SetText((t.error or text).."  "..math.max(0,math.ceil(t.expires-GetTime())).."초")
        end
    end)
    anchor:SetScript("OnUpdate",function()
        if timeoutAt and GetTime()>=timeoutAt then toast() end
    end)
end
