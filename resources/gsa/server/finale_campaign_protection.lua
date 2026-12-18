-- Server account adapter for the original finale's independent marker.
-- No event registration and no release or advancement here.
local P={}
GSA.finale_campaign_protection=P
local Receipt=assert(GSA.finale_campaign_receipt)
local transfer={accepted=true,collecting=true,rework=true}

local function candidate_account(player)
    if not isElement(player) or getElementType(player)~='player' then return nil end
    local a=getPlayerAccount(player)
    return a and not isGuestAccount(a) and a or nil
end

local function active_finale(a,assignment)
    return type(a)=='table' and a.id==assignment and a.contract=='HIST-11'
        and a.area=='sao_datum_final_corridors' and a.product=='pavement_profile'
        and a.mode=='van' and transfer[a.state]==true and a.expired==false
end


function P.bind(player,read_storage,current_assignment)
    if type(current_assignment)~='function' then return nil end
    local owner=candidate_account(player)
    if not owner then return nil end
    local career=getAccountName(owner)
    local function owns(assignment)
        if candidate_account(player)~=owner or getAccountName(owner)~=career then return false end
        local a=current_assignment(player,owner)
        return active_finale(a,assignment)
    end
    return Receipt.bind(career,owns,read_storage,
        function(key) return getAccountData(owner,key) end,
        function(key,data) return setAccountData(owner,key,data) end,
        function(bytes) return hash('sha256',bytes) end)
end

-- Resolve one ordered SQLite candidate against protection held by this
-- account. The caller must still keep the whole Office snapshot current
-- and reply only after complete protected evidence is read.
function P.inspect_office_candidate(player,current_assignment,assignment,revision,candidate)
    if type(current_assignment)~='function' or type(revision)~='string' or revision==''
            or type(candidate)~='table' then return nil,'invalid_selection' end
    local owner=candidate_account(player)
    if not owner then return nil,'selection_changed' end
    local career=getAccountName(owner)
    local function current()
        if candidate_account(player)~=owner or getAccountName(owner)~=career then return false end
        local a=current_assignment(player,owner)
        return active_finale(a,assignment) and a.office_revision==revision
    end
    if not current() then return nil,'selection_changed' end
    local hit,why=Receipt.inspect_marker(assignment,candidate.batch,candidate.sha256,
        function(bytes) return hash('sha256',bytes) end,
        function(storage_key) return getAccountData(owner,storage_key) end)
    if not current() then return nil,'selection_changed' end
    return hit,why
end

-- Office-only server entry point. The caller supplies the active Office
-- revision and detached sealed identity; neither comes from a client event.
function P.open_office(player,open_stream,current_assignment,expected,revision,done)
    if type(open_stream)~='function' or type(current_assignment)~='function'
            or type(revision)~='string' or revision=='' then return done(nil,'invalid_selection') end
    local owner=candidate_account(player)
    if not owner then return done(nil,'selection_changed') end
    local career=getAccountName(owner)
    local binding,key,raw=Receipt.protected_marker(expected,function(bytes) return hash('sha256',bytes) end)
    if not binding then return done(nil,key) end
    local assignment=binding.assignment_id
    local function current()
        if candidate_account(player)~=owner or getAccountName(owner)~=career then return false end
        local a=current_assignment(player,owner)
        return active_finale(a,assignment)
            and a.office_revision==revision and getAccountData(owner,key)==raw
    end
    if not current() then return done(nil,'selection_changed') end
    return open_stream(career,binding,current,function(stream,reason)
        if not current() then return done(nil,'selection_changed') end
        return done(stream,reason,current)
    end)
end


-- Finish replay only against the same protected Office selection. The
-- caller supplies the usual bounded scheduler and runs QC separately.
function P.replay_office(player,open_stream,current_assignment,expected,revision,schedule,done)
    local function digest(bytes) return hash('sha256',bytes) end
    local binding,why=Receipt.protected_marker(expected,digest)
    if not binding then return done(nil,why) end
    return P.open_office(player,open_stream,current_assignment,binding,revision,function(stream,reason)
        if not stream then return done(nil,reason) end
        return GSA.finale_office_replay.start(stream,binding,digest,schedule,done)
    end)
