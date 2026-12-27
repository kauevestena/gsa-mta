local source=assert(arg[1])
for _,name in ipairs({'codec','science','tunnel_pose','tunnel_slice','viaduct_field_range','viaduct_pending',
    'tunnel_capture','rain_reference_layout','rain_range_replay','rain_field_reference','rain_pending_trace','rain_capture'}) do
    dofile(source..'/core/'..name..'.lua')
end
local C,J,S=GSA.rain_capture,GSA.codec,GSA.science
local site=GSA.rain_reference_layout.read()
local field={mission='HIST-08',product='point_cloud',active=true,enabled=true,owned=true,disabled=false,
    rain=true,now_s=22*3600,expires_at_s=28.5*3600,platform='pickup',enu_m={501390.3,7400836.9,99.95},
    rack_needs_calibration=false}
local capacity={pending_returns=999,pending_slices=9,protected_returns=0,free_units=0,
    remaining_autonomy_s=10,gimbalina_fled=false}
local function equal(a,b) assert(math.abs(a-b)<1e-9,tostring(a)..' != '..tostring(b)) end
local function trip(a,b) for i=1,3 do equal(a[i],b[i]) end end
local function measurement(r,num,total)
    return {range_m=r,intensity=.5,number=num,total=total,rain=num==1}
end
local cases=0
for _,case in ipairs({{'pickup',31,.2,0,false,2,8},{'van',32,-.7,.11,true,2.4,9},
    {'pickup',35,math.pi/2,-.2,true,2,9}}) do
    local platform,tick,heading,rack,flag,height,az_count=(table.unpack or unpack)(case)
    field.platform,field.rack_needs_calibration=platform,flag
    local before=J.encode({field,capacity})
    local calls=0
    local start=math.floor((tick%12)*100/12)
    local stop=math.floor((tick%12+1)*100/12)
    assert(stop-start==az_count)
    local result,why=C.prepare(tick,field,heading,rack,capacity,function(origin,direction,max_range,sigma,raining,ch,az,time)
        calls=calls+1
        local expected_ch=math.floor((calls-1)/az_count)
        local expected_az=start+(calls-1)%az_count
        assert(ch==expected_ch and az==expected_az and max_range==6 and sigma==.01 and raining==true)
        equal(time,tick/60)
        trip(origin,{field.enu_m[1],field.enu_m[2],field.enu_m[3]+height})
        local el=math.rad(-15)+ch/15*math.rad(30)
        local angle=2*math.pi*az/100
        -- Nominal mount +90° about Y maps (x,y,z) to (z,y,-x).
        -- Only physical yaw receives rack error, then vehicle heading.
        local x,y=math.sin(el),math.cos(el)*math.sin(angle)
        local theta=heading+rack
        trip(direction,{math.cos(theta)*x-math.sin(theta)*y,
            math.sin(theta)*x+math.cos(theta)*y,-math.cos(el)*math.cos(angle)})
        if calls==1 then return {measurement(6.001,1,2),measurement(6,2,2)} end
        return {}
    end)
    assert(result,why)
    assert(calls==az_count*16 and result.units_taken==0 and result.pending_returns==1000 and result.pending_slices==10)
    local record=result.pending.recorded
    assert(record.profile_id=='lidar-l5' and record.tick==tick and record.time_s==tick/60 and record.rack_calibrated==not flag)
    assert(result.pending.rack_needs_calibration==flag and #record.returns==1 and record.returns[1].range_m==6)
    assert(record.returns[1].number==2 and record.returns[1].total==2 and record.returns[1].rain==false)
    trip(record.mount.lever_arm_body_m,{0,0,height});equal(record.mount.sensor_to_body_xyzw[2],math.sin(math.pi/4))
    equal(record.mount.sensor_to_body_xyzw[4],math.cos(math.pi/4));equal(record.mount.sensor_to_body_xyzw[3],0)
    assert(record.mount.time_offset_s==0)
    local ranges=GSA.rain_range_replay.observe(field.enu_m,heading,tick)
    assert(J.encode(record.rain_ranges)==J.encode(ranges))
    assert(not record.position_enu_m and not record.heading_rad and not record.physical_mount and not record.world_hits)
    local pose=GSA.rain_range_replay.solve(record.rain_ranges,record.time_s)
    assert(#GSA.tunnel_slice.project_returns(record,pose)==1)
    assert(J.encode({field,capacity})==before)
    cases=cases+1
end
local function forbidden() error('field gate allowed a physical sample') end
for _,change in ipairs({{key='rain',value=false},{key='now_s',value=12*3600},{key='now_s',value=29*3600},
    {key='platform',value='kombi'},{key='enabled',value=false},{key='owned',value=false},
    {key='disabled',value=true},{key='enu_m',value={501390,7400838.01,100}}}) do
    local copy={};for k,v in pairs(field) do copy[k]=v end;copy[change.key]=change.value
    assert(select(2,C.prepare(31,copy,0,0,capacity,forbidden))=='field_gate')
end
for _,tick in ipairs({0,-1,1.5,2^43,math.huge}) do
    assert(select(2,C.prepare(tick,field,0,0,capacity,forbidden))=='invalid_slice')
end
assert(select(2,C.prepare(31,field,0,math.huge,capacity,forbidden))=='invalid_slice')
assert(select(2,C.prepare(31,field,0,0,capacity,function() return {measurement(6.001,1,1)} end))=='empty')
assert(select(2,C.prepare(31,field,0,0,capacity,function() return {measurement(5.9,1,1)} end))=='capacity')
assert(select(2,C.prepare(31,field,0,0,capacity,function() return {measurement(0,1,1)} end))=='invalid_slice')
-- A callback-backed shared table changing mid-slice cannot alter the
-- admitted packet's original platform, calibration flag or origin.
field.platform='pickup';field.rack_needs_calibration=false
local saved_e=field.enu_m[1]
local count=0
local fixed=assert(C.prepare(31,field,.2,0,capacity,function(origin)
    count=count+1
    equal(origin[1],saved_e)
    if count==1 then
        field.platform='van';field.rack_needs_calibration=true
        field.enu_m[1]=saved_e+10
        capacity.free_units=5
        return {measurement(6,1,1)}
    end
    return {}
end))
assert(fixed.pending.recorded.mount.lever_arm_body_m[3]==2 and fixed.pending.recorded.rack_calibrated
    and fixed.units_taken==0 and fixed.pending.recorded.rain_ranges.station==4)
field.enu_m[1]=saved_e
print('GSA_MTA_RAIN_CAPTURE_ADAPTER_PASS '..cases..' 8')
