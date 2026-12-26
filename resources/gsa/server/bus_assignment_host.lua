-- Host-only accepted HIST-05 state and continuous calendar in ONE exact
-- account record. Only trusted server hosts call begin/advance.
-- This is the safe integration seam before native route/camera/QC wiring.
local M={}
GSA.bus_assignment_host=M
local J,C=GSA.codec,GSA.bus_assignment_clock
local KEY='gsa.story.hist05.assignment.v1'
local handles=setmetatable({},{__mode='k'})
local function key(v)return type(v)=='string' and #v>0 and #v<=48 and not not v:match('^[%w_-]+$') end
local function account(player)
    if not isElement(player) or getElementType(player)~='player' then return nil end
    local a=getPlayerAccount(player)
    return a and not isGuestAccount(a) and a or nil
end
local function read(owner)
    local raw=getAccountData(owner,KEY)
    if raw==nil or raw==false then return nil,raw,'missing' end
    if type(raw)~='string' then return nil,raw,'invalid_assignment' end
    local ok,r=pcall(J.decode,raw,true)
    if not ok or type(r)~='table' or r.schema~=1 or r.career~=getAccountName(owner)
        or not key(r.id) or r.contract~='HIST-05' or r.variant~='ordinary'
        or r.phase~='Aceito' or r.revision~=1 or not C.valid(r.clock) or J.encode(r)~=raw then
        return nil,raw,'invalid_assignment'
    end
    return r,raw
end
-- An existing active assignment occupies the original single-job slot.
-- Corrupt data must not silently clear that slot; an expired record stays
-- readable and is not overwritten by another Bus assignment.
function M.active_for_account(owner)
    if not owner or isGuestAccount(owner) then return nil end
    local r,_,why=read(owner)
    if not r then if why=='missing' then return false end;return nil end
    return not C.view(r.clock).expired
end
-- A player-facing read-only view of the last committed account clock.
-- Re-read the exact bytes and owner before publishing; never resume,
-- checkpoint, accept or re-anchor a calendar from this query.
function M.snapshot(player)
    local owner=account(player)
    local name=owner and getAccountName(owner)
    if not key(name) then return nil,'login_required' end
    local record,raw,why=read(owner)
    if account(player)~=owner or getAccountName(owner)~=name or getAccountData(owner,KEY)~=raw
        or account(player)~=owner or getAccountName(owner)~=name then return nil,'assignment_changed' end
    if not record then return nil,why=='missing' and 'no_active_assignment' or 'invalid_assignment' end
    local view=C.view(record.clock)
    return {source='last_committed_assignment_clock',calendar_s=view.calendar_s,due_s=view.due_s,
        expires_s=view.expires_s,status=view.status,lane_open=view.lane_open,expired=view.expired}
