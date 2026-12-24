-- Prepared original per-ray georeferencing reference. Reuses the existing MTA
-- estimated-pose transform; does not access the live scanner, mission, or truth.
GSA=GSA or {}
local R={}
GSA.originalLidarRayReference=R
local S=GSA.science
local q={0,0,math.sqrt(.5),math.sqrt(.5)}
local trajectory={{time_s=1,position_enu_m={10,20,5},body_to_map_xyzw=q},
    {time_s=3,position_enu_m={18,20,5},body_to_map_xyzw=q}}
local function finite(x) return type(x)=='number' and x==x and x~=math.huge and x~=-math.huge end
local function dense(a)
    if type(a)~='table' then return false end
    local n=#a
    for k in pairs(a) do if type(k)~='number' or k<1 or k>n or k%1~=0 then return false end end
    for i=1,n do if a[i]==nil then return false end end
    return true
end
local function valid_ray(r)
    if type(r)~='table' or not finite(r.ray_sequence) or type(r.raw_timestamp_s)~='number'
            or not finite(r.intensity) or not finite(r.return_number) or type(r.is_spurious_rain)~='boolean'
            or not dense(r.local_point_lidar_m) or #r.local_point_lidar_m~=3 then return false end
    for _,x in ipairs(r.local_point_lidar_m) do if not finite(x) then return false end end
    return true
end
function R.report(raw,offset)
    if not dense(raw) or #raw>64 or not finite(offset) then return nil end
    local samples,missing={},0
    local first,last=math.huge,-math.huge
    for _,r in ipairs(raw) do
        if not valid_ray(r) then return nil end
        local t=r.raw_timestamp_s+offset
        local point
        if finite(t) then
            point=S.transform({trajectory=trajectory,estimated_time_offset_s=offset,
                lever_arm_body_m={1,0,.5},sensor_to_body_xyzw=q,sensor_point_m=r.local_point_lidar_m},r.raw_timestamp_s)
        end
        if point then
            first=math.min(first,t);last=math.max(last,t)
            samples[#samples+1]={sample_id=r.ray_sequence,physical_timestamp_s=t,map_position_enu_m=point,
                intensity=r.intensity,return_number=r.return_number,is_spurious_rain=r.is_spurious_rain,classification_id=0}
        else missing=missing+1 end
    end
    local spacing=0
    if #samples>0 and last>first+1e-9 then
        -- For the pinned linear ENU trajectory, displacement is four metres per second.
        local a,b=10+4*(first-1),10+4*(last-1)
        spacing=math.abs(b-a)/(last-first)/10
    end
    return {samples=samples,rejected=missing,diagnostics=missing>0 and {'RAY_TIMESTAMP_OUT_OF_TRAJECTORY_WINDOW'} or {},
        success=#samples>0,spacing_m=spacing}
end
local function ray(id,t,point,intensity,ret,rain)
    return {ray_sequence=id,raw_timestamp_s=t,local_point_lidar_m=point,intensity=intensity or .5,
        return_number=ret or 1,is_spurious_rain=rain or false}
end
function R.example(id)
    local a=ray(31,2.75,{2,0,0},.7,1,false)
    local b=ray(11,.75,{2,0,0},.4,2,false)
    local c=ray(21,1.25,{2,0,0},.9,3,true)
    local lo,hi=ray(91,.5,{2,0,0}),ray(92,3,{2,0,0})
    local one=ray(41,1.25,{0,1,0},.6,1,false)
    if id=='out_of_order_and_both_window_edges' then return {a,lo,b,hi,c},.25
    elseif id=='one_accepted_ray' then return {one,hi},.25
    elseif id=='same_accepted_time' then return {one,ray(42,1.25,{0,0,1},.2,1,true)},.25
    elseif id=='all_outside' then return {lo,hi},.25
    elseif id=='empty' then return {},.25
    elseif id=='negative_clock_offset' then return {ray(51,1.25,{2,0,0},.8,1,false)},-.25 end
end
