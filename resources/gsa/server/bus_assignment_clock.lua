-- Trusted assignment host only. Separate account record for the local
-- continuous deadline clock; no command accepts a contract or changes time.
local M={}
GSA.bus_assignment_clock_host=M
local C,J=GSA.bus_assignment_clock,GSA.codec
local eligible={Aceito=true,Coletando=true,Retrabalho=true}
local function key(s)return type(s)=='string' and #s>0 and #s<=96 and not not s:match('^[%w_-]+$') end
local function account(player)
    if not isElement(player) or getElementType(player)~='player' then return nil end
    local a=getPlayerAccount(player)
    return a and not isGuestAccount(a) and a or nil
end
function M.bind(player,id,current_assignment)
    if not key(id) or type(current_assignment)~='function' then return nil end
    local owner=account(player)
    local career=owner and getAccountName(owner)
    if not key(career) then return nil end
    local digest=hash('sha256',id)
    if type(digest)~='string' or #digest~=64 or digest:find('[^0-9a-f]') then return nil end
    local storage='gsa.hist05.calendar.'..digest
    local function active()
        if account(player)~=owner or getAccountName(owner)~=career then return false end
        local ok,a=pcall(current_assignment,player,owner)
        return ok and type(a)=='table' and a.id==id and a.contract=='HIST-05'
            and eligible[a.state_after_clock]==true and account(player)==owner
    end
    local function read()
        local raw=getAccountData(owner,storage)
        if raw==nil or raw==false then return nil,raw end
        if type(raw)~='string' then return nil,raw end
        local ok,record=pcall(J.decode,raw,true)
        if not ok or type(record)~='table' or record.career~=career or record.assignment~=id
            or not C.valid(record.clock) or J.encode(record)~=raw then return nil,raw end
        return record,raw
    end
    local function commit(record,before)
        local bytes=J.encode(record)
        if not active() or getAccountData(owner,storage)~=before or not active() then return false end
        pcall(setAccountData,owner,storage,bytes)
        return active() and getAccountData(owner,storage)==bytes and active()
    end
    local tick,expected
    local function resume()
        if expected then return nil,'calendar_already_anchored' end
        if not active() then return nil,'invalid_assignment' end
        local record,raw=read()
        if not record or not active() then return nil,'unverified_calendar' end
        -- Reconnect/restart reanchors time without adding offline duration.
        tick,expected=getTickCount(),raw
        if not C.sample(record.clock,tick,tick) then tick,expected=nil,nil;return nil,'invalid_clock' end
        return C.view(record.clock)
    end
    local function seed()
        if not active() then return nil,'invalid_assignment' end
        local record,raw=read()
        if record or (raw~=nil and raw~=false) then return nil,'calendar_exists' end
        local h,m=getTime()
        local clock=C.new(h,m,getMinuteDuration())
        local now=getTickCount()
        if not clock or not C.sample(clock,now,now) then return nil,'invalid_clock' end
        record={career=career,assignment=id,clock=clock}
        if not commit(record,raw) then return nil,'unverified_calendar' end
        tick,expected=now,J.encode(record)
        return C.view(clock)
    end
    local function sample()
        if not active() then return nil,'invalid_assignment' end
        local record,raw=read()
        if not record or not expected or raw~=expected or not active() then return nil,'calendar_changed' end
        local now=getTickCount()
        local clock,why=C.sample(record.clock,tick,now)
        if not clock then return nil,why end
        if clock.elapsed.real_online_ms==record.clock.elapsed.real_online_ms then
            if not active() or getAccountData(owner,storage)~=raw or not active() then return nil,'calendar_changed' end
            return C.view(clock)
        end
        record.clock=clock
        if not commit(record,raw) then return nil,'unverified_calendar' end
        tick,expected=now,J.encode(record)
        return C.view(clock)
    end
    return {seed=seed,resume=resume,sample=sample}
end
return M
