-- Prepared HIST-08 save/reload witness, not a career or custody writer.
-- Credits are counters in the detached rehearsal, never account balances.
local Office=GSA.rain_cumulative_office
local Slice=GSA.tunnel_slice
local R={}
GSA.rain_resume_rehearsal=R

local function clone_ids(ids)
    if not Slice.valid_return_array(ids,1,256) then return nil end
    local copy,seen={},{}
    for i,id in ipairs(ids) do
        if type(id)~='string' or #id==0 or #id>64 or seen[id] then return nil end
        copy[i]=id
        seen[id]=true
    end
    return copy
end

function R.start(initial)
    if type(initial)~='table' or initial.mission~='HIST-08' or initial.contract_state~='rework'
            or initial.rain~=true or initial.night~=true or type(initial.filter)~='boolean' then
        return nil,'invalid_prepared_rain_state'
    end
    local ids=clone_ids(initial.protected_batches)
    if not ids then return nil,'invalid_prepared_rain_state' end
    return {active='rework',completed=false,credits=0,filter=initial.filter,
        rain=true,night=true,protected_batches=ids}
end

local function detached(view)
    if type(view)~='table' or (view.active~='rework' and view.active~=nil)
            or view.rain~=true or view.night~=true or type(view.filter)~='boolean'
            or type(view.completed)~='boolean' or type(view.credits)~='number'
            or view.credits~=(view.completed and 1 or 0)
            or (view.active==nil)~=view.completed
            or (view.shown~=nil and view.shown~='filtered' and view.shown~='unfiltered') then return nil end
    local ids=clone_ids(view.protected_batches)
    if not ids then return nil end
    return {active=view.active,completed=view.completed,credits=view.credits,filter=view.filter,
        rain=view.rain,night=view.night,protected_batches=ids,shown=view.shown}
end

function R.step(view,action,raw)
    local next=detached(view)
    if not next then return nil,'invalid_prepared_rain_state' end
    if action=='toggle_filter' then
        if not next.active then return next,'city.office.no_contract' end
        next.filter=not next.filter
        -- The old report is display-only until the next Office review.
        return next,'filter_toggled'
    elseif action=='save_and_reload' then
        -- Only the active recipe is persisted. A report is regenerated;
        -- it is not part of the detached saved-state projection.
        next.filter=next.active~=nil and next.filter
        next.shown=nil
        return next,'restored'
    elseif action=='start_same_story' then
        if next.completed then return next,'city.story.completed' end
        return next,'city.hazards.active_job'
    elseif action=='review_and_deliver' then
        if not next.active then return next,'city.office.no_contract' end
        local recipe=next.filter and 'filtered' or 'unfiltered'
        local result,err=Office.review_prepared(raw,#next.protected_batches,recipe)
        if not result then return nil,err end
        next.shown=recipe
        if result.closeout.passed then
            next.active,next.completed,next.credits=nil,true,1
            return next,'settled'
        end
        return next,result.closeout.next
    end
    return nil,'invalid_prepared_rain_action'
end
