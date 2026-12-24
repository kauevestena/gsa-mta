-- Prepared stereo-only original shutter state, no real camera or reconstruction.
GSA=GSA or {}
local A={}
GSA.originalAutoCameraStereoReference=A
local function finite(v) return type(v)=='number' and v==v and v~=math.huge and v~=-math.huge end
local function position(v) return type(v)=='table' and #v==3 and finite(v[1]) and finite(v[2]) and finite(v[3]) end
local function ids(v)
    if type(v)~='table' or v==GSA.codec.null or #v>1000 then return false end
    for _,s in ipairs(v) do if type(s)~='string' then return false end end
    return true
end
local function baseline(a,b)
    local x,y=a[1]-b[1],a[2]-b[2]
    return math.sqrt(x*x+y*y)
end
function A.sequence(seq)
    if type(seq)~='table' or type(seq.steps)~='table' or #seq.steps>1000 then return nil end
    local manual,cooldown,blocked,views=false,0,false,{}
    local result={}
    local function record(targets,pos,allowed)
        local filter=nil
        if allowed~=nil and allowed~=GSA.codec.null then
            filter={}
            for _,v in ipairs(allowed) do filter[v]=true end
        end
        for _,id in ipairs(targets) do
            if id:sub(1,9)~='coverage/' and (not filter or filter[id]) then
                local prior=views[id] or {}
                local separated=true
                for _,v in ipairs(prior) do
                    if baseline(v,pos)<2.2*.75 then separated=false;break end
                end
                if separated then prior[#prior+1]=pos end
                views[id]=prior
            end
        end
    end
    for _,s in ipairs(seq.steps) do
        if type(s)~='table' then return nil end
        local trigger=GSA.codec.null
        if s.operation=='manual' then
            if type(s.manual)~='boolean' then return nil end
            manual=s.manual
        elseif s.operation=='reset' then
            cooldown,blocked,views=0,false,{}
        elseif s.operation=='record' then
            if not position(s.position_enu) or not ids(s.observed_target_ids)
                or (s.relevant_target_ids~=nil and s.relevant_target_ids~=GSA.codec.null and not ids(s.relevant_target_ids))
                or type(s.passed)~='boolean' or type(s.lens_exceeded)~='boolean' then return nil end
            if s.passed then record(s.observed_target_ids,s.position_enu,s.relevant_target_ids)
            else cooldown=2;if s.lens_exceeded then blocked=true end end
        elseif s.operation=='rebuild' then
            if type(s.samples)~='table' or #s.samples>1000 then return nil end
            views={}
            for _,v in ipairs(s.samples) do
                if type(v)~='table' or not position(v.estimated_position_enu) or not ids(v.observed_target_ids)
                    or type(v.passed)~='boolean' then return nil end
                if v.passed then record(v.observed_target_ids,v.estimated_position_enu,nil) end
            end
        elseif s.operation=='step' then
            if not finite(s.dt_s) or not finite(s.lens_obstruction) or s.lens_obstruction<0 or s.lens_obstruction>1 then return nil end
            if s.dt_s>0 and cooldown>0 then cooldown=math.max(0,cooldown-s.dt_s) end
            if blocked and s.lens_obstruction<=.2 then blocked=false end
        elseif s.operation=='probe' then
            if not position(s.position_enu) or not ids(s.visible_target_ids) or not finite(s.required_views_per_target)
                or s.required_views_per_target%1~=0 then return nil end
            trigger=false
            if not manual and cooldown<=0 and not blocked then
                for _,id in ipairs(s.visible_target_ids) do
                    local prior=views[id]
                    if not prior or #prior==0 then trigger=true;break end
                    if #prior<s.required_views_per_target then
                        local separated=true
                        for _,v in ipairs(prior) do if baseline(v,s.position_enu)<2.2 then separated=false;break end end
                        if separated then trigger=true;break end
                    end
                end
            end
        else return nil end
        local counts={}
        for id,prior in pairs(views) do counts[id]=#prior end
        result[#result+1]={manual=manual,cooldown_s=cooldown,lens_blocked=blocked,trigger=trigger,view_counts=counts}
    end
    return result
end
