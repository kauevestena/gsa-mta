-- Original stationary ZUPT predicate; prepared observations only.
-- Does not access live vehicle state, update a filter or grant campaign credit.
GSA=GSA or {}
local Z={}
GSA.originalZuptReference=Z
local function finite(x)
    return type(x)=='number' and x==x and x~=math.huge and x~=-math.huge
end
local function norm(a)
    if type(a)~='table' or #a~=3 then return nil end
    local v=0
    for i=1,3 do
        if not finite(a[i]) then return nil end
        v=v+a[i]*a[i]
    end
    return math.sqrt(v)
end

function Z.sequence(steps)
    if type(steps)~='table' or #steps<1 or #steps>1000 then return nil end
    local duration,results,total=0,{},0
    for _,s in ipairs(steps) do
        if type(s)~='table' or not finite(s.count) or s.count<1 or s.count~=math.floor(s.count)
            or not finite(s.dt_s) or s.dt_s<=0 or not finite(s.dmi_m_s) then return nil end
        total=total+s.count
        if total>10000 then return nil end
        local gyro,force=norm(s.gyro_rad_s),norm(s.specific_force_m_s2)
        if not gyro or not force then return nil end
        local qualifies=math.abs(s.dmi_m_s)<0.05 and gyro<0.01 and math.abs(force-9.80665)<0.1
        for _=1,s.count do duration=qualifies and (duration+s.dt_s) or 0 end
        if not finite(duration) then return nil end
        results[#results+1]={duration_s=duration,triggered=qualifies and duration+1e-9>=2}
    end
    return results
end
