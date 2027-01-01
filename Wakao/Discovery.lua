-- The channel is a meeting point only. No chat text or addon payload is posted to it.
local _,app=...
function app.makeDirectory(query,selfName,channel,status)
    assert(channel and channel~="","a dedicated discovery channel is required")
    status=status or app
    local owned,started,nextScan,nextProbe,cursor=false,nil,0,0,1
    local names,checked={},{}
    local roster=(C_ChatInfo and C_ChatInfo.GetChannelRosterInfo) or GetChannelRosterInfo
    local function number()
        if not GetChannelName then return end
        local ok,id,name=pcall(GetChannelName,channel)
        if ok and type(id)=="number" and id>0 and (not name or name:lower()==channel:lower()) then return id end
    end
    local function stop()
        if owned and LeaveChannelByName and number() then pcall(LeaveChannelByName,channel) end
        owned,started,nextScan,cursor=false,nil,0,1
        names,checked={},{}
        status.discoveryStatus=nil
    end
    local function scan(id)
        -- The roster uses the chat pane row, not the numbered chat channel.
        if not (GetNumDisplayChannels and GetChannelDisplayInfo and roster) then return end
        local ok,n=pcall(GetNumDisplayChannels)
        if not ok or type(n)~="number" then return end
        for row=1,n do
            local good,name,header,_,num,count=pcall(GetChannelDisplayInfo,row)
            if good and not header and type(name)=="string" and name:lower()==channel:lower()
                and num==id and type(count)=="number" then
                local seen={}
                for i=1,math.min(count,200) do
                    local valid,who=pcall(roster,row,i)
                    if valid and type(who)=="string" and who~="" then seen[#seen+1]=who end
                end
                return seen
            end
        end
    end
    local function tick(listen,search)
        local now=GetTime()
        if not listen and not search then
            if started then stop() end
            return
        end
        local id=number()
        if not started then
            started=now
            if not id and JoinTemporaryChannel and GetChannelName and LeaveChannelByName then
                owned=pcall(JoinTemporaryChannel,channel)
            end
        end
        if not id then
            status.discoveryStatus=now-started<5 and "기사 검색 채널 연결 중" or "검색 채널 연결 불가 · 일반 파티에서 이용하세요."
            return
        end
        if not search then status.discoveryStatus="기사 검색 대기 중"; return end
        if now>=nextScan then
            nextScan=now+2
            local members=scan(id)
            names=members or {}
            for name,at in pairs(checked) do if at<=now then checked[name]=nil end end
            status.discoveryStatus=members and "호출 가능한 기사를 찾고 있어요."
                or "기사 목록을 불러오지 못했어요. 다시 시도 중이에요."
        end
        if now<nextProbe or #names==0 then return end
        for _=1,#names do
            if cursor>#names then cursor=1 end
            local name=names[cursor]
            cursor=cursor+1
            if name~=selfName() and (checked[name] or 0)<=now then
                checked[name]=now+22
                if query(name) then nextProbe=now+1; break end
            end
        end
    end
    -- A whisper supplies a name, not a unit token. Only answer a new request
    -- from a player who is actually listed in our dedicated channel.
    local checkedAt,members
    local function listed(peer,canonical)
        local id=number()
        if not id then return false end
        -- Share one roster read for requests arriving in the same frame.
        local now=GetTime()
        if now~=checkedAt then
            checkedAt,members=now,{}
            for _,name in ipairs(scan(id) or {}) do
                local key=canonical(name)
                if key then members[key]=true end
            end
        end
        return members[peer]==true
    end
    return tick,stop,listed
end
