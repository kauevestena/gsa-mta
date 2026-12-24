local resource=assert(arg[1])
for _,m in ipairs({'codec','science','camera','platform','quality','facades','story_images','story_survey','story_bundle',
    'drainage','optional_contract_clock','drainage_receipt','drainage_career'}) do
    dofile(resource..'/core/'..m..'.lua')
end
local key='gsa.career.city_drainage.v1'
local actor={x=100,y=200,z=10,account={id=101,['gsa.practice.city_drainage.east_7.v1']='old practice'}}
local visitor={x=100,y=200,z=10,account={id=102}}
local guest={guest=true}
local handlers,events,notes={}, {}, {}
local now=0
local deny,uncertain
local interval
root,resourceRoot={},{}
function addCommandHandler(n,f) handlers[n]=f end
function addEventHandler(n,_,f) events[n]=f end
function setTimer(f,ms,n) assert(ms==30000 and n==0); interval=f end
function outputChatBox(m,p) notes[#notes+1]={m,p} end
function isElement(p) return type(p)=='table' end
function getElementType() return 'player' end
function isPedDead(p) return p.dead or false end
function isPedOnGround(p) return not p.airborne end
function getPedOccupiedVehicle(p) return p.in_car or false end
function getElementDimension(p) return p.dimension or 2 end
function getElementInterior(p) return p.interior or 0 end
function getElementPosition(p) return p.x,p.y,p.z end
function getElementVelocity() return 0,0,0 end
function getPlayerAccount(p) return p.account end
function isGuestAccount(a) return a.guest end
function getAccountID(a) return a.id end
function getTickCount() return now end
function getMinuteDuration() return 1000 end
function getElementsByType(n) assert(n=='player'); return {actor,visitor} end
function getAccountData(a,k) return a[k] or false end
function setAccountData(a,k,v)
    assert(k==key,'Paid City Hall touched another record')
    if deny then return false end
    a[k]=v
    return not uncertain
end
function hash(_,bytes)
    local h=0
    for i=1,#bytes do h=(h*131+bytes:byte(i))%2147483647 end
    return string.rep(string.format('%08x',h),8)
end
GSA.university_commission={active_paid=function() return false end}
dofile(resource..'/server/drainage_commission.lua')
local function event(p,e,...)
    source=p
    events[e](...)
    source=nil
end
local function issue(p,action,operand,fragment)
    local prev=#notes
    handlers.gsacitydrain(p,'gsacitydrain',action,operand)
    for i=prev+1,#notes do
        assert(notes[i][2]==p)
        if notes[i][1]:find(fragment,1,true) then return end
    end
    error(fragment..' was missing; last message: '..tostring(notes[#notes] and notes[#notes][1]))
end
local function go(action,operand,fragment) issue(actor,action,operand,fragment) end
local function board(player)
    local start=#notes
    local before=player.account[key]
    handlers.gsacitydrain(player,'gsacitydrain','offers')
    assert(before==player.account[key],'Offers must not write a career record')
    local lines={}
    for i=start+1,#notes do
        assert(notes[i][2]==player,'Board details belong only to the requesting player')
        lines[#lines+1]=notes[i][1]
    end
    return table.concat(lines,'\n')
end
local function has(line,fragment) assert(line:find(fragment,1,true),line..' missing '..fragment) end
local function position(n,offset) actor.x=100+(n-1)*15+(offset or 0) end
local account=actor.account
local P,Hall=GSA.drainage_career,GSA.drainage_commission
local function elapsed()
    return assert(P.restore(account[key],'account_101',function(s) return hash('sha256',s) end))
        .active.assignment.clock.real_online_ms
end

local fresh=board(actor)
has(fresh,'7 East: 4 drains, base 320 Coords. Available.')
has(fresh,'21 East: 6 drains, base 370 Coords. Available.')
has(fresh,'/gsacitydrain start 7')
has(board({account=guest}),'Log in to accept')
go('start','7','Paid job accepted')
local active=board(actor)
has(active,'7 East: 4 drains, base 320 Coords. In progress.')
has(active,'8 West: 4 drains, base 320 Coords. Available after current job.')
has(active,'/gsacitydrain status')
assert(elapsed()==0)
go('start','8','already have an active')
go('settle',nil,'not be verified')
position(7,-2)
now=1000; deny=true
go('capture',nil,'Save not verified')
assert(elapsed()==0)
deny=false; uncertain=true
go('capture',nil,'Save not verified')
assert(elapsed()==1000)
uncertain=false
now=1500; interval()
assert(elapsed()==1000) -- unknown write observed; its interval is never charged twice
now=3500; interval()
assert(elapsed()==3000)
now=4000; actor.account=guest; event(actor,'onPlayerLogout',account)
assert(elapsed()==3500)
now=500000; actor.account=account; event(actor,'onPlayerLogin',guest,account)
now=502000; interval()
assert(elapsed()==5500)
issue(visitor,'status',nil,'No active City Hall')
position(7,2); go('capture',nil,'view saved')
for _,n in ipairs({9,11,12}) do
    for _,x in ipairs({-2,2}) do position(n,x); go('capture',nil,'view saved') end
end
position(1)
go('offload',nil,'Protected batch verified')
go('review',nil,'Redact the field batch')
go('redact',nil,'Field batch redacted')
go('review',nil,'Redact the field batch')
go('offload',nil,'Protected batch verified')
go('offload',nil,'already protected')
go('review',nil,'Protected copy passes')
actor.in_car=true; go('settle',nil,'Return to the original'); actor.in_car=false
deny=true; go('settle',nil,'Save not verified'); deny=false
assert(Hall.earned(account).coords==0)
go('settle',nil,'Verified City Hall receipt')
local credit=assert(Hall.earned(account)); assert(credit.coords>0 and credit.city_hall_reputation==3)
local paid=board(actor)
has(paid,'7 East: 4 drains, base 320 Coords. Paid '..credit.coords..' Coords.')
has(paid,'/gsacitydrain start 8')
local other_board=board(visitor)
has(other_board,'7 East: 4 drains, base 320 Coords. Available.')
assert(not other_board:find('Paid '..credit.coords..' Coords',1,true))
go('settle',nil,'No active City Hall')
go('start','7','already been paid')
assert(Hall.earned(account).coords==credit.coords and Hall.earned(visitor.account).coords==0)
assert(account['gsa.practice.city_drainage.east_7.v1']=='old practice')
local commands_before=account[key]
go('start','8','Paid job accepted')
go('cancel',nil,'cancel confirm')
go('cancel','confirm','Previous receipts kept')
assert(account[key]~=commands_before and Hall.earned(account).coords==credit.coords)
-- The shop computes available money from the verified Hall receipt; no
-- caller can turn client reputation into a discount or story unlock.
GSA.story={load=function(_,id) if id=='HIST-01' then return {},account end return nil,nil,'mission_locked' end}
GSA.progression={view=function() return {story_coords=12,story_reputation=5,vehicle_unlocks={}} end}
GSA.university_commission={earned=function() return {coords=0} end}
dofile(resource..'/core/original_fleet_quotes.lua')
dofile(resource..'/server/story_shop.lua')
local view=assert(GSA.story_shop.inspect(actor,'bicycle'))
assert(view.balance==262+credit.coords and view.price==398 and not view.eligible)
visitor.account[key]=account[key]
assert(Hall.earned(visitor.account)==nil)
local corrupt=board(visitor)
has(corrupt,'Your paid City Hall record could not be verified.')
assert(not corrupt:find('Available',1,true))
print('GSA_MTA_PAID_DRAINAGE_BOARD_STATES_PASS')
print('GSA_MTA_PAID_DRAINAGE_WALLET_BOUNDARY_PASS')
