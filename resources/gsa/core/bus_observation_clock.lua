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
