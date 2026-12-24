-- The original entry-mode core agenda registry, not installed equipment.
GSA=GSA or {}
local R={}
GSA.originalEntryCameraRigReference=R
local function profile(id,profile_id,range,lever,forward)
    return {sensor_id=id,profile_id=profile_id,range_m=range,lever_arm_body_m=lever,forward_body=forward}
end
local function front() return profile('cam_front','camera-initial',100,{0,0,0},{1,0,0}) end
function R.configuration(mode)
    local capacity,sensors
    if mode=='on_foot' or mode=='handcart' then capacity,sensors=200,{front()}
    elseif mode=='bicycle' then
        capacity,sensors=400,{profile('cam_helmet','camera-bicycle-helmet',90,{.05,0,1.55},{1,0,0})}
    elseif mode=='scooter' then
        capacity,sensors=800,{
            profile('cam_scooter_front','camera-scooter-front',100,{.65,0,1.10},{1,0,0}),
            profile('cam_scooter_rear','camera-scooter-rear',100,{-.65,0,1.10},{-1,0,0})}
    else return nil end
    return {mode=mode,storage_capacity_units=capacity,sensors=sensors,common={
        rate_hz=2,image_px={1280,720},horizontal_fov_deg=90,day_exposure_s=1/500,
        night_exposure_s=1/60,readout_s=.010,storage_units_per_sample=1}}
end
-- This is exactly the prepared empty-agenda four-poll trace. It does not
-- decide whether an actual sensor is due, records a photo or consumes storage.
function R.prepared_four_polls(mode)
    local rig=R.configuration(mode)
    if not rig then return nil end
    local counts,samples,times={},0,{}
    for tick=0,3 do
        times[#times+1]=tick/rig.common.rate_hz
        for _,sensor in ipairs(rig.sensors) do
            counts[sensor.sensor_id]=(counts[sensor.sensor_id] or 0)+1
            samples=samples+1
        end
    end
    return {prepared_poll_times_s=times,expected_samples=samples,
        expected_storage_units=samples*rig.common.storage_units_per_sample,
        expected_sample_count_by_sensor=counts}
end
