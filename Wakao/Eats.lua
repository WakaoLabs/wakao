local addon,app=...
local media="Interface\\AddOns\\"..addon.."\\"
-- Neither discovery nor order messages use the legacy shared channel.
local routes={
    Alliance={prefix="WakaoEats3A",channel="WakaoEatsAlliance"},
    Horde={prefix="WakaoEats3H",channel="WakaoEatsHorde"},
}
local white,ink,muted,sky,light,accent={1,1,1},{.055,.08,.13},{.32,.38,.45},{0,.46,.73},{.94,.96,.98},{.87,.96,1}
local function trim(s) return (s or ""):match("^[ \t]*(.-)[ \t]*$") end
-- Byte classes such as %c can misclassify UTF-8 bytes under a Korean locale.
local function valid(s) return s and not s:find("[|%z\1-\31\127]") and trim(s)~="" end
local fullName=app.addressOf
local function canonical(name)
    if not valid(name) or #name>80 or name:find("%-%-") or name:match("^%-") or name:match("%-$") then return end
    return app.canonicalAddress(name)
end
local function zone()
    local name=GetRealZoneText()
    if not name or name=="" then name=GetZoneText() end
    if not app.localServiceAllowed(name) then return "" end
    return name
end
local function location()
    local name=GetMinimapZoneText and GetMinimapZoneText()
    if not name or name=="" then name=GetSubZoneText() end
    if not name or name=="" then name=zone() end
    return name~="" and name or "위치 확인 중"
end