end
function M.bind(player)
    local owner=account(player)
    local name=owner and getAccountName(owner)
    if not key(name) then return nil,'login_required' end
    local expected,tick;local closed=false
    local function same()
        return not closed and account(player)==owner and getAccountName(owner)==name
    end
    local function witness(record)
        local clock=C.view(record.clock)
        return {id=record.id,contract='HIST-05',variant='ordinary',state_after_clock=record.phase,
            revision=record.revision,expired=clock.expired,calendar_s=clock.calendar_s,
            due_s=clock.due_s,expires_s=clock.expires_s,status=clock.status,lane_open=clock.lane_open}
    end
    local function commit(record,before,gate,valid)
        valid=valid or same
        local bytes=J.encode(record)
        if not valid() then return false end
        if gate then local ok,who=gate.validate();if not ok or who~=owner then return false end end
        if not valid() or getAccountData(owner,KEY)~=before or not valid() then return false end
        pcall(setAccountData,owner,KEY,bytes)
        return valid() and getAccountData(owner,KEY)==bytes and valid()
    end
    local function begin(id)
        if not same() or not key(id) then return nil,'invalid_assignment' end
        local existing,before,why=read(owner)
        if existing or why~='missing' then return nil,'assignment_exists' end
        local gate,reason=GSA.story.busAcceptanceGate(player)
        if not gate then return nil,reason end
        local h,m=getTime()
        local now=getTickCount()
        local calendar=C.new(h,m,getMinuteDuration())
        if not calendar or not C.sample(calendar,now,now) then return nil,'invalid_clock' end
        local record={schema=1,career=name,id=id,contract='HIST-05',variant='ordinary',
            phase='Aceito',revision=1,clock=calendar}
        if not commit(record,before,gate) then return nil,'unverified_assignment' end
        tick,expected=now,J.encode(record)
        return witness(record)
    end
    local function resume()
        if not same() or expected then return nil,'invalid_session' end
        local record,raw,why=read(owner)
        if not record or not same() then return nil,why or 'login_required' end
        local now=getTickCount()
        if not C.sample(record.clock,now,now) then return nil,'invalid_clock' end
        tick,expected=now,raw
        return witness(record)
    end
    local function advance_for(valid)
        if not valid() or not expected then return nil,'invalid_session' end
        local record,raw=read(owner)
        if not record or raw~=expected or not valid() then return nil,'assignment_changed' end
        local now=getTickCount()
        local clock,why=C.sample(record.clock,tick,now)
        if not clock then return nil,why end
        if clock.elapsed.real_online_ms==record.clock.elapsed.real_online_ms then return witness(record) end
        record.clock=clock
        if not commit(record,raw,nil,valid) then return nil,'unverified_assignment' end
        tick,expected=now,J.encode(record)
        return witness(record)
    end
    local function advance()return advance_for(same) end
    -- A trusted native logout/login event may provide the *previous*
    -- account even after getPlayerAccount changed. Flush exactly that
    -- anchored record once; never write the next account or restart time.
    local function finish(previous)
        if closed or previous~=owner or getAccountName(owner)~=name then return nil,'invalid_session' end
        local valid=function()return not closed and previous==owner and getAccountName(owner)==name end
        local result,why=advance_for(valid)
        closed=true
        return result,why
    end
    local function current(p,a)
        if p~=player or a~=owner or not same() or not expected then return nil end
        local record,raw=read(owner)
        if not record or raw~=expected or not same() then return nil end
        return witness(record)
    end
    -- Recovery may inspect the exact expired bytes this handle committed,
    -- including after its active calendar closes. An unrelated canonical
    -- record with the same ID is not evidence of that immutable anchor.
    local function expired_snapshot(p,a,id)
        if p~=player or a~=owner or account(player)~=owner or getAccountName(owner)~=name
            or not expected or not key(id) then return nil end
        local anchor=expected
        local record,raw=read(owner)
        if not record or record.id~=id or raw~=anchor or not C.view(record.clock).expired
            or account(player)~=owner or getAccountName(owner)~=name
            or getAccountData(owner,KEY)~=anchor or expected~=anchor
            or account(player)~=owner or getAccountName(owner)~=name then return nil end
        return witness(record)
    end
    local handle={begin=begin,resume=resume,advance=advance,current_assignment=current,finish=finish}
    handles[handle]={player=player,owner=owner,name=name,begin=begin,resume=resume,advance=advance,current_assignment=current,finish=finish,valid=same,invalidate=function()closed=true end,expired_snapshot=expired_snapshot}
    return handle
end
-- The field host may use only the already-running, authentic calendar
-- handle for the same account. It does not reanchor time when a vehicle
-- is entered or exited.
function M.bound_to(player,handle)
    local h=type(handle)=='table' and handles[handle]
    return not not (h and h.player==player and account(player)==h.owner and getAccountName(h.owner)==h.name
        and handle.begin==h.begin and handle.resume==h.resume and handle.advance==h.advance
        and handle.current_assignment==h.current_assignment and handle.finish==h.finish and h.valid())
end
-- A private field already bound to this authentic handle may still
-- verify its expired custody scope after the calendar host closes it.
-- This does not resume, checkpoint, accept or reopen an assignment.
function M.expired_loss_snapshot(player,owner,handle,id)
    local h=type(handle)=='table' and handles[handle]
    if not h or h.player~=player or h.owner~=owner or account(player)~=owner
        or getAccountName(owner)~=h.name or not key(id)
        or handle.current_assignment~=h.current_assignment then return nil end
    local snapshot=h.expired_snapshot(player,owner,id)
    if handle.current_assignment~=h.current_assignment then return nil end
    return snapshot
end
-- Native lifecycle handlers use registry-bound closures; never trust a
-- method replaced on the exposed table. Invalidate without charging a
-- gap if the server cannot establish an authoritative previous account.
function M.finish_bound(player,handle,previous)
    local h=type(handle)=='table' and handles[handle]
    if not h or h.player~=player or previous~=h.owner then return nil,'invalid_session' end
    return h.finish(previous)
end
function M.invalidate_bound(player,handle)
    local h=type(handle)=='table' and handles[handle]
    if not h or h.player~=player then return false end
    h.invalidate()
    return true
end
return M
