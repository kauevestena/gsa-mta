-- Server account adapter for the original finale's independent marker.
-- No event registration and no release or advancement here.
local P={}
GSA.finale_campaign_protection=P
local Receipt=assert(GSA.finale_campaign_receipt)
local transfer={accepted=true,collecting=true,rework=true}

function P.bind(player,read_storage,current_assignment)
    if type(current_assignment)~='function' then return nil end
    local function account()
        if not isElement(player) or getElementType(player)~='player' then return nil end
        local a=getPlayerAccount(player)
        return a and not isGuestAccount(a) and a or nil
    end
    local owner=account()
    if not owner then return nil end
    local career=getAccountName(owner)
    local function owns(assignment)
        if account()~=owner or getAccountName(owner)~=career then return false end
        local a=current_assignment(player,owner)
        return type(a)=='table' and a.id==assignment and a.contract=='HIST-11'
            and a.area=='sao_datum_final_corridors' and a.product=='pavement_profile'
            and a.mode=='van' and transfer[a.state]==true and a.expired==false
    end
    return Receipt.bind(career,owns,read_storage,
        function(key) return getAccountData(owner,key) end,
        function(key,data) return setAccountData(owner,key,data) end,
        function(bytes) return hash('sha256',bytes) end)
end

-- Office-only server entry point. The caller supplies the active Office
-- revision and detached sealed identity; neither comes from a client event.
function P.open_office(player,open_stream,current_assignment,expected,revision,done)
    if type(open_stream)~='function' or type(current_assignment)~='function'
            or type(revision)~='string' or revision=='' then return done(nil,'invalid_selection') end
    local function account()
        if not isElement(player) or getElementType(player)~='player' then return nil end
        local a=getPlayerAccount(player)
        return a and not isGuestAccount(a) and a or nil
    end
    local owner=account()
    if not owner then return done(nil,'selection_changed') end
    local career=getAccountName(owner)
    local binding,key,raw=Receipt.protected_marker(expected,function(bytes) return hash('sha256',bytes) end)
    if not binding then return done(nil,key) end
    local assignment=binding.assignment_id
    local function current()
        if account()~=owner or getAccountName(owner)~=career then return false end
        local a=current_assignment(player,owner)
        return type(a)=='table' and a.id==assignment and a.contract=='HIST-11'
            and a.area=='sao_datum_final_corridors' and a.product=='pavement_profile'
            and a.mode=='van' and transfer[a.state]==true and a.expired==false
            and a.office_revision==revision and getAccountData(owner,key)==raw
    end
    if not current() then return done(nil,'selection_changed') end
    return open_stream(career,binding,current,function(stream,reason)
        if not current() then return done(nil,'selection_changed') end
        return done(stream,reason)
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
