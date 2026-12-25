-- Observation synthesis only. Match the original city car's autonomous
-- GNSS profile, not the equipment store's RTK-capable receiver. A replay
-- provides explicit sky, shared error, multipath and unit-noise draws.
local G={}
GSA.bus_gnss_observation=G
local function finite(n) return type(n)=='number' and n==n and math.abs(n)<math.huge end
local function vector(v)
    return type(v)=='table' and #v==3 and finite(v[1]) and finite(v[2]) and finite(v[3])
end

function G.synthesize(sensor_time_s,truth_enu_m,sky,common_enu_m,unit_draw)
    if not finite(sensor_time_s) or sensor_time_s<0 or not vector(truth_enu_m)
        or type(sky)~='table' or not finite(sky.openness) or sky.openness<0 or sky.openness>1
        or type(sky.signal_available)~='boolean' then return nil,'invalid_synthesis_inputs' end
    local dop=1+4*(1-sky.openness)
    if not sky.signal_available or sky.openness<0.1 then
        return {time_s=sensor_time_s,profile='gnss_navigation',solution='unavailable',dop=dop}
    end
    if not vector(sky.multipath_enu_m) or not vector(common_enu_m) or not vector(unit_draw) then
        return nil,'missing_available_epoch_errors'
    end
    local sigma=1.5*dop
    local observed={}
    for k=1,3 do
        observed[k]=truth_enu_m[k]+common_enu_m[k]+sky.multipath_enu_m[k]+sigma*unit_draw[k]
    end
    if not vector(observed) then return nil,'invalid_synthesis_result' end
    return {time_s=sensor_time_s,profile='gnss_navigation',solution='observed',
        dop=dop,sigma_m=sigma,position_enu_m=observed}
end

-- Combine the original sky geometry and autonomous receiver in offline replay.
-- Incomplete collision evidence is not a modeled GNSS outage. Ground marks
-- place the sky probe; the caller separately records the true receiver point
-- and its error draws. A material flag alone is not a displacement; the optional
-- original outdoor city model uses the exact cell hash and amplitude as well.
function G.synthesize_from_sky_replay(t,truth,ground,trace,errors)
    if not finite(t) or t<0 or not vector(truth) then return nil,'invalid_synthesis_inputs' end
    local sky,why=GSA.bus_sky_replay.sample(ground,trace)
    if not sky then return nil,why end
    return G._synthesize_from_modeled_sky(t,truth,sky,errors)
end

-- Internal consumer of a complete sky reducer result, including a
-- detached, previously validated original outdoor-city cache witness.
function G._synthesize_from_modeled_sky(t,truth,sky,errors)
    if sky.status~='modeled' then return nil,'incomplete_sky_replay',sky end
    if errors~=nil and type(errors)~='table' then return nil,'invalid_synthesis_inputs',sky end
    errors=errors or {}
    local multipath=errors.multipath_enu_m
    if errors.original_city_cell_bias~=nil then
        if errors.original_city_cell_bias~=true or multipath~=nil then
            return nil,'ambiguous_city_multipath_input',sky
        end
        multipath=GSA.originalCellMultipathReference.city_bias(truth,sky.near_reflective)
        if not multipath then return nil,'invalid_city_multipath_cell',sky end
    end
    local fix,why=G.synthesize(t,truth,{openness=sky.openness,signal_available=sky.signal_available,
        multipath_enu_m=multipath},errors.common_enu_m,errors.unit_draw)
    return fix,why,sky
end

-- Original Level 3 has conventional heading (dual antennas start at
-- Level 5). A speed magnitude would incorrectly qualify reverse or slip.
function G.synthesize_heading(sensor_time_s,truth_cw_from_north_rad,velocity_enu_mps,fix,unit_yaw_draw)
    if not finite(sensor_time_s) or sensor_time_s<0 or not finite(truth_cw_from_north_rad)
        or not vector(velocity_enu_mps) or type(fix)~='table' or fix.time_s~=sensor_time_s
        or (fix.solution~='observed' and fix.solution~='unavailable') then
        return nil,'invalid_heading_synthesis_inputs'
    end
    local turn=2*math.pi
    local heading=truth_cw_from_north_rad%turn
    local forward_speed=velocity_enu_mps[1]*math.sin(heading)+velocity_enu_mps[2]*math.cos(heading)
    if not finite(forward_speed) then return nil,'invalid_heading_synthesis_inputs' end
    if fix.solution=='unavailable' or forward_speed<.5 then
        return {time_s=sensor_time_s,profile='heading_level_2',solution='unavailable'}
    end
    if not finite(unit_yaw_draw) then return nil,'missing_heading_noise_draw' end
    local sigma=math.pi/180
    -- The original adds its draw to CCW-from-East yaw. Converting that
    -- same sample to clockwise-from-North reverses the draw's sign.
    return {time_s=sensor_time_s,profile='heading_level_2',solution='observed',
        sigma_rad=sigma,heading_cw_from_north_rad=(heading-sigma*unit_yaw_draw)%turn}
end
