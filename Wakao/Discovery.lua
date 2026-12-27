-- The channel is a meeting point only. No chat text or addon payload is posted to it.
local _,app=...
local channel="WakaoTQueue"
function app.makeDirectory(query,selfName)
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
        app.discoveryStatus=nil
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
            app.discoveryStatus=now-started<5 and "기사 검색 채널 연결 중" or "채널 연결 불가 · 이름 조회 가능"
            return
        end
        if not search then app.discoveryStatus="기사 검색 대기 중"; return end
        if now>=nextScan then
            nextScan=now+2
            names=scan(id) or {}
            for name,at in pairs(checked) do if at<=now then checked[name]=nil end end
            app.discoveryStatus=#names>1 and "대기 중인 기사 조회 중" or "기사 대기 중 · 이름 조회 가능"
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
    return tick,stop
end
