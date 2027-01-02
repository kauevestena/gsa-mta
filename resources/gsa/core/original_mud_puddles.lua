-- Original source-pinned puddle contact; pure model, no client trust.
GSA=GSA or {}
local P={}
GSA.originalMudPuddles=P
local rows={{500048,7399996,100},{500128,7399995.5,100},{500202,7400137,100},{500230,7400306,100},{500340,7400356.5,100}}
local thresholds={Handcart=1.25,Bicycle=2.7,Scooter=2.7,Car=3.8,Kombi=3.8,Pickup=3.8,Van=3.8}
local function finite(v)return type(v)=='number' and v==v and math.abs(v)<math.huge end
local function xyz(v)return type(v)=='table' and #v==3 and finite(v[1]) and finite(v[2]) and finite(v[3]) end
function P.positions()
    local out={}
    for _,v in ipairs(rows) do out[#out+1]={v[1],v[2],v[3]} end
    return out
end
function P.new()return {cooldown=0} end
function P.step(prior,input,puddles)
    if type(prior)~='table' or not finite(prior.cooldown) or prior.cooldown<0 or prior.cooldown>8
        or type(input)~='table' or not finite(input.dt_s) or input.dt_s<0
        or type(input.raining)~='boolean' or not finite(input.speed_mps)
        or not xyz(input.position) or (input.mode~='OnFoot' and not thresholds[input.mode])
        or type(puddles)~='table' then return nil end
    for _,p in ipairs(puddles)do if not xyz(p) then return nil end end
    local next={cooldown=math.max(0,prior.cooldown-input.dt_s)}
    if next.cooldown>0 or input.mode=='OnFoot' then return next,false end
    local threshold=thresholds[input.mode]*(input.raining and .8 or 1)
    if math.abs(input.speed_mps)<threshold then return next,false end
    for _,p in ipairs(puddles) do
        local dx,dy=input.position[1]-p[1],input.position[2]-p[2]
        if math.sqrt(dx*dx+dy*dy)<1.85 then
            next.cooldown=8
            return next,true
        end
    end
    return next,false
end
