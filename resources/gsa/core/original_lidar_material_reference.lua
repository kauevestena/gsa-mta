-- Original prepared simulation values, not measured reflectance or live acquisition.
GSA=GSA or {}
local R={}
GSA.originalLidarMaterialReference=R
local materials={asphalt={.8,0},concrete={.9,0},metal={.7,0},glass={.1,.7},water={.05,0},vegetation={.6,.4}}
local function finite(n) return type(n)=='number' and n==n and n~=math.huge and n~=-math.huge end
local function clamp(x) return math.max(0,math.min(1,x)) end
function R.material(id)
    local m=materials[id]
    if not m then return nil end
    return {id=id,normal_return_probability=m[1],transmission_factor=m[2]}
end
function R.constants()
    return {incidence_cosine_floor=.1,rain_range_factor=.8,rain_spurious_rate=.02,minimum_residual_energy=.1,max_returns_per_pulse=3,advance_m=.01}
end
function R.probability(id,cos_incidence,energy)
    local m=R.material(id)
    if not m or not finite(cos_incidence) or not finite(energy) then return nil end
    return clamp(m.normal_return_probability*math.max(.1,clamp(math.abs(cos_incidence)))*clamp(energy))
end
function R.effective_range(nominal,raining)
    if not finite(nominal) or nominal<=0 or type(raining)~='boolean' then return nil end
    return raining and nominal*.8 or nominal
end
function R.vegetation_trace()
    local energy=1
    local out={}
    for i=1,3 do energy=energy*materials.vegetation[2];out[i]=energy end
    return {initial_energy=1,expected_after_transmissions=out,expected_stop_before_fourth=energy<.1}
end
