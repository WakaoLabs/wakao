local _,app=...
local navy,blue,gray,yellow,white={.04,.075,.16},{.1,.3,.87},{.93,.95,.99},{1,.84,.12},{1,1,1}
local paleRed={1,.88,.88}
local muted={.34,.39,.47}
local function move(widget,x,y,w,h)
    widget:ClearAllPoints()
    widget:SetPoint("TOPLEFT",x,-y)
    widget:SetSize(w,h)
end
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
    if b.text.SetNonSpaceWrap then b.text:SetNonSpaceWrap(true) end
    b:Hide()
    local bar,erase
    return function(text,fn,color,score,onDelete)
        if score and not bar then bar=app.starBar(b,181,17,14,2) end
        if bar then bar(score) end
        if onDelete and not erase then
            erase,b.remove=button(c,b,w-52,7,46,35,id.."Delete")
        end
        if erase then
            local notice=b.notice and b.notice:IsShown()
            erase(onDelete and "삭제" or nil,onDelete,notice and white or paleRed)
            if onDelete then
                move(b.remove,notice and w-46 or w-52,notice and 27 or 7,46,35)
                b.remove.text:SetTextColor(unpack(notice and {.71,.22,.24} or navy))
            end
        end
        b.text:SetSize(score and 170 or onDelete and w-60 or b:GetWidth()-8,b:GetHeight())
        b.run=fn
        b.text:SetText(text or "")
        b.bg:SetColorTexture(unpack(color or gray))
        b:SetShown(text~=nil)
    end,b
