-- Server-internal HIST-08 Office intake. The progression host supplies its
-- current protected LiDAR receipt catalog and a revision for that catalog.
-- Neither a client selection nor possession of a custody marker grants review.
local R={}
GSA.rain_office_read=R
local Protection,Intake,Slice=assert(GSA.rain_protection),assert(GSA.rain_recorded_intake),assert(GSA.tunnel_slice)

local function id(s)
    return type(s)=='string' and #s>0 and #s<=96 and not s:find('[^A-Za-z0-9_%-]')
end

local function catalog(a)
    local rows=a and a.protected_lidar_batches
    if not Slice.valid_return_array(rows,0,256) then return nil end
    local selected,seen={},{}
    for _,row in ipairs(rows) do
        if type(row)~='table' or not id(row.id) or seen[row.id]
                or type(row.registered_at_s)~='number' or not (row.registered_at_s>=0)
                or row.registered_at_s>=math.huge then return nil end
        selected[#selected+1]={id=row.id,registered_at_s=row.registered_at_s}
        seen[row.id]=row.registered_at_s
    end
    return selected,seen
end

-- Trusted snapshot only identifies the account, assignment and catalog revision.
-- Derive the input list from the active contract, not snapshot-supplied IDs.
local function start(player,bind_store,current_assignment,snapshot,schedule,done,full)
    if type(done)~='function' then return end
    if type(bind_store)~='function' or type(current_assignment)~='function'
            or type(schedule)~='function' or type(snapshot)~='table'
            or snapshot.owner==nil or not id(snapshot.assignment_id)
            or type(snapshot.revision)~='string' or snapshot.revision=='' then
        return done(false,'invalid_office_snapshot')
    end
    local owner,assignment,revision=snapshot.owner,snapshot.assignment_id,snapshot.revision
    local function active(p,a)
        if a~=owner then return nil end
        local current=current_assignment(p,a)
        if type(current)=='table' and current.office_revision==revision then return current end
    end
    local _,open,owns=Protection.bind(player,bind_store,active)
    if not open or not owns(assignment) then return done(false,'selection_changed') end
    local selected,seen=catalog(active(player,owner))
    if not selected then return done(false,'invalid_office_catalog') end
    local function still_selected()
        if not owns(assignment) then return false end
        local rows,now=catalog(active(player,owner))
        if not rows or #rows~=#selected then return false end
        for k,v in pairs(seen) do if now[k]~=v then return false end end
        return true
    end
    if #selected==0 then
        return done(false,'city.office.requires_lidar')
    end
    local function current(a)
        return a==assignment and owns(assignment)
    end
    local watched={}
    local function still_protected()
        if not still_selected() then return false end
        for _,check in ipairs(watched) do if check()~=true then return false end end
        return true
    end
    local function verified_open(a,batch,answer)
        if a~=assignment or seen[batch]==nil or not still_selected() then return answer(nil) end
        if not full then return open(a,batch,answer) end
        local replied=false
        return open(a,batch,function(stream)
            if replied then return end
            replied=true
            if type(stream)=='table' and type(stream.is_current)=='function' then
                watched[#watched+1]=stream.is_current
            end
            answer(stream)
        end)
    end
    local intake=full and Intake.start_full or Intake.start
    return intake(verified_open,assignment,selected,schedule,current,function(ok,result)
        if not ok then return done(false,result) end
        if full then
            if not still_protected() then return done(false,'selection_changed') end
            return done(true,result,still_protected)
        end
        if not still_selected() then return done(false,'selection_changed') end
        done(true,result)
    end)
end

function R.start(player,bind_store,current_assignment,snapshot,schedule,done)
    return start(player,bind_store,current_assignment,snapshot,schedule,done,false)
end

-- Consume one reviewed selection with the active contract's filter toggle.
-- The prepared prototype's report is a read-only result, not permission to
-- invoke a reward, delivery, or career transition.
function R.review(player,bind_store,current_assignment,snapshot,schedule,done)
    if type(done)~='function' then return end
    if type(current_assignment)~='function' then return done(false,'invalid_office_snapshot') end
    local recipe
    local function same_recipe(p,a)
        local current=current_assignment(p,a)
        if type(current)~='table' or type(current.filter_selected)~='boolean' then return nil end
        local value=current.filter_selected and 'filtered' or 'unfiltered'
        if recipe and value~=recipe then return nil end
        recipe=value
        return current
    end
    return R.start(player,bind_store,same_recipe,snapshot,schedule,function(ok,input)
        if not ok then return done(false,input) end
        -- No yielding or external call during the bounded prepared review.
        -- R.start checked all custody and the current active catalog before
        -- publishing this input. The host's filter is bound for every read.
        if not recipe then return done(false,'invalid_office_recipe') end
        local valid,report=pcall(GSA.rain_cumulative_office.review_prepared,
            input.points,#input.batch_ids,recipe)
        if not valid or not report then return done(false,'invalid_prepared_office_review') end
        done(true,{batch_ids=input.batch_ids,source_passes=input.source_passes,
            eligible_raw_returns=input.eligible_raw_returns,recipe=recipe,report=report})
    end)
end

-- Full-size review binds the same active selection and all individual
-- protected markers through intake, recipe and quality. No intermediate
-- report or raw cloud is returned to a caller, and no settlement is made.
function R.review_full(player,bind_store,current_assignment,snapshot,schedule,done)
    if type(done)~='function' then return end
    if type(current_assignment)~='function' then return done(false,'invalid_office_snapshot') end
    local recipe,revoked,finished=nil,false,false
    local function finish(ok,value)
        if finished then return end
        finished=true
        done(ok,value)
    end
    local function same_recipe(p,a)
        if revoked then return nil end
        local c=current_assignment(p,a)
        if type(c)~='table' or type(c.filter_selected)~='boolean' then revoked=true;return nil end
        local value=c.filter_selected and 'filtered' or 'unfiltered'
        if recipe and recipe~=value then revoked=true;return nil end
        recipe=value
        return c
    end
    return start(player,bind_store,same_recipe,snapshot,schedule,function(ok,input,current)
        if not ok then return finish(false,input) end
        if not recipe or not current() then return finish(false,'selection_changed') end
        GSA.rain_recipe_stream.start(input.points,recipe,schedule,current,function(ready,filtered)
            if not ready then return finish(false,filtered) end
            if not current() then return finish(false,'selection_changed') end
            GSA.rain_quality_stream.start(filtered.derived,schedule,current,function(complete,quality)
                if not complete then return finish(false,quality) end
                if not current() then return finish(false,'selection_changed') end
                local closeout=GSA.rain_office_closeout.review({
                    protected_batches=#input.batch_ids,eligible_raw_returns=input.eligible_raw_returns,
                    retained_after_recipe=#filtered.retained_ids,inside_pavement=#filtered.derived_ids,
                    cloud_pass=quality.cloud_pass,filter_selected=recipe=='filtered'})
                if not closeout then return finish(false,'invalid_full_office_review') end
                finish(true,{batch_ids=input.batch_ids,source_passes=input.source_passes,
                    eligible_raw_returns=input.eligible_raw_returns,recipe=recipe,
                    report={eligible_raw_returns=input.eligible_raw_returns,inside_pavement=#filtered.derived_ids,
                        retained_ids=filtered.retained_ids,derived_ids=filtered.derived_ids,
                        density=quality.density,panels=quality.panels,cloud_pass=quality.cloud_pass,closeout=closeout}})
            end)
        end)
    end,true)
end

-- Reuse the existing bounded native FIFO; waiting for disk does not spin.
function R.start_native(player,bind_store,current_assignment,snapshot,done)
    if type(done)~='function' then return end
    local closed,close=false,nil
    local function finish(ok,value)
        if closed then return end
        closed=true
        close()
        done(ok,value)
    end
    local schedule
    schedule,close=GSA.viaduct_office_read.native_schedule(function(reason) finish(false,reason) end)
    R.start(player,bind_store,current_assignment,snapshot,schedule,finish)
end

-- The server host can run a full review through the bounded FIFO; cancellation
-- never forwards a late report after the queue has been closed.
function R.review_full_native(player,bind_store,current_assignment,snapshot,done)
    if type(done)~='function' then return end
    local closed,close=false,nil
    local function finish(ok,value)
        if closed then return end
        closed=true
        if close then close() end
        done(ok,value)
    end
    local schedule
    schedule,close=GSA.viaduct_office_read.native_schedule(function(reason) finish(false,reason) end)
    if closed then if close then close() end;return end
    R.review_full(player,bind_store,current_assignment,snapshot,schedule,finish)
end
