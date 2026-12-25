-- Replay the original Level 3 wagon's recorded navigation epochs. Unlike
-- a renderer, this consumes declared 100 Hz IMU samples and only permits
-- a 5 Hz GNSS/heading packet on its matching physical tick. It never reads
-- engine truth, synthesizes a missing measurement, or uses calendar time.
local C={}
GSA.bus_observation_clock=C
local B=GSA.bus_observed_nav
local imu_dt,gnss_ticks=.01,20

function C.new()
    return {next_tick=1, recorder=B.new()}
end

function C.step(session,tick,imu,packet)
    if type(session)~='table' or type(session.recorder)~='table' or type(tick)~='number'
        or tick<1 or tick>2147483647 or tick~=math.floor(tick)
        or tick~=session.next_tick then return nil,'missing_or_out_of_order_imu_tick' end
    if type(imu)~='table' then return nil,'missing_imu_sample' end
    local epoch=tick%gnss_ticks==0
    if packet~=nil and not epoch then return nil,'off_cadence_gnss_packet' end
    local row={time_s=tick*imu_dt,accel_body_mps2=imu.accel_body_mps2,
        gyro_body_rps=imu.gyro_body_rps}
    local status=epoch and 'missing_gnss_evidence' or 'imu_only'
    if packet~=nil then
        if type(packet)~='table' or type(packet.gnss)~='table'
            or type(packet.heading_observation)~='table' then return nil,'incomplete_gnss_packet' end
        row.gnss=packet.gnss
        row.heading_observation=packet.heading_observation
        if row.gnss.time_s~=row.time_s then return nil,'gnss_epoch_mismatch' end
        status=row.gnss.solution=='observed' and 'observed_gnss' or 'modeled_gnss_outage'
    end
    local ok,why=B.update(session.recorder,row)
    if not ok then return nil,why end
    session.next_tick=tick+1
    return status
end

function C.at_shutter(session,physical_time_s)
    return B.at_shutter(type(session)=='table' and session.recorder or nil,physical_time_s)
end

-- Offline reference observation only. Keep navigation quality from the
-- matching inertial epoch without implying a delivery acceptance test.
-- The physical input supplies rendered visibility, not the estimated pose.
function C.reference_sweep(session,physical,second_of_day,occluded,environment)
    if type(physical)~='table' then return nil,'physical_pose_required' end
    local estimate,why=C.at_shutter(session,physical.time_s)
    if not estimate then return nil,why end
    local observation
    observation,why=GSA.bus_reference_sweep.observe_at_calendar('car',physical,estimate,second_of_day,occluded,environment)
    if not observation then return nil,why end
    observation.navigation_quality={
        last_gnss_age_s=estimate.last_gnss_age_s,
        position_sigma_m=estimate.position_sigma_m,
    }
    return observation
end

-- Offline reference acquisition tied to a recorded navigation epoch.
-- Explicit prepared scheduler/resource states, simulated visibility and
-- quality only. Never create real photos, debit storage or settle a job.
function C.reference_attempt(session,platform,physical,second_of_day,scheduler_tick,resources,states,occluded,environment)
    if type(physical)~='table' then return nil,'invalid_reference_attempt' end
    -- The availability flag comes exclusively from the recorded inertial
    -- epoch. A supplied location/time or a clear-sky model cannot set it.
    local estimate=C.at_shutter(session,physical.time_s)
    return C._reference_attempt_from_estimate(platform,physical,estimate,second_of_day,scheduler_tick,
        resources,states,occluded,environment)
end

-- Trusted callers supply the detached estimate from the exact committed
-- inertial epoch. This still performs only a prepared reference attempt.
function C._reference_attempt_from_estimate(platform,physical,estimate,second_of_day,scheduler_tick,resources,states,occluded,environment)
    local Readiness,Outcomes=GSA.bus_capture_readiness,GSA.bus_sweep_outcomes
    if type(physical)~='table' or type(resources)~='table' then return nil,'invalid_reference_attempt' end
    local ready,why=Readiness.check({platform=platform,position_enu=physical.position_enu_m,
        second_of_day=second_of_day,observed_navigation=estimate~=nil,gimbalina_fled=resources.gimbalina_fled,
        remaining_autonomy_s=resources.remaining_autonomy_s,used_storage_units=resources.used_storage_units})
    if not ready then return nil,why end
    local plan
    plan,why=Outcomes.plan(scheduler_tick,states)
    if not plan then return nil,why end
    local attempted={}
    local eligible={}
    for _,id in ipairs(plan.eligible_face_ids) do eligible[id]=true end
    for id,state in pairs(states) do
        attempted[id]={sequence_exhausted=state.sequence_exhausted,pending_queue_count=state.pending_queue_count}
    end
    local result={source='original_reference_simulation',second_of_day=second_of_day,faces={},
        navigation_quality={last_gnss_age_s=estimate.last_gnss_age_s,position_sigma_m=estimate.position_sigma_m}}
    if #plan.eligible_face_ids>0 then
        if type(environment)~='table' then return nil,'missing_reference_quality_inputs' end
        local projected
        projected,why=GSA.bus_reference_sweep.observe_at_calendar(platform,physical,estimate,second_of_day,occluded,environment)
        if not projected then return nil,why end
        result.estimated_body_pose=projected.estimated_body_pose
        for _,face in ipairs(projected.faces) do
            local id=face.sensor_id:gsub('^camera%-360%-','')
            if eligible[id] then
                if type(face.technical_quality)~='table' or type(face.technical_quality.passed)~='boolean' then
                    return nil,'missing_reference_quality_inputs'
                end
                local features={}
                for _,feature in ipairs(face.features) do features[#features+1]=feature.target_id end
                attempted[id].quality_passed=face.technical_quality.passed
                attempted[id].feature_ids=features
                result.faces[#result.faces+1]=face
            end
        end
    end
    result.outcomes,why=Outcomes.reduce(scheduler_tick,attempted)
    if not result.outcomes then return nil,why end
    return result
end