end
function app.mountRides(c)
    local d=app.dispatch
    local panel=c.place(CreateFrame("Frame","WakaoRidePanel",c.sheet),0,44,282,480)
    app.ridePanel=panel
    panel:Hide()
    local header=c.box(panel,8,6,266,78,navy)
    local info=c.label(panel,14,8,254,73,"",13,white)
    info:SetWordWrap(true)
    if info.SetNonSpaceWrap then info:SetNonSpaceWrap(true) end
    local hint=c.label(panel,10,88,262,44,"",11,blue)
    hint:SetWordWrap(true)
    local rows,buttons={},{}
    for i=1,6 do rows[i],buttons[i]=button(c,panel,8,136+55*(i-1),266,49,"WakaoDispatch"..i) end
    local receipt,inboxHeader
    local toast=button(c,UIParent,0,0,254,38,"WakaoRideAlert")
    local anchor=WakaoRideAlert
    anchor:ClearAllPoints()
    anchor:SetPoint("TOP",UIParent,"TOP",0,-95)
    anchor:SetFrameStrata("DIALOG")
    local page,record,choice,selection,timeoutAt
    local function visible()
        return c.phone:IsShown() and c.screen:IsShown() and c.sheet:IsShown() and panel:IsShown()
    end
    app.finding=function()
        return c.phone:IsShown() and c.screen:IsShown() and c.sheet:IsShown() and
            (app.isBooking() or (app.mapPanel:IsShown() and app.option("drivers","taxi"))
                or (panel:IsShown() and page=="drivers"))
    end
    local emptyInbox
    local function showEmptyInbox()
        if not emptyInbox then
            emptyInbox=c.place(CreateFrame("Frame","WakaoInboxEmpty",panel),0,0,282,480)
            emptyInbox.icon=c.place(emptyInbox:CreateTexture(nil,"ARTWORK"),109,176,64,64)
            emptyInbox.icon:SetTexture(c.media.."InboxBell")
            c.label(emptyInbox,0,243,282,20,"새로운 알림이 없습니다.",14,{88/255,100/255,119/255})
        end
        emptyInbox:Show()
    end
    local match
    local function matchStatus(t)
        if t.mine then return "상대방의 완료 확인을 기다리고 있어요." end
        if t.theirs then return "상대방이 완료했어요. 거래를 확인해 주세요." end
        if t.fee==0 then return "소환이 끝나면 거래 완료를 눌러 주세요." end
        if t.kind=="P" then
            return t.provider and "요금을 받은 뒤 차원문을 열어 주세요." or "차원문이 열리기 전에 먼저 결제해 주세요."
        end
        return t.provider and "이용자가 도착한 뒤 요금을 받으세요." or "목적지에 도착한 뒤 요금을 결제해 주세요."
    end
    local function showMatch(t)
        if not match then
            match=c.place(CreateFrame("Frame","WakaoRideMatch",panel),0,0,282,360)
            match.picture=c.place(match:CreateTexture(nil,"ARTWORK"),75,12,132,132)
            match.city=c.label(match,8,152,266,29,"",18,navy)
            match.service=c.label(match,8,182,266,23,"",14,blue)
            c.box(match,18,216,246,1,gray)
            match.role=c.label(match,18,222,54,36,"",13,muted,"LEFT")
            match.peer=c.label(match,72,222,192,36,"",14,navy,"RIGHT")
            match.peer:SetWordWrap(true)
            if match.peer.SetNonSpaceWrap then match.peer:SetNonSpaceWrap(true) end
            c.label(match,18,258,54,30,"요금",13,muted,"LEFT")
            match.fare=c.label(match,72,258,192,30,"",15,navy,"RIGHT")
            c.box(match,18,294,246,1,gray)
            match.status=c.label(match,8,299,266,39,"",12,navy)
            match.status:SetWordWrap(true)
            match.warning=c.label(match,8,338,266,20,"거래 완료 후에는 취소할 수 없어요.",11,muted)
        end
        c.showPlace(match.picture,t.city)
        match.city:SetText(t.city)
        match.service:SetText(t.fee==0 and "소환" or service(t))
        match.role:SetText(t.provider and "이용자" or "기사")
        match.peer:SetText(t.peer)
        match.fare:SetText(fare(t))
        match.status:SetText(matchStatus(t))
        match.warning:SetShown(not t.mine)
        match:Show()
    end
    local function show(kind,title,body,help)
        if kind~="rating" then record,choice=nil,nil end
        page=kind
        c.detail(title)
        panel:Show()
        -- The list and trip summaries provide their own heading on the white sheet.
        local standard=body~=nil
        header:SetShown(standard)
        info:SetShown(standard)
        hint:SetShown(standard)
        info:SetText(body or "")
        hint:SetText(help or "")
        if emptyInbox then emptyInbox:Hide() end
        if inboxHeader then inboxHeader:Hide() end
        if receipt then
            receipt:Hide()
            if receipt.picker then receipt.picker() end
        end
        local matched=kind=="current" and d.trip and d.trip.phase=="matched"
        if matched then showMatch(d.trip)
        elseif match then match:Hide() end
        -- Restore controls shared by the list, matching, ledger and review screens.
        local bottom=matched or kind=="endedNotice" or kind=="deleteRecord"
        for i,b in ipairs(buttons) do
            if b.notice then
                b.notice:Hide()
                move(b.text,4,0,258,49)
                b.text:SetJustifyH("CENTER")
                b.text:SetTextColor(unpack(navy))
            end
            local x,y,w,h=8,136+55*(i-1),266,49
            if kind=="inbox" then
                if i<=4 then y,h=54+90*(i-1),90
                else x,y,w,h=8+(i-5)*136,424,130,44 end
            elseif bottom and i<=2 then y=365+55*(i-1)
            elseif kind=="rating" and (i==2 or i==3) then y=365+55*(i-2) end
            move(b,x,y,w,h)
            b.bg:SetSize(w,h)
            rows[i]()
        end
    end
    local function showReceipt(kind,title,r,help)
        show(kind,title)
        if not receipt then
            receipt=c.place(CreateFrame("Frame","WakaoRideReceipt",panel),0,0,282,360)
            receipt.picture=c.place(receipt:CreateTexture(nil,"ARTWORK"),81,16,120,120)
            receipt.city=c.label(receipt,8,145,266,29,"",18,navy)
            receipt.service=c.label(receipt,8,176,266,24,"",13,blue)
            receipt.peer=c.label(receipt,12,202,258,39,"",14,navy)
            receipt.peer:SetWordWrap(true)
            if receipt.peer.SetNonSpaceWrap then receipt.peer:SetNonSpaceWrap(true) end
            c.box(receipt,18,247,246,1,gray)
            receipt.message=c.label(receipt,8,313,266,42,"",12,muted)
            receipt.message:SetWordWrap(true)
        end
        c.showPlace(receipt.picture,r.city)
        receipt.city:SetText(r.city)
        local role=r.provider and "이용자" or "기사"
        local line=r.kind=="P" and "차원문" or "소환"
        if r.fee then line=(r.fee==0 and line or service(r)).." · "..fare(r) end
        receipt.service:SetText(line)
        receipt.peer:SetText(r.ended and r.peer or role.."  ·  "..r.peer)
        if kind=="rating" then
            receipt.picker=receipt.picker or app.starPicker(receipt,260)
            move(receipt.message,8,313,266,42)
        else
            move(receipt.message,10,256,262,96)
        end
        receipt.message:SetText(help or "")
        receipt:Show()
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
    local lastDuty="off"
    local function stats()
        local state=d.trip and (d.trip.phase=="incoming" and "호출 도착" or "거래 중")
            or lastDuty=="off" and "출근 전" or lastDuty=="paused" and "일시정지"
            or app.recruiting and "호출 가능" or "공유 꺼짐"
        app.badge:SetText(state)
        app.callTitle:SetText(state)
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
    end
    function app.syncRide(duty)
        lastDuty=duty
        local receiving=duty=="active" and app.option("allowSharing","taxi")
        if receiving~=(app.recruiting or false) then app.setDriverSharing(receiving) end
        if duty=="off" and d.trip and d.trip.provider then d:cancel() end
        stats()
    end
    local inboxFirst,deleteBack,ratingBack,inboxTrip
    local function returnToInbox() app.inbox(inboxFirst) end
    local function evaluate(r,back)
        if r.ratingOnly then return app.inbox() end
        if record~=r then choice,ratingBack=nil,back end
        record=r
        showReceipt("rating",r.provider and "이용자 평가" or "기사 평가",r,
            r.pending and "상대방의 수신 확인을 기다리고 있어요.")
        local picker=receipt.picker
        local message=receipt.message
        if r.sent or r.pending then
            picker(r.sent or r.pending)
            if r.sent then message:SetText(r.sent.."점으로 평가했어요.") end
        else
            message:SetText("별을 눌러 평점을 선택하세요.")
            picker(choice or 0,function(value)
                choice=value
                message:SetText(value.."점 / 5점    ·    등록 전까지 바꿀 수 있어요.")
            end)
        end
        if not r.sent then
            rows[2](r.pending and (r.pending.."점 다시 전송") or "평점 등록",function()
                if not choice and not r.pending then message:SetText("1점부터 5점 중 하나를 골라 주세요.")
                elseif not d:rate(r,r.pending or choice) then message:SetText("상대방이 같은 일반 파티에 있는지 확인하세요.") end
            end,yellow)
        end
        rows[3](r.sent and "닫기" or "건너뛰기",function()
            if ratingBack then return ratingBack() end
            if r.provider then c.operator() else c.home() end
        end)
    end
    local function confirmDelete(r,back)
        deleteBack=back
        local help=(r.sent or r.pending) and "서로 주고받은 평점과 누적 금액은 유지돼요."
            or "삭제 후에는 이 거래를 평가할 수 없어요."
        showReceipt("deleteRecord","거래 내역 삭제",r,"알림과 수익 및 지출 내역에서 삭제할까요?\n"..help)
        rows[1]("취소",back)
        rows[2]("삭제 확인",function()
            d:deleteRecord(r)
            back()
        end,paleRed)
    end
    function app.ledger(first)
        local s=d:stats()
        local records=d:ledgerRecords()
        first=first or 1
        if first>#records then first=math.max(1,first-4) end
        local function back() app.ledger(first) end
        show("ledger","수익 및 지출 내역","총수익 "..s.driver.gold.."골드  ·  총지출 "..s.rider.gold.."골드",
            #records>0 and "최근 200건까지 보관해요. 거래를 눌러 평가하세요." or "아직 기록된 거래가 없어요.")
        for i=first,math.min(first+3,#records) do
            local r=records[i]
            local remove=r.provider==false and function() confirmDelete(r,back) end or nil
            rows[i-first+1]((r.provider and "수입   " or "지출   ")..summary(r),function() evaluate(r) end,nil,nil,remove)
        end
        if first>1 then rows[5]("이전",function() app.ledger(first-4) end) end
        if first+4<=#records then rows[6]("다음",function() app.ledger(first+4) end) end
    end
    function app.recent()
        local cities,byName={},{}
        for _,r in ipairs(d:ledgerRecords()) do
            if not r.provider and app.placeAllowed(r.city) and not byName[r.city] then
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
        return "응답 대기 "..math.max(0,math.ceil(t.expires-GetTime())).."초"
    end
    local function current()
        local t=d.trip
        if not t then return app.calls() end
        toast()
        if t.phase=="incoming" then
            show("current","새 호출",summary(t),waitingText(t))
            rows[1](t.external and "수락 및 파티 초대" or "호출 수락",function() d:reply(t,true) end,yellow)
            rows[2]("호출 거절",function() d:reply(t,false) end)
            return
        end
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
        show("current","매칭 완료")
        if not t.mine then
            rows[1]("거래 완료",function() if d.trip==t then d:confirm() end end,yellow)
            rows[2]("거래 취소",function() if d.trip==t then d:cancel() end end)
        end
    end
    function app.calls()
        toast()
        if d.trip then return current() end
        show("calls","호출 현황","현재 받은 호출이 없어요.","새 호출이 오면 여기에서 수락하거나 거절할 수 있어요.")
        rows[1]("돌아가기",c.back)
    end
    local liveTitles={incoming="호출 도착",waiting="기사 응답 대기",accepting="수락 확인 중",
        joining="파티 초대 대기",matched="매칭 완료"}
    local endTitles={cancelled="호출 취소",declined="호출 거절",timeout="응답 시간 초과",left="파티 이탈"}
    local function noticeTitle(r)
        if r==d.trip then
            if r.mine then return "상대방 완료 확인 대기" end
            if r.theirs then return "거래 완료 확인 요청" end
            return liveTitles[r.phase]
        end
        if r.ended then
            if r.ended=="cancelled" and r.matched then return "거래 취소" end
            return endTitles[r.ended] or "호출 종료"
        end
        local status=r.sent and "평점 등록 완료" or r.pending and "평점 전송 중" or "평점 등록"
        return "거래 완료 · "..status
    end
    local function showInboxHeader(count)
        if not inboxHeader then
            inboxHeader=c.place(CreateFrame("Frame","WakaoInboxHeader",panel),0,0,282,54)
            inboxHeader.icon=c.place(inboxHeader:CreateTexture(nil,"ARTWORK"),12,14,26,26)
            inboxHeader.icon:SetTexture(c.media.."InboxBell")
            c.label(inboxHeader,44,0,146,54,"최근 알림",15,navy,"LEFT")
            inboxHeader.count=c.label(inboxHeader,190,0,76,54,"",14,blue,"RIGHT")
            c.box(inboxHeader,12,53,258,1,gray)
        end
        inboxHeader.count:SetText(count.."건")
        inboxHeader:Show()
    end
    local function noticeRow(index,r,open,remove)
        local b=buttons[index]
        if not b.notice then
            local n=c.place(CreateFrame("Frame",nil,b),0,0,266,90)
            n.picture=c.place(n:CreateTexture(nil,"ARTWORK"),5,20,50,50)
            n.route=c.label(n,65,30,148,21,"",12,navy,"LEFT")
            n.peer=c.label(n,65,51,148,31,"",11,muted,"LEFT")
            n.peer:SetWordWrap(true)
            if n.peer.SetNonSpaceWrap then n.peer:SetNonSpaceWrap(true) end
            n.more=c.label(n,233,0,28,90,">",14,muted)
            c.box(n,5,89,256,1,gray)
            b.notice=n
        end
        local n=b.notice
        n:Show()
        rows[index](noticeTitle(r),open,white,nil,remove)
        local width=remove and 153 or 169
        move(b.text,65,7,width,23)
        b.text:SetJustifyH("LEFT")
        local actionable=r==d.trip or not (r.ended or r.sent or r.pending)
        b.text:SetTextColor(unpack(actionable and blue or navy))
        c.showPlace(n.picture,r.city)
        n.route:SetSize(width,21)
        n.route:SetText(r.city.." · "..(r.kind=="P" and "차원문" or "소환"))
        n.peer:SetSize(width,31)
        n.peer:SetText(r.peer)
        n.more:SetShown(not remove)
    end
    local function openNotice(r)
        if r==d.trip then
            inboxTrip=r
            return current()
        end
        if not r.ended then return evaluate(r,returnToInbox) end
        showReceipt("endedNotice","알림",r,noticeTitle(r).."\n완료되지 않은 거래는 수익과 지출에 포함되지 않아요.")
        rows[1]("알림 지우기",function()
            d:dismissNotice(r)
            returnToInbox()
        end)
        rows[2]("돌아가기",returnToInbox)
    end
    function app.inbox(first)
        local list=d:notifications()
        first=first or 1
        if first>#list then first=math.max(1,first-4) end
        inboxFirst,inboxTrip=first,nil
        show("inbox","알림")
        if #list==0 then return showEmptyInbox() end
        showInboxHeader(#list)
        for i=first,math.min(first+3,#list) do
            local r=list[i]
            local remove
            if r~=d.trip and not r.ended and r.provider==false then
                remove=function() confirmDelete(r,returnToInbox) end
            end
            noticeRow(i-first+1,r,function() openNotice(r) end,remove)
        end
        if first>1 then rows[5]("이전",function() app.inbox(first-4) end) end
        if first+4<=#list then rows[6]("다음",function() app.inbox(first+4) end) end
    end
    local fromMap
    local function choose(candidates,auto,mapCheck)
        fromMap=mapCheck
        local a=candidates[1]
        local text=auto and (a.portal and "같은 지역에서 가까운 기사부터 요청해요." or "요금이 낮은 기사부터 한 명씩 요청해요.") or "선택한 기사 한 명에게만 요청해요."
        if auto then
            local max=a.fee
            for _,v in ipairs(candidates) do max=math.max(max,v.fee) end
            text=text.."\n거절·시간 초과 시 다음 기사에게 요청 · 최대 "..max.."골드"
        end
        show("confirm",auto and "자동 호출" or "직접 호출",summary(a),text)
        rows[1]("기사 호출",function()
            if d.trip then return current() end
            if mapCheck and not mapCheck() then
                hint:SetText("기사 위치나 호출 상태가 바뀌었어요. 지도를 다시 확인해 주세요.")
                return
            end
            if not d:start(candidates) and visible() and page=="confirm" then
                hint:SetText("기사 정보가 바뀌었거나 받은 요청이 있어요.")
            end
        end,yellow)
        rows[2]("호출 취소",mapCheck and c.back or function() app.chooseDriver(a.city,a.portal) end)
    end
    function app.choosePin(a,check)
        if d.trip or not check() then return end
        selection={a.city,a.portal}
        choose({a},false,check)
    end
    local lastList
    local function signature(list)
        local parts={}
        for i,a in ipairs(list) do parts[i]=a.peer.."|"..a.fee end
        return table.concat(parts,";")
    end
    function app.chooseDriver(city,portal)
        if not app.placeAllowed(city) then return end
        if not IsInGroup then return end
        if d.trip then return current() end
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
            rows[i+1](a.peer.."\n"..fare(a)..prior,function() choose({a},false) end,nil,scores[a.peer])
        end
        if IsInGroup() then
            rows[6]("새로고침",function() app.chooseDriver(city,portal) end)
        end
    end
    local messages={cancelled="호출 또는 거래가 취소됐어요.",left="상대방이 파티를 떠났어요.",
        declined="기사가 다른 호출을 받았거나 거절했어요.",timeout="응답 시간이 지났어요.",unavailable="이용 가능한 기사가 없어요."}
    function app.onDispatch(event,t)
        stats()
        if event=="inviteError" then
            if visible() then hint:SetText(t) else print("[와카오 T] "..t) end
        elseif event=="incoming" then
            if visible() and page=="calls" then current()
            else notify("새 호출   ·   "..t.peer,app.calls) end
        elseif event=="released" then
            toast()
            if visible() and page=="current" then app.calls() end
        elseif event=="waiting" or event=="accepting" or event=="joining" or event=="matched" or event=="confirmed" then
            local viewing=visible() and (page=="current" or page=="confirm" or page=="calls")
            if viewing then current() end
            if event=="matched" then c.playMatchSound() end
            if event=="matched" and not t.provider then
                notify("매칭 완료   ·   "..t.peer,current)
            elseif not viewing and (event=="matched" or event=="confirmed" or event=="joining") then
                notify("거래 확인   ·   "..t.peer,current)
            end
        elseif event=="complete" then
            toast()
            if visible() and page=="current" then evaluate(t)
            else notify("거래 완료   ·   "..t.peer,function() evaluate(t) end) end
        elseif event=="ratingSent" or event=="ratingAck" then
            if visible() and page=="rating" and t==record then evaluate(t) end
        elseif event=="sendError" then
            local target=match and match:IsShown() and match.status or hint
            target:SetText("전송하지 못했어요. 파티 상태를 확인하세요.")
        elseif messages[event] then
            toast()
            if visible() and (page=="current" or page=="confirm") then
                show("end","호출 종료",messages[event])
                if selection and not (t and t.provider) then
                    rows[1]("기사 목록",function() app.chooseDriver(unpack(selection)) end,yellow)
                else rows[1]("호출 현황",app.calls,yellow) end
                rows[2]("돌아가기",c.back)
            else print("[와카오 T] "..messages[event]) end
        end
        if visible() and page=="inbox" then
            local review=event=="ratingSent" or event=="ratingAck" or event=="rated"
            app.inbox(review and inboxFirst or 1)
        end
    end
    function app.rideBack()
        if not visible() then return false end
        if page=="deleteRecord" then deleteBack(); return true end
        if page=="rating" and ratingBack then ratingBack(); return true end
        if page=="endedNotice" or (page=="current" and d.trip and d.trip==inboxTrip) then
            returnToInbox()
            return true
        end
        if page=="current" and d.trip then
            local label=d.trip.phase=="incoming" and "새 호출" or "진행 중인 호출"
            notify(label.."   ·   "..d.trip.peer,current)
        end
        if page~="confirm" or fromMap then return false end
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
        if page=="current" and t and (t.phase=="waiting" or t.phase=="incoming") then hint:SetText(waitingText(t)) end
        if page=="current" and t and t.phase=="joining" then
            local text=t.provider and "파티 참가 대기" or "와우 초대창에서 기사 이름을 확인하고 수락하세요."
            hint:SetText((t.error or text).."  "..math.max(0,math.ceil(t.expires-GetTime())).."초")
        end
    end)
    anchor:SetScript("OnUpdate",function()
        if timeoutAt and GetTime()>=timeoutAt then toast() end
    end)
end
