-- One server-owned portfolio per career. The adapter persists one whole
-- encoded portfolio per transition. A settled record is the credit;
-- this module never issues a separate balance or story unlock write.
local D,R,C,J=GSA.drainage,GSA.drainage_receipt,GSA.optional_contract_clock,GSA.codec
local P={}
GSA.drainage_career=P
local MAX_SEQUENCE=1000000000
local MAX_STORED_BYTES=200000

local function career_id(s)
    return type(s)=='string' and #s>0 and #s<=96 and s:match('^[%w_%-]+$')~=nil
end

local function valid_sequence(n,limit,first)
    return type(n)=='number' and n%1==0 and n>=first and n<=limit
end

local function assignment_number(a)
    local v=type(a)=='table' and type(a.assignment_id)=='string' and tonumber(a.assignment_id:match('^job_(%d+)$'))
    return v and a.assignment_id=='job_'..tostring(v) and v or nil
end

function P.new(owner)
    if not career_id(owner) then return nil end
    return {schema=1,career_id=owner,sequence=0,settled={}}
end

local function already_settled(state,offer_id)
    for _,record in ipairs(state.settled) do
        if record.assignment.offer_id==offer_id then return true end
    end
    return false
end

function P.restore(bytes,owner,sha256)
    if not career_id(owner) then return nil end
    if bytes==nil or bytes==false then return P.new(owner) end
    if type(bytes)~='string' or #bytes>MAX_STORED_BYTES then return nil end
    local ok,state=pcall(J.decode,bytes)
    if not ok or type(state)~='table' or state.schema~=1 or state.career_id~=owner
        or not valid_sequence(state.sequence,MAX_SEQUENCE,0) or type(state.settled)~='table' then return nil end
    local credits=R.earned(owner,state.settled,sha256)
    if not credits then return nil end
    local seen={}
    for _,record in ipairs(state.settled) do
        local seq=assignment_number(record.assignment)
        if not valid_sequence(seq,state.sequence,1) or seen[seq] then return nil end
        seen[seq]=true
    end
    local active=state.active
    if active~=nil then
        if type(active)~='table' then return nil end
        local a=active.assignment
        local number=assignment_number(a)
        if not valid_sequence(number,state.sequence,1) or seen[number] or a.career_id~=owner
            or already_settled(state,a.offer_id) or not C.valid(a.clock) then return nil end
        local model=D.optional_offer(a.offer_id)
        if not model then return nil end
        local valid,decoded=pcall(D.restore,a.field,model.variant,model.id)
        if not valid then return nil end
        a.field=decoded
        if active.protection~=nil and not R.review(a,active.protection,sha256) then return nil end
    end
    return state,credits
end

function P.begin(state,offer_id,anchor,dimension,interior,minute_ms)
    if not state or state.active~=nil then return nil,'active_job' end
    local offer=D.optional_offer(offer_id)
    local clock=C.new(minute_ms)
    if not offer or not clock or state.sequence>=MAX_SEQUENCE then return nil,'invalid_offer_or_clock' end
    if already_settled(state,offer_id) then return nil,'already_settled' end
    local field=D.new(anchor,dimension,interior,offer.variant,offer_id)
    if not pcall(D.restore,field,offer.variant,offer_id) then return nil,'invalid_site' end
    state.sequence=state.sequence+1
    state.active={assignment={version=1,career_id=state.career_id,assignment_id='job_'..state.sequence,
        offer_id=offer_id,clock=clock,field=field}}
    return state.active.assignment
end

function P.sample(state,before_ms,after_ms)
    if not state or not state.active then return nil,'no_active_job' end
    local assignment=state.active.assignment
    local clock,reason=C.sample(assignment.clock,before_ms,after_ms)
    if not clock then return nil,reason end
    assignment.clock=clock
    return C.game_seconds(clock)
end

function P.protect(state,sha256)
    if not state or not state.active then return nil,'no_active_job' end
    local active=state.active
    local protection,reason=R.seal(active.assignment,sha256)
    if not protection then return nil,reason end
    if active.protection and active.protection.bytes==protection.bytes then return true,'already_protected' end
    active.protection=protection
    return true,'protected'
end

function P.review(state,sha256)
    if not state or not state.active then return nil,'no_active_job' end
    if not state.active.protection then return nil,'offload_first' end
    return R.review(state.active.assignment,state.active.protection,sha256)
end

function P.settle(state,sha256)
    if not state or not state.active then return nil,'no_active_job' end
    local active=state.active
    if already_settled(state,active.assignment.offer_id) then return nil,'already_settled' end
    if not active.protection then return nil,'offload_first' end
    local quote,why=R.quote(active.assignment,active.protection,sha256)
    if not quote then return nil,why end
    -- Freeze the assignment, including its final authoritative clock,
    -- independently of the next accepted route and mutable field tables.
    local record=J.decode(J.encode({assignment=active.assignment,protection=active.protection,receipt=quote}))
    state.settled[#state.settled+1]=record
    state.active=nil
    return J.decode(J.encode(quote))
end

function P.cancel(state)
    if not state or not state.active then return false end
    state.active=nil
    return true
end

function P.encode(state)
    if type(state)~='table' then return nil end
    local ok,bytes=pcall(J.encode,state)
    if ok and #bytes<=MAX_STORED_BYTES then return bytes end
end
