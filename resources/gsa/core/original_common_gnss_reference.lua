-- Prepared synthesis samples only; no RNG, live receiver, or observation access.
GSA=GSA or {}
local A={}
GSA.originalCommonGnssReference=A
local function finite(x) return type(x)=='number' and x==x and x~=math.huge and x~=-math.huge end
function A.sequence(r)
    if type(r)~='table' or not finite(r.sigma_m) or r.sigma_m<0
      or not finite(r.tau_s) or r.tau_s<=0 or type(r.steps)~='table' then return nil end
    local J=GSA.codec.null
    local previous,last,output=nil,nil,{}
    for _,step in ipairs(r.steps) do
        if type(step)~='table' then return nil end
        local t=step.time_s
        if not finite(t) or t<0 or (last~=nil and t<last) then
            output[#output+1]={accepted=false,common_enu_m=J,draw_count=0,alpha=J,innovation_sigma_m=J}
        elseif last~=nil and t==last then
            output[#output+1]={accepted=true,common_enu_m={previous[1],previous[2],previous[3]},
                draw_count=0,alpha=1,innovation_sigma_m=0}
        else
            local alpha=last~=nil and math.exp(-(t-last)/r.tau_s) or J
            local sigma=last~=nil and r.sigma_m*math.sqrt(math.max(0,1-alpha*alpha)) or r.sigma_m
            local state={}
            local samples=step.prepared_standard_normals
            if sigma~=0 and (type(samples)~='table' or #samples~=3
                or not finite(samples[1]) or not finite(samples[2]) or not finite(samples[3])) then return nil end
            for i=1,3 do
                local draw=sigma==0 and 0 or sigma*samples[i]
                state[i]=(previous and alpha*previous[i] or 0)+draw
                if not finite(state[i]) then return nil end
            end
            previous,last=state,t
            output[#output+1]={accepted=true,common_enu_m={state[1],state[2],state[3]},
                draw_count=sigma==0 and 0 or 3,alpha=alpha,innovation_sigma_m=sigma}
        end
    end
    return output
end
