-- Prepared synthesis samples only; no RNG, live receiver, or observation access.
GSA=GSA or {}
local A={}
GSA.originalCommonGnssReference=A
local function finite(x) return type(x)=='number' and x==x and x~=math.huge and x~=-math.huge end
-- Keep the prepared process transactional. Each fork replaces its
-- private state vector only after an accepted finite sample.
local function build(sigma_m,tau_s,previous,last)
    local J=GSA.codec.null
    local process={}
    process.fork=function()return build(sigma_m,tau_s,previous,last)end
    process.sample=function(t,samples)
        if not finite(t) or t<0 or (last~=nil and t<last) then
            return {accepted=false,common_enu_m=J,draw_count=0,alpha=J,innovation_sigma_m=J}
        end
        if last~=nil and t==last then
            return {accepted=true,common_enu_m={previous[1],previous[2],previous[3]},
                draw_count=0,alpha=1,innovation_sigma_m=0}
        end
        local alpha=last~=nil and math.exp(-(t-last)/tau_s) or J
        local sigma=last~=nil and sigma_m*math.sqrt(math.max(0,1-alpha*alpha)) or sigma_m
        local state={}
        if sigma~=0 and (type(samples)~='table' or #samples~=3
            or not finite(samples[1]) or not finite(samples[2]) or not finite(samples[3])) then return nil end
        for i=1,3 do
            local draw=sigma==0 and 0 or sigma*samples[i]
            state[i]=(previous and alpha*previous[i] or 0)+draw
            if not finite(state[i]) then return nil end
        end
        previous,last=state,t
        return {accepted=true,common_enu_m={state[1],state[2],state[3]},
            draw_count=sigma==0 and 0 or 3,alpha=alpha,innovation_sigma_m=sigma}
    end
    return process
end
function A.new(sigma_m,tau_s)
    if not finite(sigma_m) or sigma_m<0 or not finite(tau_s) or tau_s<=0 then return nil end
    return build(sigma_m,tau_s,nil,nil)
end
function A.sequence(r)
    if type(r)~='table' or type(r.steps)~='table' then return nil end
    local state=A.new(r.sigma_m,r.tau_s)
    if not state then return nil end
    local output={}
    for _,step in ipairs(r.steps) do
        if type(step)~='table' then return nil end
        local row=state.sample(step.time_s,step.prepared_standard_normals)
        if not row then return nil end
        output[#output+1]=row
    end
    return output
end