end


-- Read-only witness for one explicitly selected, protected batch. This
-- does not certify the whole sector: the Office may have more protected
-- batches, and mission approval is not a responsibility of this adapter.
function P.review_office_batch(player,open_stream,current_assignment,expected,revision,schedule,done)
    if type(done)~='function' then return end
    if type(schedule)~='function' then return done(nil,'invalid_office_schedule') end
    local function digest(bytes) return hash('sha256',bytes) end
    local binding,why=Receipt.protected_marker(expected,digest)
    if not binding then return done(nil,why) end
    local opened,closed=false,false
    local function finish(value,reason)
        if closed then return end
        closed=true
        return done(value,reason)
    end
    return P.open_office(player,open_stream,current_assignment,binding,revision,function(stream,reason,current)
        if opened or closed then return end
        opened=true
        if not stream then return finish(nil,reason) end
        if type(stream)~='table' or type(stream.current)~='function' then return finish(nil,'invalid_office_stream') end
        local storage_current=stream.current
        local function selected() return current() and storage_current()==true end
        return GSA.finale_office_replay.start(
            {current=selected,read_next=stream.read_next},binding,digest,schedule,function(batch,error_name)
                if not batch then return finish(nil,error_name) end
                if not selected() then return finish(nil,'selection_changed') end
                local evaluation=GSA.finale_sector_office_preparation
                local worker,status=evaluation.begin_sector({batch},binding.sector,selected)
                if not worker then return finish(nil,status) end
                local function step()
                    if closed then return end
                    local state,report=worker.step(evaluation.max_step)
                    if state=='progress' then return schedule(step) end
                    if state~='complete' then return finish(nil,state) end
                    if not selected() then return finish(nil,'selection_changed') end
                    return finish({scope='protected_batch_only',batch_id=binding.id,review=report})
                end
                return schedule(step)
            end)
    end)
end

-- Read-only server host entry point. snapshot and its ordered manifest are
-- detached trusted inputs. The host must change office_revision with every
-- change to their completeness or custody. No client event can supply them.
function P.review_sector(player,open_stream,current_assignment,snapshot,schedule,done)
    if type(done)~='function' then return end
    if type(open_stream)~='function' or type(current_assignment)~='function'
            or type(snapshot)~='table' or type(snapshot.revision)~='string' or snapshot.revision=='' then
        return done(nil,'invalid_office_snapshot')
    end
    local owner=candidate_account(player)
    if not owner or owner~=snapshot.owner then return done(nil,'selection_changed') end
    local career=getAccountName(owner)
    local assignment,revision,sector=snapshot.assignment_id,snapshot.revision,snapshot.sector
    local function active()
        if candidate_account(player)~=owner or getAccountName(owner)~=career then return false end
        local a=current_assignment(player,owner)
        return active_finale(a,assignment) and a.office_revision==revision
    end
    local function open_verified(expected,current,reply)
        if not active() or not current() then return reply(nil,'selection_changed') end
        return P.open_office(player,open_stream,current_assignment,expected,revision,function(stream,why,marker_current)
            if not active() or not current() then return reply(nil,'selection_changed') end
            if stream==nil then return reply(nil,why) end
            if type(stream)~='table' or type(stream.current)~='function' then
                return reply(nil,'invalid_office_stream')
            end
            return reply({read_next=stream.read_next,current=function()
                return active() and current() and marker_current() and stream.current()==true
            end})
        end)
    end
    local function digest(bytes) return hash('sha256',bytes) end
    return GSA.finale_office_replay.review_manifest(snapshot.manifest,assignment,sector,revision,digest,
        schedule,active,open_verified,done)
end

function P.review_sector_native(player,open_stream,current_assignment,snapshot,done)
    if type(done)~='function' then return end
    local closed,close=false,nil
    local function finish(result,reason)
        if closed then return end
        closed=true
        close()
        return done(result,reason)
    end
    local schedule
    schedule,close=GSA.viaduct_office_read.native_schedule(function(reason) finish(nil,reason) end)
    return P.review_sector(player,open_stream,current_assignment,snapshot,schedule,finish)
end
