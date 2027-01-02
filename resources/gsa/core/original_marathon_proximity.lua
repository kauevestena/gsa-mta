-- Source-pinned placement and prior-centre control. The original engine
-- supplies its physics tick; this model does not schedule events.
GSA=GSA or {}
local M={}
GSA.originalMarathonProximity=M
local function finite(v)return type(v)=='number' and v==v and math.abs(v)<math.huge end
local function xyz(v)return type(v)=='table' and #v==3 and finite(v[1]) and finite(v[2]) and finite(v[3]) end
local portable={OnFoot=true,Handcart=true,Bicycle=true,Scooter=true}
local motor={Car=true,Kombi=true,Pickup=true,Van=true}
function M.center(tick,position,event,visible,calm,prior,skip)
    if not finite(tick) or tick<0 or tick~=math.floor(tick) or not xyz(position)
        or type(visible)~='boolean' or type(calm)~='boolean' or type(skip)~='boolean'
        or (prior~=nil and not xyz(prior)) then return nil,false end
    if skip then return prior and {prior[1],prior[2],prior[3]} or nil,true end
    if calm or event~='marathon' or not visible then return nil,true end
    if position[2]<7400090 then return {500120+math.cos(tick*.018)*62,7399993.5,100},true end
    return {500360,7400236+math.sin(tick*.03)*28,100},true
end
function M.control(mode,position,prior,dog,input)
    if not (portable[mode] or motor[mode]) or not xyz(position)
        or (prior~=nil and not xyz(prior)) or not finite(dog) or dog<0
        or type(input)~='table' or #input~=4 or not finite(input[1]) or not finite(input[2])
        or not finite(input[3]) or type(input[4])~='boolean' then return nil end
    local throttle,brake=input[1],input[2]
    local reason=nil
    if portable[mode] then
        if dog>0 then
            throttle,brake,reason=math.min(throttle,.25),math.max(brake,.4),'dog'
        elseif prior then
            local dx,dy=position[1]-prior[1],position[2]-prior[2]
            if dx*dx+dy*dy<4.2*4.2 then throttle,reason=math.min(throttle,.35),'marathon' end
        end
    end
    return {throttle,brake,input[3],input[4]},reason
end
