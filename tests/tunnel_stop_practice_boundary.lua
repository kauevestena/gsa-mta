local root=assert(arg[1])
for _, m in ipairs({'codec','science','navigation','tunnel_pose'}) do dofile(root..'/core/'..m..'.lua') end
local new, capture=GSA.navigation.new,GSA.tunnel_pose.capture
local states,stops={},{}
GSA.navigation.new=function(grade)
    local state=new(grade)
    states[#states+1]=state
    return state
end
GSA.tunnel_pose.capture=function(position,heading,tick,evidence)
    local result=capture(position,heading,tick,evidence)
    stops[#stops+1]=result
    return result
end
local p,o,v={kind='player'},{kind='player'},{kind='vehicle'}
local target,handler,chat
function isElement(x) return x==p or x==o or x==v end
function getElementType(x) return x.kind end
function addCommandHandler(name,fn) assert(name=='gsatunnelstop' and not handler); handler=fn end
function outputChatBox(s,who) assert(who==target and #s<200); chat[#chat+1]=s end
function getPlayerAccount() error('read account') end
function setAccountData() error('changed campaign') end
function triggerClientEvent() error('broadcast') end
dofile(root..'/server/tunnel_stop_practice.lua')
local function run(who,count,...)
    chat,target={},who
    handler(who,'gsatunnelstop',...)
    assert(#chat==count)
end
local function has(i,s) assert(chat[i]:find(s,1,true),chat[i]) end
run(false,0,'early'); run(v,0,'early'); run(o,1); run(p,1,'early','extra'); run(p,1,'unknown')
assert(#states==0 and #stops==0)
run(p,2,'early'); has(1,'stationary update did not apply'); assert(stops[1].zupt_portal==nil)
run(o,3,'fresh'); has(1,'50.0 ms later'); has(2,'west portal was tagged'); assert(stops[2].zupt_portal==0)
run(p,3,'late'); has(1,'66.7 ms later'); has(2,'update expired'); assert(stops[3].zupt_portal==nil)
run(o,2,'early'); has(2,'No live stop'); assert(stops[4].zupt_portal==nil)
assert(#states==4 and #stops==4 and not states[4].last_zupt_time_s)
print('GSA_MTA_TUNNEL_STOP_PRACTICE_PASS')
