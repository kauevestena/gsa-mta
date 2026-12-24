-- Prepared original coverage-only automatic shutter trace; no photo or mission state.
GSA=GSA or {}
local A={}
GSA.originalAutoCameraCoverageReference=A
local function finite(v) return type(v)=='number' and v==v and v~=math.huge and v~=-math.huge end
local function position(v) return type(v)=='table' and #v==3 and finite(v[1]) and finite(v[2]) and finite(v[3]) end
local function lens(v) return finite(v) and v>=0 and v<=1 end
function A.sequence(seq)
    if type(seq)~='table' or type(seq.steps)~='table' or #seq.steps>1000 then return nil end
    local manual,last,heading,cooldown,blocked=false,nil,0,0,false
    local result={}
    for _,s in ipairs(seq.steps) do
        if type(s)~='table' then return nil end
        local trigger=GSA.codec.null
        if s.operation=='manual' then
            if type(s.manual)~='boolean' then return nil end
            manual=s.manual
        elseif s.operation=='reset' then
            last,heading,cooldown,blocked=nil,0,0,false
        elseif s.operation=='record' then
            if not position(s.position_enu) or not finite(s.heading_rad) or type(s.passed)~='boolean'
                or type(s.lens_exceeded)~='boolean' then return nil end
            last,heading=s.position_enu,s.heading_rad
            if not s.passed then
                cooldown=2
                if s.lens_exceeded then blocked=true end
            end
        elseif s.operation=='step' then
            if not finite(s.dt_s) or not lens(s.lens_obstruction) then return nil end
            if s.dt_s>0 and cooldown>0 then cooldown=math.max(0,cooldown-s.dt_s) end
            if blocked and s.lens_obstruction<=.2 then blocked=false end
        elseif s.operation=='probe' then
            if not position(s.position_enu) or not finite(s.heading_rad) or not lens(s.current_lens_obstruction)
                or type(s.incomplete_target_in_view)~='boolean' then return nil end
            trigger=not manual and s.incomplete_target_in_view and cooldown<=0 and not blocked
            if trigger and last then
                local dx,dy=s.position_enu[1]-last[1],s.position_enu[2]-last[2]
                local delta=s.heading_rad-heading
                local yaw=math.abs((delta+math.pi)%(2*math.pi)-math.pi)
                trigger=math.sqrt(dx*dx+dy*dy)>=1.75 or yaw>=.24
            end
        else return nil end
        result[#result+1]={manual=manual,has_last_shot=last~=nil,cooldown_s=cooldown,lens_blocked=blocked,trigger=trigger}
    end
    return result
end
