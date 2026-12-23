local root=assert(arg[1])
for _, name in ipairs({'tunnel_custody','tunnel_coverage','tunnel_vertical','tunnel_office'}) do
    dofile(root..'/core/'..name..'.lua')
end
local real=GSA.tunnel_office.review
local checked=0
GSA.tunnel_office.review=function(view)
    local r=real(view)
    assert(r.reviewed and not r.passes_checks and r.custody.format_valid)
    checked=checked+1
    return r
end
local player,other,car={}, {}, {}
local target,call,msg
function isElement(x) return x==player or x==other or x==car end
function getElementType(x) return x==car and 'vehicle' or 'player' end
function outputChatBox(s,who) assert(who==target and #s<200); msg[#msg+1]=s end
function addCommandHandler(n,f) assert(n=='gsatunnelreview' and not call); call=f end
function getPlayerAccount() error('read account') end
function setAccountData() error('changed account') end
function triggerClientEvent() error('broadcast') end
dofile(root..'/core/tunnel_recollection_practice.lua')
dofile(root..'/server/tunnel_review_practice.lua')
local function run(p,count,...)
    target,msg=p,{}
    call(p,'gsatunnelreview',...)
    assert(#msg==count)
end
local function has(i,s) assert(msg[i]:find(s,1,true),msg[i]) end
run(false,0,'west-gap'); run(car,0,'east-gap')
run(player,1); run(other,1,'east-gap','extra'); run(player,1,'missing')
assert(checked==0)
run(player,4,'west-gap'); local west=msg[1]
has(1,'80% (fail); mean density 5.01 returns/m² (pass)'); has(2,'Both distinct'); has(3,'0–20 m, 20–40 m');has(3,'west road edge (24 m beyond the west portal)')
has(4,'Practice only')
run(other,4,'east-gap'); assert(msg[1]==west)
has(2,'Both distinct'); has(3,'160–180 m, 180–200 m')
run(other,4,'repeat-west')
has(1,'100% (pass)'); has(2,'missing east stop')
has(3,'No road sections'); assert(checked==3)
print('GSA_MTA_TUNNEL_REVIEW_PRACTICE_PASS')
