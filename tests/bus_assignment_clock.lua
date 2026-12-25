GSA={}
for _,m in ipairs({'codec','bus_lane','optional_contract_clock','bus_assignment_clock'}) do
    dofile('resources/gsa/core/'..m..'.lua')
end
local C,J=GSA.bus_assignment_clock,GSA.codec
local c=assert(C.new(23,59,1000))
local function at(ms)
    return assert(C.view(assert(C.sample(c,0,ms))))
end
assert(at(1000).calendar_s==86400 and at(1000).second_of_day==0)
assert(at(30*60*1000).status=='on_time' and at(30*60*1000+1).status=='late')
assert(at(36*60*1000).status=='late' and at(36*60*1000+1).expired)
assert(at(601*1000).lane_open and not at(961*1000).lane_open)
assert(not C.sample(c,10,9) and not C.new(24,0,1000))
assert(C.view(assert(C.sample(c,4294967295,0))).calendar_s>c.accepted_s)
print('GSA_MTA_BUS_CONTINUOUS_CALENDAR_PASS 6')

local owner={name='owner',data={}}
local other={name='other',data={}}
local player={account=owner}
local assignment={id='mission-a',contract='HIST-05',state_after_clock='Aceito'}
local tick,hour,minute,rate=100,23,59,1000
local writes,mode=0,'ok'
function isElement(p)return p==player end
function getElementType(p)return p==player and 'player' or nil end
function getPlayerAccount(p)return p.account end
function getAccountName(a)return a.name end
function isGuestAccount(a)return a.guest==true end
function getAccountData(a,k)return a.data[k] or false end
function setAccountData(a,k,v)
    writes=writes+1
    if mode=='false_success' then return true end
    a.data[k]=v
    return mode~='lost_ack'
end
function getTime()return hour,minute end
function getMinuteDuration()return rate end
function getTickCount()return tick end
function hash(_,s)
    local n=17
    for i=1,#s do n=(n*31+s:byte(i))%2147483647 end
    return string.format('%064x',n)
end
dofile('resources/gsa/server/bus_assignment_clock.lua')
local host=GSA.bus_assignment_clock_host
local function bind()return assert(host.bind(player,'mission-a',function()return assignment end)) end
local a=bind()
assert(not a.resume())
mode='false_success';assert(not a.seed() and next(owner.data)==nil)
mode='lost_ack';assert(a.seed().calendar_s==86340)
mode='ok';assert(not a.seed())
local k;for key in pairs(owner.data) do k=key end
local saved=owner.data[k]
tick=1100;hour=5;minute=15;rate=20
assert(a.sample().calendar_s==86400 and owner.data[k]~=saved)
saved=owner.data[k]
local b=bind();tick=500000000
assert(b.resume().calendar_s==86400 and owner.data[k]==saved)
local before=writes;assert(b.sample().calendar_s==86400 and writes==before)
assert(select(2,b.resume())=='calendar_already_anchored')
tick=tick+60000;assert(b.sample().calendar_s==90000)
assert(not a.sample()) -- old session cannot overwrite the new readback
local exact=owner.data[k];local count=writes
player.account=other;assert(not b.sample() and not b.resume() and writes==count)
player.account=owner
assignment.id='mission-b';assert(not b.sample() and not b.resume())
assignment.id='mission-a'
assignment.state_after_clock='Entregue';assert(not b.sample())
assignment.state_after_clock='Coletando'
owner.data[k]=exact..' ';assert(not b.resume() and not b.sample());owner.data[k]=exact
tick=tick-1;assert(not b.sample() and owner.data[k]==exact)
tick=tick+1001;mode='false_success';assert(not b.sample() and owner.data[k]==exact)
mode='lost_ack';assert(b.sample().calendar_s==90060)
assert(next(other.data)==nil)
print('GSA_MTA_BUS_ACCOUNT_CALENDAR_PASS 12')
