-- MTA API doubles: exercise event ownership, throttle, private snapshots and lifecycle.
local resource=assert(arg[1])
for _,p in ipairs({'codec','science','camera','platform','quality','navigation','contracts','facades','career','lidar','calibration','hazard','pavement','ppk'}) do dofile(resource..'/core/'..p..'.lua') end
local handlers,commands,snapshots={}, {}, {}
root={};resourceRoot={}
local a,b={player=true,x=0,y=0,z=0},{player=true,x=50,y=50,z=0}
local clock=1000
function addCommandHandler(name,fn) commands[name]=fn end
function addEvent() end
function addEventHandler(name,element,fn) handlers[name]=fn end
function isElement(p) return type(p)=='table' and p.player==true end
function getElementType() return 'player' end
function getPlayerAccount(p) return p.account end
function isGuestAccount() return false end
function getAccountData() return false end
function setAccountData() return true end
function getPedOccupiedVehicle() return false end
function isPedDead(p) return p.dead==true end
function getElementVelocity() return 0,0,0 end
function setTimer(fn) timer=fn end
function getElementPosition(p) return p.x,p.y,p.z end
function getElementDimension() return 0 end
function getElementInterior() return 0 end
function getTickCount() return clock end
function outputChatBox() end
function triggerClientEvent(p,name,element,view)
    assert(name=='gsa:surveySnapshot' and element==resourceRoot)
    snapshots[#snapshots+1]={p=p,view=view}
end
dofile(resource..'/server/facades.lua')
local function event(p,src,action)
    client=p;source=src;handlers['gsa:surveyAction'](action);client=nil;source=nil
end
event(a,b,'start');assert(#snapshots==0)
event(nil,resourceRoot,'start');assert(#snapshots==0)
event(a,resourceRoot,{});assert(#snapshots==0)
event(a,resourceRoot,'bogus');assert(#snapshots==0)
event(a,resourceRoot,'start')
assert(#snapshots==1 and snapshots[1].p==a and snapshots[1].view.active)
assert(#snapshots[1].view.targets==3 and snapshots[1].view.targets[1].x==-3)
assert(snapshots[1].view.observations==nil and snapshots[1].view.account==nil)
event(a,resourceRoot,'capture');assert(#snapshots==1)
clock=clock+500;commands.gsacapture(a)
assert(snapshots[#snapshots].view.total==3)
a.x=4;clock=clock+500;event(a,resourceRoot,'capture')
assert(snapshots[#snapshots].view.reconstructed==3)
assert(snapshots[#snapshots].view.coverage_required and snapshots[#snapshots].view.coverage==1)
event(b,resourceRoot,'sync')
assert(snapshots[#snapshots].p==b and not snapshots[#snapshots].view.active)
clock=clock+500;event(a,resourceRoot,'deliver')
assert(not snapshots[#snapshots].view.settled)
source=a;handlers.onPlayerLogin();source=nil
assert(snapshots[#snapshots].p==a and not snapshots[#snapshots].view.active)
print('PASS HUD boundary: private state, spoof rejection, action whitelist, shared throttle, progress, guest settlement and reset')

-- Drive a close pass past the three virtual panels. Real acquisition decides
-- which cells are visible. Only MTA movement, clock and account I/O are doubles.
local car={x=0,y=0,z=0}
local account={}
a.x,a.y,a.z=0,0,0
a.account=account
function getPedOccupiedVehicle(p) return p==a and car or false end
function getVehicleOccupant(v,seat) assert(v==car and seat==0);return a end
function getVehicleType(v) assert(v==car);return 'Automobile' end
local pitch,roll=0,0
function getElementRotation(v,order) assert(v==car and order=='ZXY');return pitch,roll,270 end
function getElementVelocity(v) assert(v==car);return 3/50,0,0 end
function getAccountData(ac,key) return ac[key] end
local failSave=false
function setAccountData(ac,key,value)
    if failSave then return false end
    ac[key]=value
    return true
end
local function act(action)
    clock=clock+500
    event(a,resourceRoot,action)
    return snapshots[#snapshots].view
end
local function reconnect()
    source=a;handlers.onPlayerQuit();source=nil
    assert(not act('sync').active)
    return act('start')
end
act('start')
car.y=10
for x=-9,9,1.5 do
    car.x=x
    act('capture')
end
local gap=act('deliver')
assert(gap.platform=='car' and gap.reconstructed==3)
assert(gap.reason=='coverage_limit' and gap.area_m2==6 and not gap.settled and gap.payment==0)
for _,target in ipairs(gap.targets) do
    assert(table.concat(target.cells,',')=='1,2','both upper cells should be missing')
end
local restored=reconnect()
assert(restored.total==gap.total and restored.reason=='coverage_limit' and restored.area_m2==6)

-- A second, wider pass triggers a new observation at a 3 m sampling interval.
car.x,car.y=-3,0
assert(act('auto').auto)
timer()
for i=1,5 do
    clock=clock+200
    car.x=-3+0.6*i
    timer()
end
local full=act('status')
assert(full.auto and full.total==gap.total+3 and full.area_m2==12 and full.status=='approved')
for _,target in ipairs(full.targets) do assert(table.concat(target.cells,',')=='1,2,3,4') end

failSave=true
local failed=act('deliver')
assert(not failed.settled and failed.payment==0 and failed.stars==nil)
failSave=false
-- A later save of the same record (here two lens switches) must still load:
-- an unsettled record carries no stars.
act('lens');act('lens')
assert(not reconnect().settled)
local delivered=act('deliver')
assert(delivered.settled and delivered.payment==400)
local saved=account['gsa.facade.training.v1']
assert(reconnect().settled)
local repeated=act('deliver')
assert(repeated.payment==400 and repeated.total==full.total)
assert(account['gsa.facade.training.v1']==saved)
print('PASS simulated vehicle contract: 6/12 cells, rejected delivery, reload, 12/12 after automatic recollection, payment retry and reconnect')

-- Repeat the close pass using two calibrations at the same road offset.
-- Compare the product before/after equipping a different lens with no new shots.
a.account={}
source=a;handlers.onPlayerLogin();source=nil
assert(act('start').lens=='Standard')
car.y=10
local function closePass()
    for x=-9,9,1.5 do car.x=x;act('capture') end
    return act('status')
end
local standard=closePass()
assert(standard.area_m2==6)
failSave=true
assert(act('lens').lens=='Standard')
failSave=false
local switched=act('lens')
assert(switched.lens=='Wide' and switched.total==standard.total and switched.area_m2==6)
assert(reconnect().lens=='Wide')
local widePass=closePass()
assert(widePass.area_m2==12 and widePass.status=='approved' and widePass.rmse<1e-6)
local data=GSA.codec.decode(a.account['gsa.facade.training.v1']).data
assert(data.schema_version==3)
for i,o in ipairs(data.observations) do
    assert(o.camera.calibration_id==(i<=standard.total and 'standard-v1' or 'wide-v1'))
    assert(o.camera.sample_ms>0 and o.camera.exposure_s==1/125)
    assert(o.camera.platform=='car' and o.camera.pose_source=='ideal')
end
assert(reconnect().total==widePass.total)
assert(act('deliver').payment==400)
assert(act('lens').lens=='Wide') -- settled contract is read-only
print('PASS simulated close pass: standard 6/12 m2, wide 12/12 m2, restored mixed-lens survey')

-- Banked and pitched vehicle samples through the normal resource handlers.
a.account={}
source=a;handlers.onPlayerLogin();source=nil
act('start')
car.x,car.y=0,0
pitch,roll=false,false
assert(act('capture').total==0)
pitch,roll=12,8
assert(act('capture').total==3)
car.x,pitch,roll=4,-7,-10
local inclined=act('capture')
assert(inclined.reconstructed==3 and inclined.rmse<1e-6 and inclined.status=='approved')
local inclinedSave=GSA.codec.decode(a.account['gsa.facade.training.v1'])
for _,o in ipairs(inclinedSave.data.observations) do
    assert(#o.camera_to_enu_xyzw==4 and o.heading==nil)
end
local restoredInclined=reconnect()
assert(restoredInclined.reconstructed==3 and restoredInclined.rmse<1e-6)
assert(act('deliver').payment==400)
print('PASS two differently tilted vehicle captures, unavailable attitude, reload and delivery')

-- Death interrupts acquisition without discarding committed observations.
a.account={}
source=a;handlers.onPlayerLogin();source=nil
act('start')
car.x,car.y,pitch,roll=-3,0,0,0
assert(act('capture').total==3)
assert(act('auto').auto)
a.dead=true
source=a;handlers.onPlayerWasted();source=nil
local wasted=snapshots[#snapshots].view
assert(wasted.active and not wasted.auto and wasted.wasted and wasted.total==3)
car.x=1
assert(act('capture').total==3)
assert(not act('auto').auto)
timer()
assert(act('status').total==3)
a.dead=false
source=a;handlers.onPlayerSpawn();source=nil
assert(not snapshots[#snapshots].view.wasted)
local resumed=act('capture')
assert(resumed.total==6 and resumed.reconstructed==3)
assert(reconnect().total==6)
print('PASS interruption: death stops automatic capture and blocks exposures, keeps committed observations, resumes after respawn')

-- Career through the real handlers: board, unlocks, purchases, sites, ledger.
local account={}
a.account=account
a.x,a.y,a.z=0,0,0
source=a;handlers.onPlayerLogin();source=nil
local inCar,vehicleType,yaw=false,'Automobile',270
function getPedOccupiedVehicle(p) return p==a and inCar and car or false end
function getVehicleType(v) assert(v==car);return vehicleType end
function getElementRotation(v,order) assert(v==car and order=='ZXY');return 0,0,yaw end
function getElementVelocity(v) if v==car then return (yaw==90 and -3 or 3)/50,0,0 end;return 0,0,0 end
local failCareer=false
function setAccountData(ac,key,value)
    if failSave or (failCareer and key=='gsa.career.v1') then return false end
    ac[key]=value
    return true
end
local function send(action,argument)
    clock=clock+500
    client=a;source=resourceRoot;handlers['gsa:surveyAction'](action,argument);client=nil;source=nil
    return snapshots[#snapshots].view
end
local function row(view,id)
    for _,c in ipairs(view.board) do if c.id==id then return c end end
end
local function owned(view,id)
    for _,e in ipairs(view.shop) do if e.id==id then return e.owned end end
end
local v=act('sync')
assert(v.balance==0 and v.contract.id=='facade-training-01' and not v.site)
assert(row(v,'facade-training-01').status=='active' and row(v,'lsia-hangar-row').status=='locked')
assert(row(v,'lsia-hangar-row').requires=='Facade training')
v=send('accept','lsia-hangar-row');assert(v.contract.id=='facade-training-01' and not v.active)
v=send('buy','bicycle');assert(v.balance==0 and not owned(v,'bicycle'))
-- Arguments are validated before use; malformed requests are dropped unanswered.
local count=#snapshots
send('accept',{});send('buy',string.rep('x',65));send('accept')
assert(#snapshots==count)
-- Training on foot, then delivery credits the career.
act('start');act('capture');a.x=4
v=act('capture');assert(v.status=='approved')
v=act('deliver');assert(v.settled and v.balance==400 and row(v,'lsia-hangar-row').status=='available')
v=send('buy','bicycle');assert(v.balance==100 and owned(v,'bicycle'))
v=send('buy','car');assert(v.balance==100 and not owned(v,'car'))
-- Accepting away from the site selects the contract and points to it.
v=send('accept','lsia-hangar-row')
assert(v.contract.id=='lsia-hangar-row' and not v.active and v.site.name=='Los Santos International')
assert(row(v,'lsia-hangar-row').status=='active')
local siteView=v
assert(not act('start').active)
a.x,a.y=1745,-2548
v=act('start')
assert(v.active and v.contract.id=='lsia-hangar-row' and #v.targets==4 and v.features==4 and not v.site)
assert(v.targets[1].x==1745-4.5 and v.targets[1].y==-2548+12 and v.targets[1].facing=='S')
-- Paid contracts use owned equipment only: no car mount, no wide lens yet.
inCar=true;car.x,car.y,car.z=1745,-2548,0
assert(act('capture').total==0)
assert(act('lens').lens=='Standard')
inCar=false
-- Hazardous variant (the default): the first capture in front of the doors
-- draws a permit check. Nothing is recorded during the hold, then it clears once.
assert(not v.calm and v.hazard and v.hazard.phase=='armed' and v.hazard.x1==1745-6 and v.hazard.y2==-2548+11)
a.x=1745-6
v=act('capture')
assert(v.total==0 and v.hazard.phase=='holding' and v.hazard.remaining==10 and v.message:find('permit check',1,true))
local holdView=v
v=act('capture');assert(v.total==0 and v.message:find('Hazard hold: 10 s left',1,true))
v=act('auto');assert(not v.auto and v.message:find('Hazard hold',1,true))
clock=clock+4000;timer()
assert(snapshots[#snapshots].view.hazard.phase=='holding')
clock=clock+5000;timer()
v=snapshots[#snapshots].view
assert(v.hazard.phase=='cleared' and v.message:find('Hazard cleared',1,true))
local hazardHold=v
for _,e in ipairs({-6,-3,0,3,6}) do a.x=1745+e;v=act('capture') end
assert(v.status=='approved' and v.area_m2==16 and v.required_area_m2==16 and v.hazard.phase=='cleared')
v=act('deliver');assert(v.settled and v.payment==600 and v.balance==700)
local stored=GSA.codec.decode(account['gsa.career.v1'])
assert(stored.delivered['lsia-hangar-row'].payment==600 and stored.purchases[1]=='bicycle')
-- Reconnect: career and contract restore; repeated delivery pays nothing more.
v=reconnect()
assert(v.contract.id=='lsia-hangar-row' and v.settled and v.balance==700)
assert(act('deliver').balance==700 and row(v,'verdant-street-pair').status=='available')
-- The calm variant (PLAY-04) is saved with the career: same objectives, QC
-- and pay, no interruption at the taxiway crossing.
v=act('calm');assert(v.calm and v.message:find('Calm variant',1,true))
assert(GSA.codec.decode(account['gsa.career.v1']).calm==true)
-- The two-sided street: a bicycle passes east then west past both rows.
v=send('accept','verdant-street-pair')
assert(not v.active and v.site.name=='Verdant Meadows airstrip')
a.x,a.y=200,2502;v=act('start');assert(v.active and #v.targets==6)
local onFoot=act('capture')
assert(onFoot.total==3) -- only the south-facing north row
inCar,vehicleType=true,'BMX'
car.y=2502
yaw=270
for e=-9,9,2 do car.x=200+e;act('capture') end
yaw=90
for e=9,-9,-2 do car.x=200+e;v=act('capture') end
assert(v.platform=='bicycle' and v.status=='approved' and v.area_m2==24)
assert(v.calm and v.hazard.phase=='armed')
local verdantView=v
-- A failed career save after settlement is reconciled on the next login.
failCareer=true
v=act('deliver');assert(v.settled and v.balance==1900)
assert(not GSA.codec.decode(account['gsa.career.v1']).delivered['verdant-street-pair'])
failCareer=false
v=reconnect()
assert(v.balance==1900 and row(v,'verdant-street-pair').status=='delivered')
-- Guests cannot buy.
local guestAccount=a.account
a.account=nil
source=a;handlers.onPlayerLogout();source=nil
v=send('buy','car');assert(v.balance==0 and not owned(v,'car'))
a.account=guestAccount
source=a;handlers.onPlayerLogin();source=nil
inCar=false
print('PASS career handlers: locked board, argument validation, training credit, purchases, site travel, owned equipment, two-sided bicycle survey, reconciled ledger, guest purchase refused')

-- Integrated navigation: the recorded pose is estimated, never the truth.
a.account={['gsa.career.v1']=GSA.codec.encode({schema_version=1,active='sfo-overpass-corridor',purchases={'car'},
    delivered={['facade-training-01']={payment=400},['lsia-hangar-row']={payment=600},
        ['verdant-street-pair']={payment=1200},['lva-terminal-frontage']={payment=1600}}})}
local navAccount=a.account
source=a;handlers.onPlayerLogin();source=nil
local speed=0
function getElementVelocity(v) if v==car then return speed/50,0,0 end;return 0,0,0 end
inCar,vehicleType,yaw=true,'Automobile',270
a.x,a.y,a.z=-1300,-300,14
car.x,car.y,car.z=a.x,a.y,a.z
v=act('start')
assert(v.active and v.contract.id=='sfo-overpass-corridor' and v.nav.mode=='no_unit' and #v.outages==1)
assert(v.outages[1].x1==-1308 and v.outages[1].x2==-1292)
assert(act('capture').total==0)
v=send('buy','nav-unit');assert(owned(v,'nav-unit') and v.balance==2100 and v.nav.mode=='initializing')
assert(act('capture').total==0) -- no fix yet
-- Positions follow the mocked velocity exactly (trapezoidal, constant acceleration).
local function tick(target)
    local before=speed
    speed=target or speed
    clock=clock+200
    car.x=car.x+(before+speed)/2*0.2;a.x=car.x
    timer()
end
car.x=-1300-26;a.x=car.x
for _=1,6 do tick() end
v=act('status');assert(v.nav.mode=='gnss' and v.nav.sigma_m<0.06)
assert(act('auto').auto)
local modes={}
for i=1,60 do
    tick(math.min(5,0.5*i)) -- 2.5 m/s2 up to 5 m/s
    local view=snapshots[#snapshots].view
    if view.nav then modes[view.nav.mode]=true end
end
for i=9,0,-1 do tick(0.5*i) end
v=act('status')
assert(modes.gnss and modes.dead_reckoning,'expected captures with and without GNSS')
assert(v.reconstructed==6 and v.status=='approved' and v.area_m2==24,tostring(v.reason))
assert(v.rmse>1e-4 and v.rmse<0.10,'integrated RMSE '..tostring(v.rmse))
local saved=GSA.codec.decode(navAccount['gsa.contract.sfo-overpass-corridor.v1'])
local maxSigma=0
for _,o in ipairs(saved.data.observations) do
    assert(o.camera.pose_source=='integrated' and o.camera.position_sigma_m>0)
    maxSigma=math.max(maxSigma,o.camera.position_sigma_m)
end
assert(maxSigma<=0.15)
local integratedView=v
-- On foot inside the outage there is no wheel aiding: uncertainty grows until refused.
act('auto')
inCar=false
local walk=0
function getElementVelocity(v) if v==car then return speed/50,0,0 end;return walk/50,0,0 end
a.x=-1300-20
for _=1,6 do clock=clock+200;timer() end
assert(act('status').nav.mode=='gnss')
walk=2
for _=1,50 do clock=clock+200;a.x=a.x+0.4;timer() end
walk=0
for _=1,10 do clock=clock+200;timer() end
v=act('capture')
assert(v.total==#saved.data.observations and v.nav.mode=='dead_reckoning' and v.nav.sigma_m>0.15)
assert(v.message:find('Pose uncertainty',1,true))
-- Delivery pays once; reload keeps the integrated observations and their sigma.
a.x=-1300-20
for _=1,6 do clock=clock+200;timer() end
-- SCI-04: the quote shown before delivery is what settles (RMSE costs stars here).
local quote=integratedView.quote
assert(quote and quote.stars==4 and quote.payment<2000 and quote.payment>=1600)
v=act('deliver');assert(v.settled and v.payment==quote.payment and v.stars==4 and v.balance==2100+quote.payment)
assert(row(v,'sfo-overpass-corridor').stars==4 and v.quote==nil)
local balance=v.balance
v=reconnect();assert(v.settled and v.rmse==integratedView.rmse and v.balance==balance and v.stars==4)
print(string.format('PASS integrated navigation: nav unit required, GNSS init, drive through outage (RMSE %.3f m, max sigma %.3f m), on-foot outage refusal, delivery and reload',integratedView.rmse,maxSigma))

-- LiDAR profiler through the real handlers: equipment and car mount gating,
-- physical-time lines at 5 Hz polling, density versus speed, discard, reload, delivery.
v=send('accept','lsia-runway-profiles')
assert(v.contract.id=='lsia-runway-profiles' and v.site.name=='LS airport west runway')
inCar=false;a.x,a.y,a.z=1500,-2490,13
v=act('start')
assert(v.active and #v.targets==12 and v.lidar and not v.lidar.owned and v.lidar.returns==0)
assert(act('lens').message:find('LiDAR profiler',1,true))
v=act('capture');assert(not v.lidar.scanning and v.message:find('Buy it on the contract board',1,true))
v=send('buy','profiler');assert(owned(v,'profiler') and v.balance==balance-1500 and v.lidar.owned)
balance=v.balance
v=act('capture');assert(not v.lidar.scanning and v.message:find('roof-mounted',1,true)) -- on foot
inCar,vehicleType=true,'BMX';car.x,car.y,car.z=a.x,a.y,a.z+0.6
v=act('capture');assert(not v.lidar.scanning and v.message:find('roof-mounted',1,true))
vehicleType='Automobile'
local function pass(axis,from,to,mps,heading)
    yaw=heading
    car[axis]=from;a.x,a.y=car.x,car.y
    local v1=act('capture');assert(v1.lidar.scanning,v1.message)
    local steps=math.ceil(math.abs(to-from)/(mps*0.2))
    for i=1,steps do clock=clock+200;car[axis]=from+(to-from)*i/steps;timer() end
    local v2=act('capture');assert(not v2.lidar.scanning)
    return v2
end
-- A fast pass along the main street thins the points below the cell density.
v=pass('x',1470,1530,16,270)
assert(v.lidar.returns>0 and v.lidar.dropped==0 and v.area_m2<32 and v.status=='rejected',v.area_m2)
local fastReturns=v.lidar.returns
v=act('discard');assert(v.lidar.returns==fastReturns and v.message:find('Repeat',1,true))
v=act('discard');assert(v.lidar.returns==0 and v.lidar.lines==0)
-- Slow passes along the main street and then the cross street.
v=pass('x',1470,1530,8,270)
assert(v.lidar.returns>fastReturns and v.area_m2==32 and v.status=='rejected' and v.reason=='coverage_limit')
car.x=1500
v=pass('y',-2495,-2460,8,0)
assert(v.status=='approved' and v.area_m2==48 and v.rmse<0.02,tostring(v.reason))
assert(#v.points>0 and #v.points<=150)
for _,pt in ipairs(v.points) do assert(math.abs(pt[1]-1500)<=17.25 and pt[4]>=1 and pt[4]<=255) end
-- Leaving the car stops the profiler; the raw record is kept.
v=act('capture');assert(v.lidar.scanning)
inCar=false;clock=clock+200;timer()
v=snapshots[#snapshots].view
assert(not v.lidar.scanning and v.message:find('car roof mount',1,true) and v.status=='approved')
local lidarView=v
local savedLidar=GSA.codec.decode(navAccount['gsa.contract.lsia-runway-profiles.v1'])
assert(savedLidar.data.pose_source=='ideal' and savedLidar.data.returns==v.lidar.returns)
v=reconnect()
assert(v.status=='approved' and v.area_m2==48 and v.lidar.returns==lidarView.lidar.returns and v.rmse==lidarView.rmse)
assert(v.quote and v.quote.payment>=0.8*2600)
local lidarQuote=v.quote
v=act('deliver');assert(v.settled and v.payment==lidarQuote.payment and v.stars==lidarQuote.stars and v.balance==balance+v.payment)
balance=v.balance
v=act('capture');assert(v.message:find('Already delivered',1,true))
assert(row(v,'lsia-runway-profiles').status=='delivered')
print(string.format('PASS LiDAR handlers: profiler and car gating, 16 m/s pass thin, discard, 8 m/s main and cross street 48/48 m2 (plane RMSE %.3f m), stop on exit, reload, delivery',lidarView.rmse))

-- Calibration through the real handlers: the physical mount is server truth;
-- three passes at different speeds give an estimate checked on the held-out pass.
local truthTheta=GSA.codec.decode(navAccount['gsa.truth.profiler.v1'])
assert(#truthTheta==5 and math.abs(truthTheta[4])==0.05)
for _,snap in ipairs(snapshots) do assert(snap.view.truth==nil and snap.view.mount==nil) end
v=send('accept','verdant-calibration-field')
assert(v.contract.id=='verdant-calibration-field' and v.site.name=='Verdant Meadows runway')
inCar=false;a.x,a.y,a.z=380,2502,13
v=act('start');assert(v.active and #v.targets==10 and v.calibration and v.calibration.passes==0)
inCar,vehicleType=true,'Automobile';car.x,car.y,car.z=a.x,a.y,a.z+0.6
pass('x',350,410,6,270)
v=pass('x',410,350,12,90)
assert(v.status=='insufficient' and v.reason=='need_passes' and v.calibration.passes==2)
assert(not act('deliver').settled)
v=pass('x',350,410,9,270)
assert(v.status=='approved' and v.calibration.passes==3,tostring(v.reason))
assert(v.rmse<0.012 and v.calibration.nominal_rmse>0.03)
local calibrationView=v
assert(act('status').message:find('Held-out pass RMSE',1,true))
v=act('deliver')
assert(v.settled and v.payment==calibrationView.quote.payment and v.balance==balance+v.payment and v.message:find('field-v1',1,true))
balance=v.balance
-- Angled facades: processed with the field calibration they pass; the same raw
-- returns with the nominal calibration do not.
v=send('accept','lva-sawtooth-frontage')
inCar=false;a.x,a.y,a.z=1500,1250,13
v=act('start');assert(v.active and #v.targets==12)
inCar=true;car.x,car.y,car.z=a.x,a.y,a.z+0.6
pass('x',1470,1530,10,270)
v=pass('x',1530,1470,10,90)
assert(v.status=='approved' and v.calibration_id=='field-v1' and v.rmse<0.012,tostring(v.reason))
local sawSave=GSA.codec.decode(navAccount['gsa.contract.lva-sawtooth-frontage.v1'])
local sawRefs={}
for _,panel in ipairs(GSA.contracts.get('lva-sawtooth-frontage').panels) do
    local o=panel.offset
    sawRefs[panel.id]=GSA.science.from_engine({sawSave.anchor[1]+o[1],sawSave.anchor[2]+o[2],sawSave.anchor[3]+o[3]})
end
local nominalSaw=GSA.lidar.evaluate(GSA.lidar.process(GSA.lidar.restore(GSA.codec.encode(sawSave.data))),sawRefs)
assert(nominalSaw.status=='rejected' and nominalSaw.plane_rmse_m>0.03)
v=act('deliver');assert(v.settled and v.stars==5 and v.payment==3200 and v.balance==balance+3200)
local sawView=v
print(string.format('PASS calibration handlers: truth kept server-side, need three passes, held-out RMSE %.3f m (nominal %.3f m), sawtooth %.3f m calibrated vs %.3f m nominal, deliveries',
    calibrationView.rmse,calibrationView.calibration.nominal_rmse,sawView.rmse,nominalSaw.plane_rmse_m))

-- Integrated LiDAR under a GNSS outage: the record keeps the filter's poses,
-- one pass has nothing to compare, and the return pass must agree with it.
v=send('accept','lsia-underpass-strips')
assert(v.contract.id=='lsia-underpass-strips' and v.site.name=='LS airport east runway')
inCar=false;a.x,a.y,a.z=1900,-2490,13
v=act('start')
assert(v.active and #v.targets==10 and v.nav and #v.outages==1 and v.outages[1].x1==1880 and v.lidar.max_strip_spread==0.10)
inCar=true;car.x,car.y,car.z=1830,a.y,a.z+0.6;a.x=car.x
speed,yaw=0,270
for _=1,6 do clock=clock+200;timer() end
assert(act('status').nav.mode=='gnss')
local seen={}
-- Constant speed; positions follow the mocked velocity.
local function strip(to,mps,heading)
    yaw=heading;speed=(to>car.x and 1 or -1)*mps
    local v1=act('capture');assert(v1.lidar.scanning,v1.message)
    while (speed>0 and car.x<to) or (speed<0 and car.x>to) do
        clock=clock+200;car.x=car.x+speed*0.2;a.x=car.x;timer()
        local view=snapshots[#snapshots].view
        if view.nav then seen[view.nav.mode]=true end
    end
    local v2=act('capture');assert(not v2.lidar.scanning)
    return v2
end
v=strip(1970,8,270)
assert(seen.gnss and seen.dead_reckoning)
assert(v.status=='rejected' and v.lidar.overlap_panels==0 and v.lidar.strip_spread==nil,tostring(v.reason))
local onePass=v
v=strip(1830,8,90)
assert(v.status=='approved' and v.lidar.overlap_panels>=4 and v.lidar.strip_spread<=0.10,tostring(v.reason))
assert(v.calibration_id=='field-v1' and v.quote and v.nav.mode=='gnss')
local stripView=v
local stripSave=GSA.codec.decode(navAccount['gsa.contract.lsia-underpass-strips.v1'])
assert(stripSave.data.pose_source=='integrated')
local maxTrajectorySigma=0
for _,row in ipairs(stripSave.data.trajectory) do maxTrajectorySigma=math.max(maxTrajectorySigma,row[9]/1000) end
assert(maxTrajectorySigma>0.05)
assert(act('status').message:find('Strip agreement on',1,true))
-- Export writes the processed cloud inside the resource; failures are reported.
local files={}
function getAccountName() return 'surveyor one' end
function fileCreate(path) if path:find('fail',1,true) then return false end;local f={path=path,data={}};files[path]=f;return f end
function fileWrite(f,text) f.data[#f.data+1]=text;return #text end
function fileClose(f) f.closed=true;return true end
v=act('export')
local exported=files['exports/lsia-underpass-strips-surveyor_one.ply']
assert(exported and exported.closed and v.message:find('Exported',1,true) and v.message:find('field-v1',1,true))
local ply=table.concat(exported.data)
assert(ply:find('^ply\nformat ascii 1.0\n') and ply:find('element vertex '..tonumber(v.message:match('Exported (%d+)')),1,true))
function getAccountName() return 'fail' end
v=act('export');assert(v.message:find('Could not write',1,true))
v=act('deliver')
assert(v.settled and v.payment==stripView.quote.payment and v.stars==stripView.quote.stars and v.balance==stripView.balance+v.payment)
balance=v.balance
print(string.format('PASS underpass handlers: integrated trajectory (sigma up to %.3f m), one pass has no overlap, return pass agrees (strips %.3f m on %d panels), %d stars delivered',
    maxTrajectorySigma,stripView.lidar.strip_spread,stripView.lidar.overlap_panels,v.stars))

-- Pavement inspection through the real handlers, processed with field-v1.
v=send('accept','lsia-apron-pavement')
assert(v.contract.id=='lsia-apron-pavement' and v.site.name=='LS airport south runway')
inCar=false;a.x,a.y,a.z=1800,-2593,13
v=act('start')
assert(v.active and #v.targets==8 and v.targets[1].kind=='square' and v.targets[1].z==12 and v.pavement) -- anchor 13, road 1 m below
for _,t in ipairs(v.targets) do assert(t.depth==nil and t.defect==nil) end -- reference pits never sent
inCar=true;car.y,car.z=-2593,12.6 -- body origin 0.6 m above the road
v=pass('x',1772,1828,8,270)
assert(v.status=='rejected' and v.reason=='coverage_limit' and v.targets[1].spacing>0.25,tostring(v.reason))
v=act('discard');v=act('discard');assert(v.lidar.returns==0)
v=pass('x',1772,1828,4,270)
assert(v.status=='approved' and v.area_m2==8 and v.calibration_id=='field-v1' and v.rmse<0.005,tostring(v.reason))
local pits=0
for _,t in ipairs(v.targets) do if t.detected then pits=pits+1;assert(t.depth>0.02 and t.depth<0.09) end end
assert(pits==5)
local paveView=v
assert(act('status').message:find('no defect',1,true))
v=act('deliver');assert(v.settled and v.payment==paveView.quote.payment and v.stars==paveView.quote.stars)

-- Fog and dark facades: the centre line misses the dark side; closer passes it.
v=send('accept','sf-fog-warehouses')
assert(v.contract.id=='sf-fog-warehouses' and v.site.name=='San Fierro docks')
inCar=false;a.x,a.y,a.z=-1700,40,8
v=act('start')
assert(v.active and v.fog and v.fog.visibility_m==40 and #v.targets==10)
local darkTargets=0
for _,t in ipairs(v.targets) do if t.material=='dark' then darkTargets=darkTargets+1 end end
assert(darkTargets==5)
inCar=true;car.y,car.z=40,7.6
v=pass('x',-1726,-1674,6,270)
assert(v.status=='rejected' and v.reason=='coverage_limit',tostring(v.reason))
for _,t in ipairs(v.targets) do assert((t.count==0)==(t.material=='dark'),t.id..' '..t.count) end
local fogGap=v
car.y=44
v=pass('x',-1726,-1674,6,270)
assert(v.status=='approved' and v.area_m2==40,tostring(v.reason)..' '..tostring(v.area_m2))
local fogView=v
v=act('deliver');assert(v.settled and v.payment==fogView.quote.payment)
print(string.format('PASS fog handlers: centre line sees only the concrete side (%d m2), 4 m toward the dark side covers all 40 m2, %d stars',
    fogGap.area_m2,v.stars))

-- PPK: autonomous live fixes, a base on the survey mark, post-processing.
v=send('accept','fc-ppk-storefronts')
assert(v.contract.id=='fc-ppk-storefronts' and v.site.name=='Fort Carson main street')
inCar=false;speed=0;a.x,a.y,a.z=-180,1140,20
v=act('start')
assert(v.active and v.ppk and v.ppk.x==-210 and v.ppk.y==1135 and v.ppk.z==19 and not v.ppk.base and not v.ppk.owned)
local ppkUnowned=v
v=act('base');assert(v.message:find('Buy it on the contract board',1,true))
local beforeBase=v.balance
v=send('buy','gnss-base');assert(owned(v,'gnss-base') and v.balance==beforeBase-1200 and v.ppk.owned)
local ppkReady=v
v=act('base');assert(v.message:find('survey mark is 30 m away',1,true) and not v.ppk.base)
inCar=true;car.x,car.y,car.z=-210,1135,19.6
v=act('base');assert(v.message:find('on foot',1,true))
inCar=false;a.x,a.y=-209,1135.5
v=act('base');assert(v.message:find('logging on the survey mark',1,true) and v.ppk.base)
local baseSave=GSA.codec.decode(a.account['gsa.contract.fc-ppk-storefronts.v1'])
assert(baseSave.data.base and baseSave.data.base.start_ms==baseSave.data.base.last_ms)
v=act('base');assert(v.message:find('already logging',1,true))
-- Drive one pass down the street: live poses are about a metre off and too
-- uncertain; the raw log is reprocessed against the base after the pass.
inCar=true;car.x,car.y,car.z=-250,1140,19.6;a.x,a.y=car.x,car.y
speed,yaw=0,270
for _=1,6 do clock=clock+200;timer() end
v=act('status');assert(v.nav.mode=='autonomous' and v.nav.sigma_m>0.3)
speed=8
v=act('capture');assert(v.lidar.scanning)
local scanningPPK
while car.x<-110 do
    clock=clock+200;car.x=car.x+speed*0.2;a.x=car.x;timer()
    local view=snapshots[#snapshots].view
    if view.lidar and view.lidar.scanning and view.lidar.returns>0 then scanningPPK=view end
end
assert(scanningPPK and not scanningPPK.ppk.processed and (scanningPPK.lidar.uncertain or 0)>0)
v=act('capture');assert(not v.lidar.scanning)
assert(v.ppk.processed and v.ppk.paired>=5 and v.ppk.unpaired==0 and v.status=='approved' and v.area_m2==32,
    tostring(v.reason)..' '..tostring(v.ppk.paired))
local ppkView=v
assert(act('status').message:find('After PPK: QC approved',1,true))
-- The save holds the raw log and the base; a reload processes identically.
local ppkSave=GSA.codec.decode(a.account['gsa.contract.fc-ppk-storefronts.v1'])
assert(#ppkSave.data.raw==#ppkSave.data.trajectory and ppkSave.data.base.last_ms>ppkSave.data.base.start_ms)
local ppkRefs={}
for _,panel in ipairs(GSA.contracts.get('fc-ppk-storefronts').panels) do
    local o=panel.offset
    ppkRefs[panel.id]=GSA.science.from_engine({ppkSave.anchor[1]+o[1],ppkSave.anchor[2]+o[2],ppkSave.anchor[3]+o[3]})
end
local restored=GSA.lidar.restore(GSA.codec.encode(ppkSave.data))
local live=GSA.lidar.evaluate(GSA.lidar.process(restored),ppkRefs)
assert(live.status~='approved')
local again=GSA.lidar.evaluate(GSA.lidar.process((GSA.ppk.session(restored,restored.base))),ppkRefs)
assert(again.status=='approved')
v=act('deliver');assert(v.settled and v.payment==ppkView.quote.payment and v.stars==ppkView.quote.stars)
print(string.format('PASS PPK handlers: base on the mark (on foot, owned), live QC %s, %d fixes corrected after the pass, %d stars; reload identical',
    live.reason or live.status,ppkView.ppk.paired,v.stars))

-- Exercise the actual client draw handler with the server snapshots above.
-- A hollow cell has a 4x4 inset. Its position encodes west/east and lower/upper.
localPlayer=a
function guiGetScreenSize() return 1280,720 end
function getScreenFromWorldPosition() return nil end
function tocolor(r,g,b,alpha) return {r,g,b,alpha} end
local holes,cells,labels
function dxDrawRectangle(x,y,w,h)
    if w==8 and h==8 then cells[#cells+1]={x=x,y=y} end
    if w==4 and h==4 then holes[#holes+1]={x=x,y=y} end
end
function dxDrawText(label) labels[#labels+1]=label end
function dxDrawLine3D() end
local binds,chat,sent={}, {}, {}
function getKeyBoundToCommand(command) return binds[command] end
local keyFunctions={}
function bindKey(k,state,command)
    assert(state=='down')
    if type(command)=='function' then keyFunctions[k]=command else binds[command]=k end
end
function unbindKey(k,state,fn) assert(keyFunctions[k]==fn);keyFunctions[k]=nil end
local blips={}
function createBlip(x,y,z,icon) local b={x=x,y=y,icon=icon};blips[b]=true;return b end
function destroyElement(b) assert(blips[b]);blips[b]=nil end
function outputChatBox(text) chat[#chat+1]=text end
local sentArgs={}
function triggerServerEvent(name,element,action,argument) sent[#sent+1]=action;sentArgs[#sent]=argument end
local fogDistance
function setFogDistance(d) fogDistance=d end
function resetFogDistance() fogDistance='reset' end
dofile(resource..'/client/main.lua')
local function render(view)
    source=resourceRoot
    handlers['gsa:surveySnapshot'](view)
    source=nil
    holes,cells,labels={},{},{}
    handlers.onClientRender()
    return table.concat(labels,'\n')
end
assert(render(gap):find('Make a wider pass',1,true))
assert(#cells==12 and #holes==6)
table.sort(cells,function(a,b)
    if a.y==b.y then return a.x<b.x end
    return a.y<b.y
end)
for index,cell in ipairs(cells) do
    local inset=false
    for _,hole in ipairs(holes) do
        if hole.x>cell.x and hole.x<cell.x+8 and hole.y>cell.y and hole.y<cell.y+8 then inset=true end
    end
    assert(inset==((index-1)%4<2),'only the upper row of each panel should be hollow')
end
assert(render(full):find('Deliver product',1,true) and #cells==12 and #holes==0)
assert(render(widePass):find('Wide (L)',1,true))
local oldView={}
for k,v in pairs(full) do oldView[k]=v end
oldView.coverage_required=false
local legacyText=render(oldView)
assert(legacyText:find('Legacy training',1,true) and not legacyText:find('/4 cells',1,true))
print('PASS client draw calls: upper gaps hollow, completed coverage, legacy display')

-- Default keys avoid MTA's console and stock play gamemode keys; rebinding is honoured.
binds={gsa_capture='mouse2'}
handlers.onClientResourceStart()
assert(sent[#sent]=='sync' and binds.gsa_capture=='mouse2')
local reserved={F1=1,F2=1,F3=1,F7=1,F8=1,F9=1,F11=1,F12=1,b=1,j=1,t=1,y=1,tab=1}
local used={}
for command,k in pairs(binds) do
    assert(not reserved[k],command..' uses reserved key '..k)
    assert(not used[k],'duplicate key '..k);used[k]=true
end
assert(binds.gsa_hud=='F4' and binds.gsa_deliver=='F10' and binds.gsa_auto=='k')
assert(chat[#chat]:find('MOUSE2 Capture',1,true) and chat[#chat]:find('F10 Deliver',1,true))
local hud=render(full)
assert(hud:find('MOUSE2 Capture | F6 QC | F10 Deliver',1,true) and hud:find('F10  Deliver product',1,true))
commands.gsa_capture();assert(sent[#sent]=='capture')
binds.gsa_lens='n'
assert(render(widePass):find('Wide (N)',1,true))
local wastedView={}
for k,v in pairs(gap) do wastedView[k]=v end
wastedView.wasted=true
assert(render(wastedView):find('Respawn to resume',1,true))
print('PASS client controls: rebindable commands, non-conflicting defaults, HUD shows bound keys')

-- Contract board: arrows move, the start key accepts or buys; the site gets one blip.
local function snapshot(view) source=resourceRoot;handlers['gsa:surveySnapshot'](view);source=nil end
snapshot(siteView)
local blipCount=0;for b in pairs(blips) do blipCount=blipCount+1;assert(b.x==1750 and b.y==-2550) end
assert(blipCount==1)
snapshot(siteView);blipCount=0;for _ in pairs(blips) do blipCount=blipCount+1 end;assert(blipCount==1)
holes,cells,labels={},{},{};handlers.onClientRender()
local idle=table.concat(labels,'\n')
assert(idle:find('LS airport hangar row | Los Santos International',1,true) and idle:find('I  Contracts',1,true))
commands.gsa_board()
assert(keyFunctions.arrow_u and keyFunctions.arrow_d and sent[#sent]=='sync')
keyFunctions.arrow_d();keyFunctions.arrow_d()
commands.gsa_start();assert(sent[#sent]=='accept' and sentArgs[#sent]=='verdant-street-pair')
keyFunctions.arrow_u();keyFunctions.arrow_u();keyFunctions.arrow_u();keyFunctions.arrow_u();keyFunctions.arrow_u();keyFunctions.arrow_u()
commands.gsa_start();assert(sent[#sent]=='buy' and sentArgs[#sent]=='wide-v1')
holes,cells,labels={},{},{};handlers.onClientRender()
local boardText=table.concat(labels,'\n')
assert(boardText:find('CONTRACT BOARD',1,true) and boardText:find('Balance 100 Coords',1,true))
assert(boardText:find('Wide lens',1,true) and boardText:find('locked',1,true) and #cells==0)
assert(boardText:find('Variant: hazardous (/gsacalm to switch)',1,true))
commands.gsa_board()
assert(not keyFunctions.arrow_u and not keyFunctions.arrow_d)
commands.gsa_start();assert(sent[#sent]=='start')
snapshot(verdantView)
assert(next(blips)==nil)
local sixPanels=render(verdantView)
-- Calm variant: no hazard zone is drawn and no hold is shown.
assert(not sixPanels:find('hold short',1,true))
assert(#cells==24 and #holes==0 and sixPanels:find('faces north',1,true) and sixPanels:find('6/6 reconstructed',1,true))
local navText=render(integratedView)
assert(navText:find('Pose: GNSS + IMU/DMI',1,true) and navText:find('SF AIRPORT OVERPASS CORRIDOR',1,true))
local lost={}
for k,val in pairs(integratedView) do lost[k]=val end
lost.settled=false;lost.nav={mode='dead_reckoning',sigma_m=0.4,limit_m=0.15}
navText=render(lost)
assert(navText:find('GNSS OUTAGE: dead reckoning 0.40 m',1,true) and navText:find('drive back into GNSS coverage',1,true))
-- World overlays: 4 edges per panel cell plus a facing tick, 12 per obstruction box,
-- 12 per outage zone (two rectangles and four posts). Gaps and coverage differ in colour.
local lines={}
function dxDrawLine3D(x1,y1,z1,x2,y2,z2,color,width) lines[#lines+1]={x1,y1,z1,x2,y2,z2,color=color} end
a.x,a.y,a.z=verdantView.anchor[1],verdantView.anchor[2],verdantView.anchor[3]
render(verdantView)
assert(#lines==6*(16+1),#lines)
-- The south-row panels face north: their facing tick points north.
local ticks=0
for _,l in ipairs(lines) do if l[5]-l[2]==1 then ticks=ticks+1 end end
assert(ticks==3)
lines={}
a.x,a.y,a.z=gap.anchor[1],gap.anchor[2],gap.anchor[3]
render(gap) -- training: three panels and the virtual obstruction box
assert(#lines==3*17+12)
local gapColors={}
for _,l in ipairs(lines) do gapColors[table.concat(l.color,',')]=true end
assert(gapColors['105,230,160,220'] and gapColors['255,190,90,220'] and gapColors['240,90,80,200'])
lines={}
a.x,a.y,a.z=integratedView.anchor[1],integratedView.anchor[2],integratedView.anchor[3]
render(integratedView)
assert(#lines==6*17+12)
a.x=a.x+500;lines={}
render(integratedView);assert(#lines==0) -- far away: nothing drawn
-- LiDAR HUD: twelve compact panel rows fit a 720p screen; points are drawn as ticks.
local lidarText=render(lidarView)
assert(#cells==48 and #holes==0)
for _,cell in ipairs(cells) do assert(cell.y>0 and cell.y<720) end
assert(lidarText:find('Profiler: off',1,true) and lidarText:find('m (nominal)',1,true) and lidarText:find('Deliver product',1,true))
-- The SCI-04 quote is shown before delivery.
assert(lidarText:find(string.format('%d stars | %d C',lidarView.quote.stars,lidarView.quote.payment),1,true))
assert(lidarText:find('MAIN-N1  Dense',1,true) and lidarText:find('faces east',1,true) and lidarText:find('PROFILER OFF',1,true))
local thin={}
for k,val in pairs(lidarView) do thin[k]=val end
thin.status,thin.reason='rejected','coverage_limit'
thin.lidar={scanning=true,owned=true,returns=10,lines=2,dropped=0,capacity=4000,min_density=8,speed_hint=11,line_hz=20}
thin.platform='car'
assert(render(thin):find('Drive below 39 km/h',1,true))
lines={}
a.x,a.y,a.z=lidarView.anchor[1],lidarView.anchor[2],lidarView.anchor[3]
render(lidarView)
assert(#lines==12*17+#lidarView.points,#lines)
-- Calibration HUD: passes, held-out residual, fitted control panels, guidance.
local calText=render(calibrationView)
assert(calText:find('3 passes (need 3)',1,true) and calText:find('held-out',1,true) and calText:find('Fitted',1,true))
assert(calText:find('faces south-east',1,true) and calText:find('Deliver product',1,true))
local flat={}
for k,val in pairs(calibrationView) do flat[k]=val end
flat.status,flat.reason,flat.rmse='rejected','unobservable',nil
flat.calibration={passes=3,min_passes=3,weak={'lever_forward','time_offset'},nominal_rmse=0.05,limit=0.02}
flat.platform='car'
assert(render(flat):find('Cannot separate lever_forward / time_offset',1,true))
flat.status,flat.reason='insufficient','need_passes';flat.calibration.passes=2
assert(render(flat):find('Pass 2 done',1,true))
lines={}
a.x,a.y,a.z=calibrationView.anchor[1],calibrationView.anchor[2],calibrationView.anchor[3]
render(calibrationView)
assert(#lines==10*17+#calibrationView.points)
-- Angled panels: the facing tick of a south-east panel points south-east.
local diagonal=0
for _,l in ipairs(lines) do
    if table.concat(l.color,',')=='105,215,245,200' and math.abs(l[4]-l[1]-math.sqrt(0.5))<1e-9
        and math.abs(l[5]-l[2]+math.sqrt(0.5))<1e-9 then diagonal=diagonal+1 end
end
assert(diagonal==2) -- cal-n1 and cal-n4
-- Hazardous variant: the hold is the guide line and the exposed zone is outlined.
local function hazardLines()
    local n=0
    for _,l in ipairs(lines) do if table.concat(l.color,',')=='255,120,60,170' then n=n+1 end end
    return n
end
lines={}
a.x,a.y,a.z=holdView.anchor[1],holdView.anchor[2],holdView.anchor[3]
local holdText=render(holdView)
assert(holdText:find('Airport security stops you for a permit check. Wait 10 s.',1,true),holdText)
assert(hazardLines()==4)
lines={}
local calmHold={};for k,val in pairs(holdView) do calmHold[k]=val end
calmHold.calm=true;render(calmHold);assert(hazardLines()==0)
-- Pavement HUD: squares on the road, measured pits crossed, inventory rows.
lines={}
a.x,a.y,a.z=paveView.anchor[1],paveView.anchor[2],paveView.anchor[3]
local paveText=render(paveView)
assert(paveText:find('Squares sampled: 8/8',1,true) and paveText:find('depth RMSE 0.00',1,true) and paveText:find('(field-v1)',1,true))
assert(paveText:find('SQ-2  Sound',1,true) and paveText:find('SQ%-4  Pit [78]%.%d cm') and paveText:find('lines, 0.',1,true))
local crosses,outlines=0,0
for _,l in ipairs(lines) do
    local col=table.concat(l.color,',')
    if col=='240,90,80,220' then crosses=crosses+1 end
    if col=='105,230,160,220' and l[3]==12.05 and l[6]==12.05 then outlines=outlines+1 end
end
assert(crosses==10 and outlines==32,crosses..' '..outlines)
local thin={};for k,val in pairs(paveView) do thin[k]=val end
thin.status,thin.reason,thin.quote='rejected','coverage_limit',nil
assert(render(thin):find('Thin squares: drive over them below 18 km/h',1,true))
thin.reason='false_defect'
assert(render(thin):find('Calibrate the profiler first',1,true))
-- Fog HUD: engine fog follows the contract, dark facades labelled, guidance.
local fogText=render(fogGap)
assert(fogDistance==40 and fogText:find('DOCK-N1  No returns | faces N',1,true)==nil and fogText:find('| dark',1,true))
assert(fogText:find('Fog swallows echoes from dark walls',1,true))
render(paveView);assert(fogDistance=='reset')
render(fogView);assert(fogDistance==40)
handlers.onClientResourceStop();assert(fogDistance=='reset')
-- PPK HUD: guidance before the base, during and after the pass; the mark.
a.x,a.y,a.z=ppkReady.ppk.x,ppkReady.ppk.y,ppkReady.ppk.z
assert(render(ppkUnowned):find('Buy the portable GNSS base',1,true))
assert(render(ppkReady):find('Walk to the survey mark',1,true))
lines={}
local scanText=render(scanningPPK)
assert(scanText:find('pose autonomous GNSS',1,true) and scanText:find('georeferenced by PPK after the pass',1,true))
local tripod=0
for _,l in ipairs(lines) do if table.concat(l.color,',')=='105,215,245,220' then tripod=tripod+1 end end
assert(tripod==5) -- two arms of the cross and three tripod legs
assert(render(ppkView):find('PPK %d+/%d+ fixes'))
-- Underpass HUD: pose source and uncertainty, strip agreement, drift guidance.
local stripText=render(stripView)
assert(stripText:find('pose GNSS 0.0',1,true) and stripText:find('strips 0.0',1,true) and stripText:find('Deliver product',1,true))
local oneText=render(onePass)
assert(oneText:find('overlap 0/4',1,true) or oneText:find('unusable',1,true),oneText)
local drift={}
for k,val in pairs(onePass) do drift[k]=val end
drift.lidar={};for k,val in pairs(onePass.lidar) do drift.lidar[k]=val end
drift.status,drift.reason,drift.lidar.uncertain='rejected','overlap_limit',0
assert(render(drift):find('Too little overlap: drive another pass below 32 km/h',1,true))
drift.reason,drift.lidar.uncertain='coverage_limit',120
local driftText=render(drift)
assert(driftText:find('120 unusable',1,true) and driftText:find('cross the outage without slowing',1,true))
drift.lidar.scanning=true;drift.nav={mode='dead_reckoning',sigma_m=0.12,limit_m=0.09}
driftText=render(drift)
assert(driftText:find('pose OUTAGE 0.12 m',1,true) and driftText:find('Pose past 9 cm',1,true))
print('PASS client board and world overlays: site blip, navigation, accept and buy requests, six-panel HUD, panel cells, obstruction boxes, outage zone, distance culling, LiDAR, calibration, underpass, pavement and fog HUD, angled panels')
