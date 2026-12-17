-- Original HIST-07 Office acquires one protected LiDAR view, then filters
-- calibrated viaduct measurements in that view. Not a persistence boundary
-- or a player entry point: the server must supply its inspected snapshot.
GSA = GSA or {}
local Office = {}
GSA.viaduct_recorded_office = Office
local Polar = assert(GSA.tunnel_slice)
local Replay = assert(GSA.viaduct_lidar_slice)
local Prepared = assert(GSA.viaduct_prepared_office)
local invalid = 'invalid_viaduct_recorded_office_view'

local function valid_id(id)
    return type(id) == 'string' and id ~= ''
end

local function id_set(ids)
    if not Polar.valid_return_array(ids,0,math.huge) then return nil end
    local set = {}
    for _,id in ipairs(ids) do
        if not valid_id(id) or set[id] then return nil end
        set[id] = true
    end
    return set
end

function Office.review(view, controls, submissions)
    if type(view) ~= 'table' or view.contract ~= 'HIST-07'
            or not Polar.valid_return_array(view.artifacts,0,math.huge) then return nil,invalid end
    local protected = id_set(view.machine_protected_batch_ids)
    if not protected then return nil,invalid end

    -- Match the original lookup: intersect the active machine's receipts
    -- with protected, same-contract, non-empty LiDAR artifacts.
    local accepted, seen = {}, {}
    for _,artifact in ipairs(view.artifacts) do
        if type(artifact) ~= 'table' or not valid_id(artifact.id) or seen[artifact.id] then
            return nil,invalid
        end
        seen[artifact.id] = true
        if protected[artifact.id] and artifact.contract == view.contract and artifact.stage == 'protected'
                and artifact.lidar_slices ~= nil then
            if not Polar.valid_return_array(artifact.lidar_slices,0,math.huge) then return nil,invalid end
            if #artifact.lidar_slices > 0 then
                accepted[#accepted+1] = {id=artifact.id,slices=artifact.lidar_slices}
            end
        end
    end
    if #accepted == 0 then return {reviewed=false,batch_ids={}} end
    local replay = Replay.replay_already_protected_batches(accepted)
    if not replay then return nil,invalid end
    local checks = Prepared.review(replay,controls,submissions)
    if not checks then return nil,invalid end
    return {reviewed=true,batch_ids=replay.batch_ids,checks=checks}
end

-- The decoded view and bound form are detached snapshots from the server.
-- 'current' must bind the account, assignment, batch selection and form
-- revision until this report is returned. This does not protect batches,
-- persist evidence, settle delivery, or register a player command.
function Office.begin_protected(view, controls, submissions, current)
    if type(controls) ~= 'table' or type(submissions) ~= 'table' then return nil,invalid end
    local worker = assert(GSA.viaduct_ordered_points).new(view,current)
    if not worker then return nil,invalid end
    local review, closed = Prepared.accumulator(), false
    local assignment, revision = view.assignment_id, view.revision
    local function finish(phase, report)
        closed, worker, review = true, nil, nil
        return phase, report
    end
    return {
        step=function(limit)
            if closed then return 'closed' end
            local phase, data = worker.step(limit)
            if phase == 'progress' or phase == 'invalid_budget' then return phase end
            if phase == 'points' then
                for _,point in ipairs(data) do
                    if review.add(point) == nil then return finish('invalid') end
                end
                return 'progress'
            end
            if phase ~= 'complete' then return finish(phase) end
            if current(assignment,revision) ~= true then return finish('stale') end
            if #data.batch_ids == 0 then return finish('complete',{reviewed=false,batch_ids={}}) end
            local ok, checks = pcall(review.finish,data.batch_ids,controls,submissions)
            if not ok or not checks then return finish('invalid') end
            if current(assignment,revision) ~= true then return finish('stale') end
            return finish('complete',{reviewed=true,batch_ids=data.batch_ids,checks=checks})
        end
    }
end

-- Host-injected read-only handoff. The caller supplies a trusted protected
-- reader and detached inputs, plus a revision that binds the entire review.
-- Schedule must queue future ticks rather than recursively execute work.
function Office.start_protected(open_protected, assignment, revision, ids,
        controls, submissions, schedule, current, done)
    if type(done) ~= 'function' then return end
    if type(open_protected) ~= 'function' or type(schedule) ~= 'function'
            or type(current) ~= 'function' or type(controls) ~= 'table'
            or type(submissions) ~= 'table' then return done(false,invalid) end
    local engine=assert(GSA.viaduct_protected_view)
    local finished,queued,job=false,false,nil
    local function finish(ok,value)
        if finished then return end
        finished,job=true,nil
        return done(ok,value)
    end
    local wake
    wake=function()
        if queued or finished then return end
        queued=true
        schedule(function()
            queued=false
            if finished then return end
            local phase, report=job.step(GSA.viaduct_ordered_points.max_step)
            if phase=='progress' then return wake() end
            if phase~='complete' then return finish(false,phase) end
            if current(assignment,revision)~=true then return finish(false,'stale') end
            return finish(true,report)
        end)
    end
    engine.start(open_protected,assignment,revision,ids,schedule,current,function(ok,value)
        if finished or job then return end
        if not ok then return finish(false,value) end
        job=Office.begin_protected(value,controls,submissions,current)
        if not job then return finish(false,invalid) end
        return wake()
    end)
end
