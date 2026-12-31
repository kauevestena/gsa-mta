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

-- Collect the whole ordered durable selection for a future trusted host,
-- rechecking the independent account marker for every candidate. The host
-- revision must cover account registration/custody changes; the separate
-- SQLite generation catches late durable registrations/publications.
function P.collect_office_snapshot(player,registrations,current_assignment,assignment,revision,sector,schedule,done)
    if type(done)~='function' then return end
    if type(registrations)~='table' or type(registrations.snapshot)~='function'
            or type(registrations.verify_revision)~='function' or type(current_assignment)~='function'
            or type(schedule)~='function' or type(assignment)~='string'
            or type(revision)~='string' or revision==''
            or not GSA.finale_sector_geometry.anchors(sector) then
        return done(nil,'invalid_office_snapshot')
    end
    local owner=candidate_account(player)
    if not owner then return done(nil,'selection_changed') end
    local career=getAccountName(owner)
    local closed,cursor,storage_revision=false,nil,nil
    local manifest,seen,total,candidates,sector_count={},{},0,0,0
    local function current()
        if closed or candidate_account(player)~=owner or getAccountName(owner)~=career then return false end
        local a=current_assignment(player,owner)
        return active_finale(a,assignment) and a.office_revision==revision
    end
    local function finish(result,why)
        if closed then return end
        closed=true
        return done(result,why)
    end
    local function valid_revision(value)
        return type(value)=='string' and #value>=1 and #value<=16
            and not value:find('[^0-9]') and (#value==1 or value:sub(1,1)~='0')
    end
    -- SQLite uses binary ASCII order for its tied registered batch IDs.
    local function binary_after(a,b)
        local limit=math.min(#a,#b)
        for i=1,limit do
            if a:byte(i)~=b:byte(i) then return a:byte(i)>b:byte(i) end
        end
        return #a>#b
    end
    local advance
    advance=function()
        if closed then return end
        if not current() then return finish(nil,'selection_changed') end
        local answered=false
        return registrations.snapshot(career,assignment,cursor,current,function(row,why)
            if closed or answered then return end
            answered=true
            if not current() then return finish(nil,'selection_changed') end
            if type(row)~='table' then return finish(nil,why or 'invalid_snapshot') end
            if not valid_revision(row.revision) then return finish(nil,'invalid_snapshot') end
            if storage_revision and storage_revision~=row.revision then return finish(nil,'selection_changed') end
            storage_revision=row.revision
            if row.complete==true then
                local verified=false
                return registrations.verify_revision(career,assignment,storage_revision,current,function(ok,reason)
                    if closed or verified then return end
                    verified=true
                    if not current() then return finish(nil,'selection_changed') end
                    if ok~=true then return finish(nil,reason or 'selection_changed') end
                    return finish({owner=owner,assignment_id=assignment,sector=sector,
                        revision=revision,storage_revision=storage_revision,manifest=manifest,sector_count=sector_count})
                end)
            end
            if type(row.batch)~='string' or #row.batch<1 or #row.batch>96 or seen[row.batch]
                    or not row.batch:match('^[%w_-]+$') or type(row.registered_at)~='number'
                    or not (row.registered_at>=0 and row.registered_at<math.huge) then
                return finish(nil,'invalid_snapshot')
            end
            if cursor and (row.registered_at<cursor.registered_at
                    or (row.registered_at==cursor.registered_at and not binary_after(row.batch,cursor.batch))) then
                return finish(nil,'invalid_snapshot')
            end
            candidates=candidates+1
            if candidates>160000 then return finish(nil,'selection_too_large') end
            seen[row.batch]=true
            local identity,error_name=P.inspect_office_candidate(player,current_assignment,assignment,revision,row)
            if identity==nil then return finish(nil,error_name) end
            if not current() then return finish(nil,'selection_changed') end
            if identity~=false then
                total=total+identity.return_count
                if total>160000 then return finish(nil,'selection_too_large') end
                manifest[#manifest+1]=identity
                if identity.sector==sector then sector_count=sector_count+1 end
            end
            cursor={batch=row.batch,registered_at=row.registered_at,revision=storage_revision}
            return schedule(advance)
        end)
    end
    return schedule(advance)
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

-- Future trusted host boundary: collection and replay are one private
-- selection. Recheck the storage revision after the slow replay before
-- returning a report; a new same-scope batch must never disappear.
function P.review_current_sector(player,registrations,open_stream,current_assignment,assignment,revision,sector,schedule,done)
    if type(done)~='function' then return end
    if type(registrations)~='table' or type(registrations.verify_revision)~='function'
            or type(open_stream)~='function' or type(current_assignment)~='function'
            or type(schedule)~='function' then return done(nil,'invalid_office_snapshot') end
    local owner=candidate_account(player)
    if not owner then return done(nil,'selection_changed') end
    local career=getAccountName(owner)
    local closed,ready,replayed=false,false,false
    local function current()
        if closed or candidate_account(player)~=owner or getAccountName(owner)~=career then return false end
        local a=current_assignment(player,owner)
        return active_finale(a,assignment) and a.office_revision==revision
    end
    local function finish(result,why)
        if closed then return end
        closed=true
        return done(result,why)
    end
    if not current() then return finish(nil,'selection_changed') end
    return P.collect_office_snapshot(player,registrations,current_assignment,assignment,revision,sector,schedule,
        function(snapshot,why)
            if closed or ready then return end
            ready=true
            if not current() then return finish(nil,'selection_changed') end
            if not snapshot then return finish(nil,why) end
            if snapshot.owner~=owner or snapshot.assignment_id~=assignment or snapshot.revision~=revision
                    or snapshot.sector~=sector then return finish(nil,'invalid_office_snapshot') end
            local expected=snapshot.sector_count
            if type(expected)~='number' or expected<0 or expected%1~=0 then
                return finish(nil,'invalid_office_snapshot')
            end
            return P.review_sector(player,open_stream,current_assignment,snapshot,schedule,function(report,reason)
                if closed or replayed then return end
                replayed=true
                if not current() then return finish(nil,'selection_changed') end
                if not report then return finish(nil,reason) end
                if type(report)~='table' or report.scope~='protected_sector_only' or report.assignment_id~=assignment
                        or report.revision~=revision or report.sector~=sector or report.batch_count~=expected then
                    return finish(nil,'invalid_office_report')
                end
                return registrations.verify_revision(career,assignment,snapshot.storage_revision,current,function(ok,err)
                    if closed then return end
                    if not current() then return finish(nil,'selection_changed') end
                    if ok~=true then return finish(nil,err or 'selection_changed') end
                    -- The private report carries the storage witness only after
                    -- final readback, never an unverified token supplied by replay.
                    -- A future multi-sector host must compare these exact values.
                    return finish({scope=report.scope,assignment_id=assignment,revision=revision,
                        sector=sector,batch_count=expected,review=report.review,
                        storage_revision=snapshot.storage_revision})
                end)
            end)
        end)
end

-- Private all-sector review. The authoritative future assignment host
-- must bump office_revision on every custody/selection change (including
-- protection markers). This layer independently rejects a different
-- SQLite storage generation between sectors or after the last worker.
-- A complete result contains four reports and their scientific limiting
-- rows and recollection guidance, not approval, format validity or payout.
function P.review_current_sectors(player,registrations,open_stream,current_assignment,assignment,revision,schedule,done)
    if type(done)~='function' then return end
    if type(registrations)~='table' or type(registrations.verify_revision)~='function'
            or type(open_stream)~='function' or type(current_assignment)~='function'
            or type(assignment)~='string' or assignment=='' or type(revision)~='string' or revision==''
            or type(schedule)~='function' then return done(nil,'invalid_office_snapshot') end
    local owner=candidate_account(player)
    if not owner then return done(nil,'selection_changed') end
    local career=getAccountName(owner)
    local sectors=GSA.finale_sector_geometry.sector_ids()
    local closed,index,storage_revision,reports=false,1,nil,{}
    local function current()
        if closed or candidate_account(player)~=owner or getAccountName(owner)~=career then return false end
        local a=current_assignment(player,owner)
        return active_finale(a,assignment) and a.office_revision==revision
    end
    local function finish(value,why)
        if closed then return end
        closed=true
        reports=nil
        return done(value,why)
    end
    local function valid_generation(value)
        return type(value)=='string' and #value>=1 and #value<=16
            and not value:find('[^0-9]') and (#value==1 or value:sub(1,1)~='0')
            and tonumber(value)<=9007199254740991
    end
    local in_flight,checking=false,false
    local advance
    advance=function()
        if closed or in_flight or checking then return end
        if not current() then return finish(nil,'selection_changed') end
        local sector=sectors[index]
        if sector==nil then
            checking=true
            return registrations.verify_revision(career,assignment,storage_revision,current,function(ok,why)
                if closed then return end
                if not current() then return finish(nil,'selection_changed') end
                if ok~=true then return finish(nil,why or 'selection_changed') end
                local metrics=GSA.finale_sector_review.protected_scientific_metrics(reports)
                local guidance=metrics and GSA.finale_sector_review.protected_scientific_guidance(reports)
                if not guidance then return finish(nil,'invalid_office_report') end
                return finish({scope='protected_sectors_only',assignment_id=assignment,
                    revision=revision,storage_revision=storage_revision,reports=reports,scientific_metrics=metrics,
                    scientific_guidance=guidance})
            end)
        end
        local answered=false
        in_flight=true
        return P.review_current_sector(player,registrations,open_stream,current_assignment,assignment,revision,sector,schedule,
            function(report,why)
                if closed or answered then return end
                answered,in_flight=true,false
                if not current() then return finish(nil,'selection_changed') end
                if report==nil then return finish(nil,why or 'invalid_office_report') end
                if type(report)~='table' or report.scope~='protected_sector_only' or report.assignment_id~=assignment
                        or report.revision~=revision or report.sector~=sector or not valid_generation(report.storage_revision)
                        or type(report.batch_count)~='number' or not (report.batch_count>=0 and report.batch_count<=160000)
                        or report.batch_count%1~=0 or type(report.review)~='table' or report.review.id~=sector then
                    return finish(nil,'invalid_office_report')
                end
                if storage_revision and storage_revision~=report.storage_revision then return finish(nil,'selection_changed') end
                storage_revision=report.storage_revision
                reports[index]={sector=sector,batch_count=report.batch_count,review=report.review}
                index=index+1
                return schedule(advance)
            end)
    end
    return schedule(advance)
end

-- Native server host for a trusted current assignment; never a client
-- event. Keep its private SQLite connection owned until the bounded
-- manifest and replay complete or the scheduler/selection fails.
local function review_native(player,current_assignment,assignment,revision,execute,done)
    if type(done)~='function' then return end
    if type(current_assignment)~='function' or type(assignment)~='string' or assignment==''
            or type(revision)~='string' or revision=='' then
        return done(nil,'invalid_office_snapshot')
    end
    local owner=candidate_account(player)
    if not owner then return done(nil,'selection_changed') end
    local career=getAccountName(owner)
    local closed,opened,connection,close_schedule=false,false,nil,nil
    local function current()
        if closed or candidate_account(player)~=owner or getAccountName(owner)~=career then return false end
        local a=current_assignment(player,owner)
        return active_finale(a,assignment) and a.office_revision==revision
    end
    local function close_db(db)
        if db~=nil and isElement(db) then destroyElement(db) end
    end
    local function finish(value,why)
        if closed then return end
        closed=true
        if close_schedule then close_schedule() end
        close_db(connection)
        connection=nil
        -- The handle has been released, but account/assignment may have
        -- changed during teardown. Recheck it before exposing the result.
        if candidate_account(player)~=owner or getAccountName(owner)~=career then
            return done(nil,'selection_changed')
        end
        local a=current_assignment(player,owner)
        if not active_finale(a,assignment) or a.office_revision~=revision then
            return done(nil,'selection_changed')
        end
        return done(value,why)
    end
    if not current() then return finish(nil,'selection_changed') end
    local schedule
    schedule,close_schedule=GSA.viaduct_office_read.native_schedule(function(why) finish(nil,why) end)
    return GSA.finale_chunk_staging.open(function(ok,_,db,__,___,open_stream,registrations)
        if closed or opened then
            if db~=connection then close_db(db) end
            return
        end
        opened=true
        connection=db
        if not current() then return finish(nil,'selection_changed') end
        if ok~=true or connection==nil or not isElement(connection) or type(open_stream)~='function'
                or type(registrations)~='table' then
            return finish(nil,'database')
        end
        return schedule(function()
            if not current() then return finish(nil,'selection_changed') end
            return execute(registrations,open_stream,schedule,finish)
        end)
    end)
end

function P.review_current_sector_native(player,current_assignment,assignment,revision,sector,done)
    if type(done)~='function' then return end
    if not GSA.finale_sector_geometry.anchors(sector) then return done(nil,'invalid_office_snapshot') end
    return review_native(player,current_assignment,assignment,revision,function(registrations,open_stream,schedule,finish)
        return P.review_current_sector(player,registrations,open_stream,current_assignment,
            assignment,revision,sector,schedule,finish)
    end,done)
end

-- The same private connection and scheduler now span all four guarded
-- sector workers and the final generation readback. The owner and host
-- revision are checked again after disposing both native handles.
function P.review_current_sectors_native(player,current_assignment,assignment,revision,done)
    return review_native(player,current_assignment,assignment,revision,function(registrations,open_stream,schedule,finish)
        return P.review_current_sectors(player,registrations,open_stream,current_assignment,
            assignment,revision,schedule,finish)
    end,done)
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