function app.mountEats(phoneScreen,bars,place,box,label,hit,hideLauncher)
    app.registerSettings("eats","와팡이츠",{sound=true},{
        {"알림",{"sound","주문 알림음","새 주문을 받으면 소리로 알려요."}}})
    local screen=phoneScreen("WakaoEats")
    box(screen,-1,-26,284,576,white)
    bars(screen,false)
    -- Use the same client font as the phone, including text formerly baked into the artwork.
    local titleSize,heading,body,caption=16,14,13,12
    local function picture(p,x,y,w,h,l,t,r,b)
        local a=place(p:CreateTexture(nil,"ARTWORK"),x,y,w,h)
        a:SetTexture(media.."Eats")
        a:SetTexCoord((l-160)/704,(r-160)/704,(t-128)/1280,(b-128)/1280)
    end
    local function button(p,id,x,y,w,h,text,fn,bg,fg)
        local b=hit(p,x,y,w,h,fn,"WakaoEats"..id)
        box(b,0,0,w,h,bg or sky)
        b.caption=label(b,2,0,w-4,h,text,body,fg or white)
        return b
    end
    local function page(id,title)
        local p=place(CreateFrame("Frame","WakaoEats"..id,screen),0,0,282,526)
        p:Hide()
        if title then
            button(p,id.."Back",4,2,34,36,"<",function() app.back(false) end,white,ink)
            label(p,40,0,202,40,title,titleSize,ink)
            box(p,0,42,282,1,light)
        end
        return p
    end
    local function field(p,id,x,y,w,h,placeholder,limit)
        box(p,x,y,w,h,light)
        local e=place(CreateFrame("EditBox","WakaoEats"..id,p),x+8,y,w-16,h)
        e:SetAutoFocus(false)
        e:SetFont(STANDARD_TEXT_FONT,body,"")
        e:SetTextColor(unpack(ink))
        e:SetMaxLetters(limit+1)
        local hint=label(e,0,0,w-16,h,placeholder,body,muted,"LEFT")
        e:SetScript("OnTextChanged",function(self) hint:SetShown(self:GetText()=="") end)
        e:SetScript("OnEscapePressed",function(self) self:ClearFocus() end)
        e:SetScript("OnHide",function(self) self:ClearFocus() end)
        return e
    end
    local home=page("Home")
    local shop=page("Shop")
    local profile=page("Profile")
    local seller=false
    local other=page("Other","기타 배달 요청")
    local food=page("Food","마법사 물빵")
    local review=page("Review","요청 확인")
    local list=page("List","")
    local request=page("Request","주문 상세")
    local o,dir,pickup,pickupBtn,find
    local current,stack,db,icon
    local render={}
    local function show(p)
        if current==find and p~=find and o then o.searching=nil end
        if current then current:Hide() end
        current=p
        if render[p] then render[p]() end
        p:Show()
    end
    local function push(p)
        stack[#stack+1]=current
        show(p)
    end
    local function reset()
        stack={}
        show(home)
    end
    local function back(toLauncher)
        if not screen:IsShown() then return false end
        if toLauncher or #stack==0 then app.close() else show(table.remove(stack)) end
        return true
    end
    local region=label(home,25,0,140,33,"",heading,ink,"LEFT")
    picture(home,7,8,14,17,182,146,214,186)
    local search=field(home,"Search",8,37,221,36,"어떤 아이템을 찾으세요?",60)
    local item=field(other,"Item",12,84,258,39,"예) 티탄의 영약 2개",60)
    label(other,14,55,250,25,"주문 품목과 수량",body,ink,"LEFT")
    local fields={}
    local water,bread=0,0
    local counts={}
    local function setCount(i,v)
        v=math.min(200,math.max(0,v))
        if i==1 then water=v else bread=v end
        counts[i]:SetText(v.."개")
    end
    local recentFollow
    local function edit(a)
        if seller then return end
        if o.active then recentFollow(); return end
        fields[food]:SetText("")
        fields[other]:SetText("")
        if a.kind=="F" then
            pickup=a.pickup or false
            pickupBtn.caption:SetText(pickup and "받는 방법  ·  포장" or "받는 방법  ·  배달")
            setCount(1,a.water)
            setCount(2,a.bread)
            push(food)
        else
            item:SetText(a.title)
            push(other)
            if a.title=="" then item:SetFocus() end
        end
    end
    local function submitSearch()
        search:ClearFocus()
        edit({kind="O",title=trim(search:GetText())})
    end
    search:SetScript("OnEnterPressed",submitSearch)
    button(home,"Go",229,37,45,36,"입력",submitSearch)
    -- The banner is decorative. Use the player faction even when visiting another city.
    home.banner=place(home:CreateTexture(nil,"ARTWORK"),6,81,270,91)
    local function openFood(a,b) edit({kind="F",water=a,bread=b}) end
    local function openOther(s) edit({kind="O",title=s}) end
    local alchemy=page("Alchemy","영약·비약")
    for i,name in ipairs({"영약","비약"}) do
        button(alchemy,"Alchemy"..i,12,65+(i-1)*62,258,52,name,function()
            openOther(name)
            if current==other then item:SetFocus() end
        end,accent,sky)
    end
    picture(home,6,180,132,94,169,606,507,849)
    picture(home,144,180,132,94,519,606,855,849)
    hit(home,6,180,132,94,function() openFood(0,0) end,"WakaoEatsMage")
    hit(home,144,180,132,94,function() openOther("") end,"WakaoEatsOtherOrder")
    for i,v in ipairs({{"물",184,284},{"빵",312,438},{"영약·비약",463,556},{"음식",575,716}}) do
        local x=7+(i-1)*67
        local w=math.min(50,(v[3]-v[2])*.36)
        picture(home,x+(67-w)/2,283,w,40,v[2],863,v[3],974)
        label(home,x,325,67,19,v[1],caption,ink)
        hit(home,x,279,67,68,function()
            if seller then return end
            if i<=2 then openFood(i==1 and 1 or 0,i==2 and 1 or 0)
            elseif i==3 then push(alchemy)
            else openOther(v[1]); if current==other then item:SetFocus() end end
        end,"WakaoEatsQuick"..i)
    end
    box(home,8,352,266,1,light)
    local headline=label(home,12,358,256,26,"",heading,ink,"LEFT")
    local recent=button(home,"Recent",10,391,262,58,"",function() end,light,sky)
    recent.caption:SetWordWrap(true)

    local function refresh()
        local faction=app.rideFaction()
        home.banner:SetShown(faction~=nil)
        if home.bannerFaction~=faction then
            home.bannerFaction=faction
            home.banner:SetTexture(media..(faction=="Horde" and "EatsHorde" or "EatsAlliance"))
            home.banner:SetTexCoord(1/1024,1023/1024,1/512,511/512)
        end
        region:SetText(location())
    end
    render[home]=function()
        refresh()
        local a=db.history[1]
        headline:SetText(a and "최근 요청" or "간편 주문")
        recent.caption:SetText(a and (a.title.."\n다시 작성하기  >") or "필요한 물건을 직접 적어 보세요  >")
    end
    local toReview
    for i,p in ipairs({other,food}) do
        local y=i==1 and 147 or 188
        local id=i==1 and "Other" or "Food"
        label(p,14,y,252,22,"요청사항 (선택)",body,ink,"LEFT")
        local note=field(p,id.."Note",12,y+26,258,38,"예) 은행 앞에서 만나요",90)
        fields[p]=note
        note:SetScript("OnEnterPressed",function(self) self:ClearFocus() end)
        label(p,14,y+91,255,22,"거래 금액",body,ink,"LEFT")
        label(p,14,y+91,255,22,p==food and "판매자별 요금" or "상호 협의",body,sky,"RIGHT")
        label(p,14,y+126,252,44,"같은 지역의 판매자를 찾고\n거래 조건은 직접 협의해 주세요.",caption,muted,"LEFT")
        local errorText=label(p,10,414,262,36,"",caption,{.72,.15,.06})
        errorText:SetWordWrap(true)
        render[p]=function() errorText:SetText("") end
        button(p,id.."Next",12,463,258,46,"요청 확인하기",function() toReview(p,errorText) end)
    end
    item:SetScript("OnEnterPressed",function(self) self:ClearFocus(); fields[other]:SetFocus() end)
    for i,title in ipairs({"물","빵"}) do
        local y=56+(i-1)*55
        label(food,16,y,48,40,title,heading,ink,"LEFT")
        counts[i]=label(food,120,y,64,40,"0개",heading,ink)
        for j,delta in ipairs({-1,1,20}) do
            button(food,"Count"..i..j,({78,184,228})[j],y,39,39,({"-","+","+20"})[j],
                function() setCount(i,(i==1 and water or bread)+delta) end,accent,sky)
        end
    end
    local draft
    local summary=label(review,14,60,254,99,"",heading,ink,"LEFT")
    summary:SetWordWrap(true)
    local details=label(review,14,165,254,98,"",body,muted,"LEFT")
    details:SetWordWrap(true)
    label(review,14,270,254,62,"선택한 판매자에게 요청을 보내요.\n연결 후 귓속말로 대화할 수 있어요.",caption,muted,"LEFT")
    local result=label(review,10,336,262,38,"",caption,sky)
    local function save(rows,a)
        for i=#rows,1,-1 do
            if rows[i].kind==a.kind and rows[i].title==a.title then table.remove(rows,i) end
        end
        table.insert(rows,1,{kind=a.kind,title=a.title,water=a.water,bread=a.bread,pickup=a.pickup})
        rows[7]=nil
    end
    toReview=function(p,err)
        local title=trim(item:GetText())
        if p==food then
            if water+bread==0 then err:SetText("물이나 빵을 한 개 이상 선택해 주세요."); return end
            title=(water>0 and "물 "..water.."개" or "")..(water*bread>0 and " + " or "")..(bread>0 and "빵 "..bread.."개" or "")
        end
        local note=trim(fields[p]:GetText())
        if not valid(title) or note:find("[|%z\1-\31\127]") then err:SetText("품목을 입력하고 링크나 제어 문자는 지워 주세요."); return end
        if #title>60 or #note>90 then err:SetText("품목은 한글 20자, 요청사항은 30자 이내로 줄여 주세요."); return end
        draft={kind=p==food and "F" or "O",title=title,note=note}
        if p==food then draft.water,draft.bread,draft.pickup=water,bread,pickup end
        summary:SetText((p==food and "마법사 물빵" or "기타 배달").."\n\n"..title)
        details:SetText("요청사항\n"..(note~="" and note or "없음")..(p==food and (pickup and "\n\n포장 · 판매자별 요금" or "\n\n배달 · 판매자별 요금") or "\n\n거래 금액   상호 협의"))
        result:SetText("")
        push(review)
    end

    local chat=C_ChatInfo
    local side,prefix,leave,listed
    local function connected()
        return prefix~=nil and side==app.rideFaction()
    end
    local function inDirectory(peer)
        return peer and connected() and listed and listed(peer,canonical)
    end
    find=page("Find","주문할 상대 찾기")
    local progress=page("Progress","진행 중인 주문")
    local rating=page("Rating","거래 결과")
    local prices=page("Prices","물빵 가격 설정")
    local log=page("Log","")
    local logTitle=label(log,42,0,198,40,"거래 기록",titleSize,ink)
    local address=field(find,"Name",10,48,202,36,"판매자 캐릭터명 (선택)",60)
    local function status(p,y,h)
        local s=label(p,10,y,262,h,"",caption,muted)
        s:SetWordWrap(true)
        return s
    end
    local findStatus=status(find,89,53)
    local function choices(p,id,y,n,h)
        local rows={}
        for i=1,n do
            local b=button(p,id..i,10,y+(i-1)*(h+4),262,h,"",function(self)
                if self.run then self.run() end
            end,light,ink)
            b.caption:SetWordWrap(true)
            rows[i]=function(text,run)
                b.run=run
                b.caption:SetText(text or "")
                b:SetShown(text~=nil)
            end
        end
        return rows
    end
    local function money(v)
        if not v then return "상호 협의" end
        if v==0 then return "무료" end
        return v.."실버"
    end
    local function method(t)
        return t.kind=="F" and (t.pickup and "포장" or "배달") or "기타 배달"
    end
    local function describe(t)
        return (t.peer or "판매자 응답 대기").."\n"..t.title.."\n"..method(t).."  ·  "..money(t.price)
    end
    local function root(p)
        stack=seller and {home,shop} or {home}
        show(p)
    end
    local function tell(peer)
        if not peer then return end
        if ChatFrame_SendTell then ChatFrame_SendTell(peer)
        elseif ChatFrame_OpenChat then ChatFrame_OpenChat("/w "..peer.." ")
        else print("와팡이츠 · /w "..peer.." 로 연락하세요.") end
    end
    local lastResult,selected,choice,focusRecord
    local function resultPage(r)
        focusRecord,choice=r,nil
        if current==log then push(rating) else root(rating) end
    end
    local function follow()
        if o.active then root(progress)
        elseif lastResult then resultPage(lastResult) end
    end
    recentFollow=follow
    local switch=button(home,"ToSeller",166,2,108,29,"판매자 모드",function()
        if o.active or o.selling then return end
        seller=not seller
        render[home]()
    end,accent,sky)
    recent:SetScript("OnClick",function()
        if seller then push(shop)
        elseif o.active or (lastResult and not lastResult.seller) then follow()
        elseif db.history[1] then edit(db.history[1]) else openOther("") end
    end)
    local previousHome=render[home]
    render[home]=function()
        previousHome()
        switch.caption:SetText(o.active and "거래 진행 중" or o.selling and "판매 중" or seller and "구매자 모드" or "판매자 모드")
        if seller then
            headline:SetText("판매자 모드")
            recent.caption:SetText(o.active and "진행 중인 판매 확인  >" or o.selling and ("받은 주문 "..#o.inbox.."건  >") or "판매 관리  >")
        elseif o.active then
            headline:SetText("진행 중인 주문")
            recent.caption:SetText(o.active.title.."\n주문 확인하기  >")
        elseif lastResult and not lastResult.seller then
            headline:SetText(lastResult.done and "거래 완료" or "거래 취소")
            recent.caption:SetText(lastResult.title.."\n결과 확인하기  >")
        end
    end
    local function findSeller()
        local target=canonical(trim(address:GetText()))
        address:ClearFocus()
        if not target or target==fullName("player") then findStatus:SetText("다른 캐릭터의 이름을 입력해 주세요."); return end
        findStatus:SetText(inDirectory(target) and o:probe(target) and "판매자에게 판매 여부를 확인하고 있어요." or "이름과 접속 상태를 확인하거나 잠시 후 다시 시도해 주세요.")
    end
    address:SetScript("OnEnterPressed",findSeller)
    button(find,"Lookup",214,48,58,36,"조회",findSeller)
    local candidates={}
    local function order(rows)
        if not o:start(rows) then findStatus:SetText("조건이 바뀌었거나 전송할 수 없어요. 다시 조회해 주세요."); return end
        save(db.history,draft)
        search:SetText("")
        address:SetText("")
        lastResult=nil
        root(progress)
    end
    local offers=choices(find,"Offer",145,6,44)
    local groupOrder=button(find,"Send",10,443,262,43,"",function() order(candidates) end)
    local help=status(find,486,38)
    render[find]=function()
        local found={}
        for peer in pairs(o.offers) do
            local a,v=o:quote(peer)
            if a then found[#found+1]={peer=peer,price=v} end
        end
        table.sort(found,function(a,b)
            if a.price==b.price then return a.peer<b.peer end
            return (a.price or math.huge)<(b.price or math.huge)
        end)
        candidates={}
        for i,row in ipairs(offers) do
            local a=found[i]
            if a then
                candidates[i]=a
                row(a.peer.."\n"..method(draft).."  ·  "..money(a.price),function() order({a}) end)
            else row() end
        end
        groupOrder:SetShown(#candidates>0)
        groupOrder.caption:SetText(draft.kind=="F" and "자동 주문  ·  표시된 요금 순" or ("위 "..#candidates.."명에게 요청 보내기"))
        help:SetText(#candidates>0 and "한 명만 선택하려면 이름을 누르세요." or "같은 지역의 이용자에게 요청할 수 있어요.")
        findStatus:SetText(#found>0 and draft.title.."\n요청사항도 선택한 판매자에게 전달돼요." or "같은 지역의 우리 진영 판매자를 찾고 있어요.\n목록이 비면 캐릭터명으로 조회해 보세요.")
    end
    pickup=false
    pickupBtn=button(food,"Pickup",12,363,258,40,"받는 방법  ·  배달",function(self)
        pickup=not pickup
        self.caption:SetText(pickup and "받는 방법  ·  포장" or "받는 방법  ·  배달")
    end,accent,sky)
    button(review,"SearchSellers",12,460,258,46,"주문할 상대 찾기",function()
        if o.active then follow(); return end
        if not connected() then result:SetText("주문 통신을 사용할 수 없어요."); return end
        if zone()=="" then result:SetText("현재 지역에서는 주문할 수 없어요."); return end
        draft.pickup=draft.kind=="F" and pickup or false
        o:search(draft)
        push(find)
    end)
    local priceFields={}
    local priceNotice=status(prices,307,64)
    for i,k in ipairs({"water","bread","delivery"}) do
        local y=75+(i-1)*70
        label(prices,12,y,140,40,({"물 1개","빵 1개","배달비 (주문당)"})[i],body,ink,"LEFT")
        local e=field(prices,"Price"..i,156,y,77,40,"0",4)
        e:SetNumeric(true)
        e:SetScript("OnEnterPressed",function(self) self:ClearFocus() end)
        priceFields[k]=e
        label(prices,236,y,38,40,"실버",caption,muted)
    end
    local setup=button(list,"Setup",10,202,262,44,"물빵 가격 설정",function()
        for k,e in pairs(priceFields) do e:SetText(tostring(db.prices[k])) end
        priceNotice:SetText("0은 무료예요. 포장 주문에는\n배달비가 붙지 않아요.")
        push(prices)
    end,accent,sky)
    button(prices,"SavePrices",10,448,262,46,"저장",function()
        local values={}
        for k,e in pairs(priceFields) do
            local n=tonumber(e:GetText())
            if not n or n<0 or n%1~=0 or n>9999 then priceNotice:SetText("각 금액은 0~9999 실버로 입력하세요."); return end
            values[k]=n
        end
        if o.active or #o.inbox>0 then priceNotice:SetText("진행 중인 거래와 요청을 먼저 처리해 주세요."); return end
        values.negotiable=false
        db.prices=values
        back(false)
    end)
    button(prices,"Negotiate",10,390,262,44,"가격 협의로 변경",function()
        if o.active or #o.inbox>0 then priceNotice:SetText("진행 중인 거래와 요청을 먼저 처리해 주세요."); return end
        db.prices.negotiable=true
        back(false)
    end,accent,sky)
    local requestInfo=status(request,60,245)
    local yes=button(request,"Accept",10,357,262,46,"",function() o:reply(selected,true); if o.active then follow() end end)
    local no=button(request,"Reject",10,414,262,46,"거절",function() o:reply(selected,false); back(false) end,light,ink)
    render[request]=function()
        local validRequest=false
        for _,a in ipairs(o.inbox) do if a==selected then validRequest=true end end
        yes:SetShown(validRequest)
        no:SetShown(validRequest)
        yes.caption:SetText(selected.kind=="F" and "주문 수락" or "전달 가능")
        requestInfo:SetText(validRequest and (describe(selected).."\n"..selected.zone.."\n\n"..selected.note) or "이미 마감된 요청이에요.")
    end
    local stages={}
    for i,title in ipairs({"응답 대기","매칭 완료","거래 확인"}) do
        local x=10+(i-1)*89
        stages[i]={text=label(progress,x,50,84,24,title,caption,ink),bar=box(progress,x,77,84,3,light)}
    end
    local progressInfo=status(progress,82,106)
    local emptyTitle=label(progress,8,163,266,34,"진행 중인 주문이 없어요",titleSize,ink)
    local emptyHelp=status(progress,202,56)
    local toHome=button(progress,"OrderHome",30,286,222,44,"홈으로 가기",reset)
    local actions=choices(progress,"Action",190,6,38)
    local progressNote=status(progress,280,152)
    local askCancel=false
    progress:SetScript("OnHide",function() askCancel=false end)
    local cancel=button(progress,"Cancel",10,449,262,46,"거래 취소",function()
        local t=o.active
        if not t then return end
        if askCancel==t then askCancel=false; o:cancel()
        else askCancel=t; render[progress]() end
    end,light,ink)
    render[progress]=function()
        for _,row in ipairs(actions) do row() end
        local t=o.active
        emptyHelp:SetText(seller and "수락한 주문이 여기에 표시돼요." or "요청한 주문의 매칭 상태를 확인할 수 있어요.")
        emptyTitle:SetShown(not t)
        emptyHelp:SetShown(not t)
        toHome:SetShown(not t)
        progressInfo:SetShown(t~=nil)
        progressNote:SetShown(t~=nil)
        cancel:SetShown(t~=nil and not t.cancelRequested)
        local step=t and t.state=="linked" and ((t.mine or t.theirs) and 3 or 2) or 1
        for i,stage in ipairs(stages) do
            stage.text:SetShown(t~=nil)
            stage.bar:SetShown(t~=nil)
            stage.text:SetTextColor(unpack(i==step and sky or muted))
            stage.bar:SetColorTexture(unpack(i<=step and sky or light))
        end
        if not t then return end
        cancel.caption:SetText(askCancel==t and "한 번 더 눌러 취소 확정" or (t.state=="waiting" and "요청 취소" or "거래 취소"))
        progressNote:SetText(t.state=="linked" and (t.note or "") or "")
        local detail
        if t.state=="waiting" then
            local n,answered=0,0
            for peer,a in pairs(t.contacts) do
                if a.yes then answered=answered+1 end
                n=n+1
                local who=peer
                actions[n](peer..(a.yes and "  ·  선택하기" or "  ·  응답 대기"),a.yes and function() o:select(who) end or nil)
            end
            detail=answered>0 and ("응답 "..answered.."명 · 판매자를 선택해 주세요.") or (n.."명의 응답을 기다리고 있어요.")
            if t.kind=="F" then
                local who,a=next(t.contacts)
                if who then
                    actions[1](who.."  ·  "..money(a.price))
                    detail="판매자 수락을 기다리고 있어요."
                end
            end
        elseif t.state=="offered" then detail="주문자의 선택을 기다리고 있어요."
        elseif t.state=="selecting" then detail="판매자와 연결하고 있어요."
        else
            actions[1]("귓속말 보내기",function() tell(t.peer) end)
            if not t.mine then actions[2]("거래 완료",function() askCancel=false; o:confirm() end) end
            detail=t.cancelRequested and "취소 확인 대기 중" or t.mine and "상대방의 완료 확인을 기다리고 있어요." or
                t.theirs and "상대방이 완료했어요. 실제 거래를 확인하세요." or "귓속말로 약속하고 직접 거래해 주세요."
            detail=detail.."\n"..(t.zone or "")
        end
        local summary=describe(t)
        if t.state=="waiting" and t.kind=="F" then summary=t.title.."\n"..method(t) end
        progressInfo:SetText((t.seller and "판매" or "구매").."  ·  "..summary.."\n"..detail)
    end
    local score=app.starPicker(rating,202,"WakaoEatsScore")
    local ratingInfo=status(rating,58,126)
    local scoreHint=status(rating,251,57)
    local rateBtn=button(rating,"Rate",12,320,258,42,"평점 등록",function()
        local r=focusRecord
        if r.pending then o:retry(r)
        elseif choice then o:rate(r,choice) else scoreHint:SetText("별을 선택하세요.") end
    end)
    local finishBtn=button(rating,"Finish",12,385,258,44,"닫기",function()
        if lastResult==focusRecord then lastResult=nil end
        back(false)
    end,light,ink)
    render[rating]=function()
        local r=focusRecord
        ratingInfo:SetText((r.done and "거래 완료" or "거래 취소").."\n"..(r.peer or "").."\n"..r.title.."\n"..money(r.price))
        rateBtn:SetShown(r.done and not r.sent)
        finishBtn.caption:SetText(r.done and not r.pending and not r.sent and "건너뛰기" or "닫기")
        rateBtn.caption:SetText(r.pending and "평점 다시 전송" or "평점 등록")
        scoreHint:SetText("")
        score()
        if not r.done then return end
        if r.sent or r.pending then
            score(r.sent or r.pending)
            scoreHint:SetText(r.sent and "평가를 등록했어요." or "상대방의 수신 확인을 기다리고 있어요.")
        else
            scoreHint:SetText(r.seller and "주문자를 평가해 주세요." or "판매자를 평가해 주세요.")
            score(choice or 0,function(n) choice=n; scoreHint:SetText(n.."점 / 5점") end)
        end
    end
    local logRows=choices(log,"LogRow",57,6,60)
    local offset,logMode=0,"role"
    local prev=button(log,"Prev",10,458,125,40,"이전",function() offset=offset-6; render[log]() end,accent,sky)
    local nextPage=button(log,"Next",147,458,125,40,"다음",function() offset=offset+6; render[log]() end,accent,sky)
    local logEmpty=status(log,432,25)
    render[log]=function()
        local records={}
        logTitle:SetText(logMode=="buyer" and "구매 완료 내역" or logMode=="seller" and "판매 완료 내역" or "거래 기록")
        for _,r in ipairs(db.ledger) do
            local sales=logMode=="seller" or (logMode=="role" and seller)
            if (logMode=="role" or r.done) and (not not r.seller)==sales then
                records[#records+1]=r
            end
        end
        if offset>=#records then offset=0 end
        for i,row in ipairs(logRows) do
            local r=records[offset+i]
            if r then
                local value=r.done and "완료" or "취소"
                row((r.seller and "판매" or "주문").." · "..value.."    "..(r.peer or "").."\n"..r.title,function() resultPage(r) end)
            else row() end
        end
        prev:SetShown(offset>0)
        nextPage:SetShown(#records>offset+6)
        logEmpty:SetText(#records==0 and "거래 기록이 없어요." or "")
    end
    local function openLog(mode) offset,logMode=0,mode; push(log) end
    local function viewLog() openLog("role") end
    local function change(event,t)
        if event=="incoming" and app.option("sound","eats") then PlaySoundFile(media.."EatsOrder.ogg","SFX") end
        if event=="result" then lastResult=t; askCancel=false end
        if not screen:IsShown() then return end
        if event=="result" and current==progress then resultPage(t)
        elseif event=="order" and current==request then root(progress)
        elseif render[current] and (current==profile or current==shop or current==request or current==progress or current==home or current==rating or current==find or current==log) then render[current]() end
    end
    local function me() return fullName("player") end
    local function send(peer,msg)
        if not connected() or #msg>250 then return false end
        local ok,v=pcall(chat.SendAddonMessage,prefix,msg,"WHISPER",peer)
        local success=Enum and Enum.SendAddonMessageResult and Enum.SendAddonMessageResult.Success or 0
        return ok and v~=false and (type(v)~="number" or v==success)
    end
    local net=CreateFrame("Frame","WakaoEatsNet")
    net:RegisterEvent("CHAT_MSG_ADDON")
    net:SetScript("OnEvent",function(_,_,k,msg,ch,from)
        if not o or not connected() or k~=prefix or ch~="WHISPER" or type(msg)~="string" then return end
        local peer=canonical(from)
        if not peer then return end
        -- Initial discovery requires membership. Existing orders can finish
        -- after both parties leave discovery, including late ratings.
        if msg=="Q" or msg:sub(1,3)=="AD|" then
            if not inDirectory(peer) or zone()=="" then return end
        end
        o:receive(peer,msg)
    end)
    local elapsed=0
    net:SetScript("OnUpdate",function(_,dt)
        if not o then return end
        elapsed=elapsed+dt
        if elapsed<0.5 then return end
        elapsed=0
        if not connected() then
            if leave then leave() end
            if o.selling then o:setSelling(false) end
            o.searching=nil
            return
        end
        local searching=screen:IsShown() and current==find and o.searching~=nil
        if not searching then o.searching=nil end
        if dir then
            local available=(searching or o.selling) and zone()~=""
            dir(available and o.selling and not o.active,available and searching)
        end
        o:tick()
    end)
    local function init(id)
        side=app.rideFaction()
        local route=routes[side]
        if not route then return end
        if app.registerRoute(chat,route.prefix) then prefix=route.prefix end
        WakaoDB.eats=WakaoDB.eats or {characters={}}
        local chars=WakaoDB.eats.characters
        chars[id]=chars[id] or {favorites={},history={}}
        db=chars[id]
        o=app.newEatsOrders({now=GetServerTime,send=send,me=me,zone=zone,changed=change},db)
        if connected() and app.makeDirectory then
            dir,leave,listed=app.makeDirectory(function(name) return o:probe(canonical(name)) end,me,route.channel,{})
        end
    end
    net:RegisterEvent("PLAYER_LOGIN")
    local onMessage=net:GetScript("OnEvent")
    net:SetScript("OnEvent",function(self,event,...)
        if event=="PLAYER_LOGIN" then
            local id=UnitGUID("player") or me()
            if id and not o then init(id) end
        else onMessage(self,event,...) end
    end)
    local listTitle=label(list,42,0,198,40,"",titleSize,ink)
    local info=label(list,10,58,262,68,"",caption,muted)
    local rows,section={},nil
    local logBtn=button(list,"ViewLog",10,145,262,44,"거래 기록과 평가",viewLog)
    local priceSummary=status(list,253,60)
    render[list]=function()
        priceSummary:SetShown(seller and section=="profile")
        setup:SetShown(seller and section=="profile")
        logBtn:ClearAllPoints()
        place(logBtn,10,section=="profile" and 145 or 87,262,39)
        logBtn.caption:SetSize(258,39)
        listTitle:SetText(section=="history" and "요청 내역" or "판매자 정보")
        local data=db[section] or {}
        info:ClearAllPoints()
        place(info,10,section=="profile" and 58 or 44,262,section=="profile" and 68 or 40)
        if section=="profile" then
            local function grade(a)
                return a.votes>0 and string.format("%.1f점 (%d)",a.sum/a.votes,a.votes) or "평가 없음"
            end
            local p=db.prices
            priceSummary:SetText(p.negotiable and "금액은 귓속말로 협의하세요." or
                "물 "..money(p.water).." · 빵 "..money(p.bread).."\n배달비 "..money(p.delivery).." · 기타는 협의")
            local b=db.stats.seller
            info:SetText("판매 완료 "..b.count.."회 · "..grade(b))
        else
            info:SetText(#data==0 and "저장된 품목이 없어요." or "품목을 눌러 다시 작성해 보세요.\n최근 6개까지 보관해요.")
        end
        for i,row in ipairs(rows) do
            row.pick:SetShown(data[i]~=nil)
            row.remove:SetShown(data[i]~=nil)
            if data[i] then row.pick.caption:SetText(data[i].title) end
        end
    end
    for i=1,6 do
        local y=135+(i-1)*60
        local pick=button(list,"Pick"..i,10,y,209,54,"",function()
            edit(db[section][i])
        end,light,ink)
        pick.caption:SetWordWrap(true)
        local remove=button(list,"Delete"..i,220,y,52,54,"삭제",function()
            table.remove(db[section],i)
            render[list]()
        end,light,muted)
        rows[i]={pick=pick,remove=remove}
    end
    local function orderTotals(parent,titles)
        local totals={}
        for i,title in ipairs(titles) do
            local x=i==1 and 10 or 148
            if i==1 then
                picture(parent,x+10,207,102,55,169,674,507,849)
            else
                picture(parent,x+10,207,102,55,519,674,855,849)
            end
            label(parent,x,181,122,25,title,body,ink)
            totals[i]=label(parent,x,263,122,32,"0회",titleSize,ink)
        end
        return totals
    end
    local totals,stars,sprite=app.buildProfile(profile,"WAPANG EATS",
        {"구매 완료","판매 완료"},{"구매자 평점","판매자 평점"},orderTotals)
    render[profile]=function()
        local a,b=db.stats.buyer,db.stats.seller
        for i,role in ipairs({a,b}) do
            totals[i]:SetText(role.count.."회")
            local avg=role.votes>0 and role.sum/role.votes or 0
            stars[i]:SetText(role.votes>0 and string.format("%.1f점 (%d)",avg,role.votes) or "평가 없음")
            stars["bar"..i](avg)
        end
    end
    for i,role in ipairs({"buyer","seller"}) do
        local y=341+(i-1)*60
        sprite(14,y+18,22,22,5,237,62,62)
        label(profile,47,y,204,58,i==1 and "구매 완료 내역" or "판매 완료 내역",body,ink,"LEFT")
        sprite(258,y+21,9,16,225,237,30,62)
        if i==1 then box(profile,10,y+59,262,1,light) end
        local function details() openLog(role) end
        hit(profile,8,y,266,58,details,"WakaoEatsProfileRow"..i)
        hit(profile,10+(i-1)*138,181,122,112,details,"WakaoEatsTotal"..i)
    end
    label(shop,12,0,145,36,"판매자 모드",titleSize,ink,"LEFT")
    local buyer=button(shop,"ToBuyer",166,3,108,30,"구매자 모드 >",function()
        if o.active then follow(); return end
        if o.selling then return end
        seller=false
        reset()
    end,accent,sky)
    box(shop,10,46,262,104,light)
    local shopState=label(shop,20,51,242,29,"",heading,ink,"LEFT")
    local duty=button(shop,"Duty",20,91,242,44,"",function()
        if o.active then follow(); return end
        if not o.selling and (not connected() or zone()=="") then
            shopState:SetText("현재 판매를 시작할 수 없어요.")
            return
        end
        o:setSelling(not o.selling)
        render[shop]()
    end)
    local queue=label(shop,12,158,258,28,"",heading,ink,"LEFT")
    local requests=choices(shop,"Incoming",193,4,50)
    local hint=status(shop,240,84)
    button(shop,"ShopInfo",10,421,262,43,"판매 정보 · 물빵 가격 설정",function()
        section="profile"
        push(list)
    end,accent,sky)
    local shopLog=button(shop,"ShopLog",10,473,262,42,"판매 내역과 평가",viewLog,light,ink)
    render[shop]=function()
        local t=o.active
        shopLog.caption:SetText(lastResult and lastResult.seller and "최근 거래 결과 · 판매 내역과 평가" or "판매 내역과 평가")
        buyer:SetShown(not t and not o.selling)
        shopState:SetText(t and "판매 진행 중" or o.selling and "주문 접수 중" or "판매 대기")
        duty.caption:SetText(t and "진행 중인 판매 보기" or #o.inbox>0 and "남은 요청 거절 및 판매 종료" or o.selling and "판매 종료" or "판매 시작")
        queue:SetText(t and "현재 거래" or "받은 주문  "..#o.inbox.."건")
        hint:SetShown(#o.inbox==0)
        hint:SetText(t and t.title or o.selling and "새 주문을 기다리고 있어요.\n판매를 종료하면 구매자로 전환할 수 있어요."
            or "가격을 확인하고 판매를 시작하세요.\n같은 지역의 우리 진영 구매자에게 표시돼요.")
        for i,row in ipairs(requests) do
            local a=o.inbox[i]
            if a then row(a.title.."\n"..a.peer.."  ·  "..method(a),function()
                selected=a
                push(request)
            end) else row() end
        end
    end
    local function navigation(parent,prefix)
        box(parent,6,472,270,1,light)
        -- Each 70px slot owns both the icon and caption, centered at x=35.
        local dock={}
        for i,key in ipairs({"home","progress","history","profile"}) do
            local slot=hit(parent,1+70*(i-1),477,70,46,function()
                if key=="home" then reset()
                elseif key=="profile" then
                    if current~=profile then push(profile) end
                elseif seller and key=="history" then viewLog()
                elseif key=="progress" then push(progress)
                else section=key; push(list) end
            end,prefix..i)
            dock[i]=slot
            local color=((parent==home and i==1) or (parent==profile and i==4)) and sky or ink
            local center=({68,0,319,444})[i]
            if parent==profile and (i==1 or i==4) then
                local u=i==1 and 258 or 456
                local icon=place(slot:CreateTexture(nil,"ARTWORK"),25,4,20,20)
                icon:SetTexture(media.."Profile")
                icon:SetTexCoord((u-17)/512,(u+17)/512,327/512,361/512)
            elseif center>0 then
                -- Atlas source is 512 x 1024 with a 704 x 1280 logical crop.
                local u=160+center*704/512
                picture(slot,25,4,20,20,u-22,1325,u+22,1365)
            end
            slot.caption=label(slot,0,27,70,18,({"홈","진행 중","주문내역","내 정보"})[i],caption,color)
        end
        local function clockFace(size,color,layer)
            local disc=place(dock[2]:CreateTexture(nil,layer),35-size/2,14-size/2,size,size)
            disc:SetColorTexture(unpack(color))
            local mask=dock[2]:CreateMaskTexture()
            mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask","CLAMPTOBLACKADDITIVE","CLAMPTOBLACKADDITIVE")
            mask:SetAllPoints(disc)
            disc:AddMaskTexture(mask)
        end
        clockFace(18,ink,"BACKGROUND")
        clockFace(14,white,"ARTWORK")
        place(dock[2]:CreateTexture(nil,"OVERLAY"),34,8,2,7):SetColorTexture(unpack(ink))
        place(dock[2]:CreateTexture(nil,"OVERLAY"),34,13,6,2):SetColorTexture(unpack(ink))
    end
    navigation(home,"WakaoEatsNav")
    navigation(profile,"WakaoEatsProfileNav")
    local function open()
        local id=UnitGUID and UnitGUID("player") or fullName("player")
        if not id then return end
        if not o then init(id) end
        if not o or side~=app.rideFaction() then
            print("와팡이츠 · 진영을 확인한 후 다시 열어 주세요.")
            return
        end
        hideLauncher()
        icon:Hide()
        screen:Show()
        seller=o.selling or (o.active and o.active.seller) or false
        reset()
        app.refresh()
    end
    icon=hit(WakaoPhone,114,381,76,97,open,"WakaoEatsIcon")
    icon:SetFrameLevel(WakaoPhone:GetFrameLevel()+1)
    local function hide()
        if o then o.searching=nil end
        icon:Hide()
        screen:Hide()
    end
    return {
        visible=function() return screen:IsShown() end,
        back=back,refresh=refresh,hide=hide,
        close=function() hide(); icon:Show() end,
    }
end
