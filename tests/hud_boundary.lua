-- MTA API doubles: exercise event ownership, throttle, private snapshots and lifecycle.
local resource=assert(arg[1])
for _,p in ipairs({'codec','science','navigation','calibration','camera','platform','quality','fleet','facades'}) do dofile(resource..'/core/'..p..'.lua') end
local handlers,commands,snapshots={}, {}, {}
root={};resourceRoot={}
local a,b={player=true,x=0,y=0,z=0},{player=true,x=50,y=50,z=0}
local clock=1000
local function checkpointRMSE(view)
    return view.rmse and math.abs(view.rmse-0.03)<1e-6
end
function addCommandHandler(name,fn) commands[name]=fn end
function addEvent() end
function addEventHandler(name,element,fn) handlers[name]=fn end
function isElement(p) return type(p)=='table' and (p.player==true or p.vehicle==true) end
function getElementType(el) return el and el.vehicle and 'vehicle' or 'player' end
function getPlayerAccount(p) return p.account end
function isGuestAccount() return false end
function getAccountData() return false end
function setAccountData() return true end
function getPedOccupiedVehicle() return false end
function isPedDead(p) return p.dead==true end
function getElementVelocity() return 0,0,0 end
local timers={}
function setTimer(fn,ms) if ms then timers[ms]=fn end; timer=fn end
function getElementPosition(p) return p.x,p.y,p.z end
function getElementDimension(p) return p.dimension or 0 end
function getElementInterior(p) return p.interior or 0 end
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
for _,t in ipairs(snapshots[#snapshots].view.targets) do assert(t.diagnostic=='single_view') end
a.x=4;clock=clock+500;event(a,resourceRoot,'capture')
assert(snapshots[#snapshots].view.reconstructed==3)
for _,t in ipairs(snapshots[#snapshots].view.targets) do assert(t.diagnostic=='reconstructed') end
assert(checkpointRMSE(snapshots[#snapshots].view))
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
local car={vehicle=true,x=0,y=0,z=0}
local account={}
local accountKey='gsa.facade.training.v1'
a.x,a.y,a.z=0,0,0
a.account=account
function getPedOccupiedVehicle(p) return p==a and car or false end
function getVehicleOccupant(v,seat) assert(v==car and seat==0);return a end
function getVehicleType(v) assert(v==car);return 'Automobile' end
local pitch,roll=0,0
function getElementRotation(v,order) assert(v==car and order=='ZXY');return pitch,roll,270 end
local speed=3
function getElementVelocity(v) assert(v==car);return speed/50,0,0 end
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
failSave=true
local refusedStart=act('start')
assert(not refusedStart.active and refusedStart.message:find('Save failed',1,true))
assert(account[accountKey]==nil)
failSave=false
local started=act('start')
assert(started.active and started.total==0 and account[accountKey])
a.x,a.y,a.z=50,60,7
a.dimension,a.interior=7,5
local resumedStart=reconnect()
assert(resumedStart.total==0 and table.concat(resumedStart.anchor,',')==table.concat(started.anchor,','))
assert(resumedStart.dimension==started.dimension and resumedStart.interior==started.interior)
a.x,a.y,a.z=0,0,0
a.dimension,a.interior=0,0
print('PASS contract start: failed save can be retried; empty log restores the original world and anchor')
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

-- A second, wider pass triggers an exposure at a 3 m sampling interval.
local function runWidePass()
    car.x,car.y=-3,0
    assert(act('auto').auto)
    timer()
    for i=1,5 do
        clock=clock+200
        car.x=-3+0.6*i
        timer()
    end
    return snapshots[#snapshots].view
end
local closePassSave=account['gsa.facade.training.v1']
failSave=true
local rejected=runWidePass()
assert(rejected.message:find('Save failed',1,true),'auto exposure did not report the rejected save')
assert(not rejected.auto and rejected.total==gap.total and rejected.area_m2==6)
assert(rejected.reason=='coverage_limit' and account['gsa.facade.training.v1']==closePassSave)
local recovered=reconnect()
assert(recovered.total==gap.total and recovered.area_m2==6 and not recovered.auto)
failSave=false
local full=runWidePass()
assert(full.auto and full.total==gap.total+3 and full.area_m2==12 and full.status=='approved')
for _,target in ipairs(full.targets) do assert(table.concat(target.cells,',')=='1,2,3,4') end

failSave=true
local failed=act('deliver')
assert(not failed.settled and failed.payment==0)
failSave=false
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
assert(widePass.area_m2==12 and widePass.status=='approved' and checkpointRMSE(widePass))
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
assert(inclined.reconstructed==3 and checkpointRMSE(inclined) and inclined.status=='approved')
local inclinedSave=GSA.codec.decode(a.account['gsa.facade.training.v1'])
for _,o in ipairs(inclinedSave.data.observations) do
    assert(#o.camera_to_enu_xyzw==4 and o.heading==nil)
end
local restoredInclined=reconnect()
assert(restoredInclined.reconstructed==3 and checkpointRMSE(restoredInclined))
assert(act('deliver').payment==400)
print('PASS two differently tilted vehicle captures, unavailable attitude, reload and delivery')

-- Death interrupts acquisition without discarding committed observations.
a.account={}
source=a;handlers.onPlayerLogin();source=nil
act('start')
local emptySave=a.account[accountKey]
car.x,car.y,pitch,roll=-3,0,0,0
failSave=true
local refused=act('capture')
assert(refused.total==0 and refused.message:find('Save failed',1,true))
assert(a.account[accountKey]==emptySave)
failSave=false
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

-- A full log of shots from one position can be cleared and recollected.
a.account={}
source=a;handlers.onPlayerLogin();source=nil
act('start')
assert(act('lens').lens=='Wide')
car.x,car.y=0,0
for _=1,39 do act('capture') end
assert(act('auto').auto)
local capped=act('capture')
assert(capped.total==120 and capped.limit_reached and capped.reconstructed==0 and not capped.auto)
assert(act('capture').message:find('Observation log full',1,true))
assert(not act('auto').auto)
local cappedSave=a.account[accountKey]

local function recollect(...)
    clock=clock+500
    commands.gsarecollect(a,'gsarecollect',...)
    return snapshots[#snapshots].view
end
local before=#snapshots
event(a,resourceRoot,'recollect')
assert(#snapshots==before,'recollection must be confirmed through the chat command')
assert(recollect().message:find('/gsarecollect confirm',1,true))
assert(recollect('confirm','extra').total==120 and a.account[accountKey]==cappedSave)
failSave=true
local failedReset=recollect('confirm')
assert(failedReset.total==120 and failedReset.message:find('Save failed',1,true))
assert(a.account[accountKey]==cappedSave)
failSave=false
local restarted=recollect('confirm')
assert(restarted.total==0 and restarted.area_m2==0 and restarted.lens=='Wide')
assert(not restarted.limit_reached and not restarted.auto)
local restoredReset=reconnect()
assert(restoredReset.total==0 and restoredReset.lens=='Wide' and restoredReset.anchor[1]==capped.anchor[1])
assert(act('capture').total==3)
car.x=4
assert(act('capture').status=='approved')
assert(act('deliver').payment==400)
local paidSave=a.account[accountKey]
assert(recollect('confirm').settled and a.account[accountKey]==paidSave)
print('PASS recollection: full log, explicit confirmation, save rollback, restored fresh pass and protected settlement')

-- Players can relocate or start a fresh practice survey with /gsanew confirm
-- without erasing or duplicating the 400-Coords training ledger.
local function newSurvey(...)
    clock=clock+500
    commands.gsanew(a,'gsanew',...)
    return snapshots[#snapshots].view
end
local beforeNew=#snapshots
event(a,resourceRoot,'new')
assert(#snapshots==beforeNew,'relocating survey must be confirmed through the chat command')
assert(newSurvey().message:find('/gsanew confirm',1,true))
assert(newSurvey('confirm','extra').settled and a.account[accountKey]==paidSave)
a.x,a.y,a.z=25,-15,0
failSave=true
local failedNew=newSurvey('confirm')
assert(failedNew.settled and failedNew.anchor[1]==capped.anchor[1] and failedNew.message:find('Save failed',1,true))
assert(a.account[accountKey]==paidSave)
failSave=false
local moved=newSurvey('confirm')
assert(not moved.settled and moved.total==0 and moved.lens=='Wide' and moved.payment==400 and moved.paid)
assert(moved.anchor[1]==25 and moved.anchor[2]==-15)
assert(reconnect().anchor[1]==25 and snapshots[#snapshots].view.payment==400)
car.x,car.y=25,-15
assert(act('capture').total==3)
car.x=29
local practiceQc=act('capture')
assert(practiceQc.status=='approved' and practiceQc.payment==400)
local practiceDelivered=act('deliver')
assert(practiceDelivered.settled and practiceDelivered.payment==400)
assert(reconnect().payment==400 and act('deliver').payment==400)

-- Relocating an unsettled first survey before any delivery keeps first-time payout eligible.
a.account={}
source=a;handlers.onPlayerLogin();source=nil
a.x,a.y,a.z=0,0,0
assert(act('start').payment==0)
a.x,a.y,a.z=10,20,0
local movedFresh=newSurvey('confirm')
assert(movedFresh.anchor[1]==10 and movedFresh.anchor[2]==20 and movedFresh.payment==0)
car.x,car.y=10,20
assert(act('capture').total==3)
car.x=14
assert(act('capture').status=='approved')
assert(act('deliver').payment==400)
a.x,a.y,a.z=0,0,0
print('PASS survey relocation: explicit confirmation, save rollback, practice replay and single 400-Coords payout')

-- Capture guidance comes from the actual projection and blur results.
a.account={}
source=a;handlers.onPlayerLogin();source=nil
act('start')
local beforeBadViews=a.account[accountKey]
car.x,car.y=0,14
local behind=act('capture')
assert(behind.total==0 and behind.message:find('left of the vehicle',1,true))
car.x,car.y=18,0
local clipped=act('capture')
assert(clipped.total==0 and clipped.message:find('try the Wide lens',1,true))
speed=30
local fast=runWidePass()
assert(fast.total==0 and fast.auto and fast.message:find('Slow down',1,true))
assert(a.account[accountKey]==beforeBadViews)
speed=3
car.x=0
local sharp=act('capture')
assert(sharp.total==3 and sharp.message=='car: 3 accepted.')
print('PASS capture guidance: panels behind camera or outside frame, automatic blur rejection and slower retry')

car.x,car.y=30,30
local corner=act('capture')
assert(corner.training_half_width_m==30 and not corner.message:find('Return to the training area',1,true))
car.x=30.01
local outsideCapture=act('capture')
assert(outsideCapture.message=='Return to the training area.' and outsideCapture.total==corner.total)
car.x,car.y=0,0

-- Exercise the actual client draw handler with the server snapshots above.
-- A hollow cell has a 4x4 inset. Its position encodes west/east and lower/upper.
localPlayer=a
function guiGetScreenSize() return 1280,720 end
function getScreenFromWorldPosition() return nil end
function tocolor(r,g,b,alpha) return {r,g,b,alpha} end
local holes,cells,labels,lines
function dxDrawRectangle(x,y,w,h)
    if w==8 and h==8 then cells[#cells+1]={x=x,y=y} end
    if w==4 and h==4 then holes[#holes+1]={x=x,y=y} end
end
function dxDrawText(label) labels[#labels+1]=label end
function dxDrawLine(x1,y1,x2,y2,color,width)
    lines[#lines+1]={x1=x1,y1=y1,x2=x2,y2=y2,color=color,width=width}
end
local binds,chat,sent={}, {}, {}
function getKeyBoundToCommand(command) return binds[command] end
function bindKey(k,state,command) assert(state=='down' and type(command)=='string');binds[command]=k end
function outputChatBox(text) chat[#chat+1]=text end
function triggerServerEvent(name,element,action) sent[#sent+1]=action end
local blip
local playerIsElement=isElement
function isElement(element) return playerIsElement(element) or (blip~=nil and element==blip) end
function createBlip(x,y,z,icon,size,r,g,b)
    assert(not blip and icon==0 and size==2 and r==105 and g==215 and b==245)
    blip={x=x,y=y,z=z}
    return blip
end
function destroyElement(element) assert(element==blip);blip=nil end
function setElementPosition(element,x,y,z) element.x,element.y,element.z=x,y,z end
function setElementDimension(element,dimension) element.dimension=dimension end
function setElementInterior(element,interior) element.interior=interior end
dofile(resource..'/client/main.lua')
local function render(view)
    source=resourceRoot
    handlers['gsa:surveySnapshot'](view)
    source=nil
    holes,cells,labels,lines={},{},{},{}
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
local singleSnap={active=true,dimension=0,interior=0,total=3,reconstructed=0,targets={
    {id='facade-a',x=-3,y=12,z=2,count=1,complete=false,diagnostic='single_view',cells={}},
    {id='facade-b',x=0,y=12,z=2,count=1,complete=false,diagnostic='insufficient_parallax',cells={}},
    {id='facade-c',x=3,y=12,z=2,count=0,complete=false,diagnostic='no_views',cells={}}
}}
local singleHud=render(singleSnap)
assert(singleHud:find('FACADE-A  Need 2nd view',1,true))
assert(singleHud:find('FACADE-B  More parallax',1,true))
assert(singleHud:find('FACADE-C  Not captured',1,true))
assert(singleHud:find('Move sideways across the panels for parallax.',1,true))
assert(render(capped):find('Move 1+ m apart',1,true))
assert(render(full):find('3D ready',1,true))
assert(render(full):find('Deliver product',1,true) and #cells==12 and #holes==0)
assert(render(capped):find('Log full. Type /gsarecollect.',1,true))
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
assert(binds.gsa_hud=='F4' and binds.gsa_deliver=='F10' and binds.gsa_auto=='k' and binds.gsa_pose=='p')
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

car.x,car.y=30,30
assert(render(resumedStart):find('Offset: E +30.0 m  N +30.0 m',1,true))
local anchorBlip=assert(blip)
assert(anchorBlip.x==resumedStart.anchor[1] and anchorBlip.y==resumedStart.anchor[2]
    and anchorBlip.z==resumedStart.anchor[3])
car.x,car.y=30.01,40
local distant=render(resumedStart)
assert(distant:find('Return to the training area.',1,true))
assert(distant:find('Anchor: 50 m away | cyan map marker',1,true) and blip==anchorBlip)
assert(render(full):find('Deliver product',1,true), 'delivery is available from outside the capture area')

a.dimension=7
handlers.onClientElementDimensionChange(0,7)
assert(not blip and render(resumedStart):find('Return to original interior',1,true))
a.dimension=0
handlers.onClientElementDimensionChange(7,0)
assert(blip)
a.interior=5
handlers.onClientElementInteriorChange(0,5)
assert(not blip)
a.interior=0
handlers.onClientElementInteriorChange(5,0)
assert(blip)
commands.gsa_hud()
assert(not blip)
commands.gsa_hud()
assert(blip)
render(delivered)
assert(not blip)
render(resumedStart)
assert(blip)
render({active=false})
assert(not blip)
print('PASS training waypoint: restored anchor, square boundary, live distance, HUD and world transitions')

-- Project 2x2 m panel cell outlines (covered vs hollow) and the virtual obstruction box.
assert(#gap.occluders==1 and gap.occluders[1].min[1]==5.5 and gap.occluders[1].max[1]==6.5)
a.x,a.y,a.z=0,-2,2
a.dimension,a.interior=0,0
function getScreenFromWorldPosition(wx,wy,wz)
    local dy=wy-a.y
    if dy<=0.1 then return nil end
    return 640+500*(wx-a.x)/dy,360-500*(wz-a.z)/dy
end
local worldText=render(gap)
assert(worldText:find('virtual obstruction',1,true))
assert(#lines==60)
local greenLines,amberLines=0,0
for _,line in ipairs(lines) do
    if line.color[2]==230 then greenLines=greenLines+1
    elseif line.color[2]==190 then amberLines=amberLines+1 end
end
assert(greenLines==24 and amberLines==36)
render(delivered)
assert(#lines==48)
a.dimension=7
render(gap)
assert(#lines==0)
a.dimension=0
function getScreenFromWorldPosition() return nil end
print('PASS world overlay: 12 panel cell outlines (covered/gap) and virtual obstruction wireframe')

-- Toggle GNSS/IMU noisy pose provider via /gsapose or remote pose action.
a.account={}
source=a;handlers.onPlayerLogin();source=nil
car.x,car.y,pitch,roll=0,0,0,0
assert(act('start').pose_source=='ideal')
failSave=true
assert(act('pose').pose_source=='ideal')
failSave=false
local imuMode=act('pose')
assert(imuMode.pose_source=='gnss_imu')
assert(reconnect().pose_source=='gnss_imu')
car.x,car.y=0,0
speed=3
assert(act('auto').auto)
timers[200]()
for i=1,12 do
    clock=clock+200
    car.x=car.x+0.6
    timers[200]()
end
assert(snapshots[#snapshots].view.total==6)
assert(act('status').pose_sigma_m~=nil)
assert(not act('auto').auto)
local imuQc=act('status')
assert(imuQc.total==6 and imuQc.reconstructed==3 and imuQc.status=='approved')
assert(imuQc.rmse<0.10 and math.abs(imuQc.rmse-0.03)>1e-6,'gnss_imu mode must use noisy estimated pose, not exact ideal pose')
local imuSave=GSA.codec.decode(a.account[accountKey])
for _,o in ipairs(imuSave.data.observations) do
    assert(o.camera.pose_source=='gnss_imu')
end
assert(act('deliver').payment==400)
assert(act('pose').pose_source=='gnss_imu') -- settled survey is read-only
local imuHud=render(imuQc)
assert(imuHud:find('GNSS/IMU pose ~',1,true) and imuHud:find('(P)',1,true))
assert(render(full):find('ideal pose (P)',1,true))
print('PASS pose mode toggle: GNSS/IMU noisy pose pass, non-exact RMSE, save/reload and HUD status')

-- Vehicle collision disturbs the server-only physical mount; /gsacalibrate aligns estimated mount.
a.account={}
source=a;handlers.onPlayerLogin();source=nil
car.x,car.y,pitch,roll=0,0,0,0
speed=3
assert(not act('start').mount_disturbed and snapshots[#snapshots].view.mount_revision==1)
local impactChat, originalChat = {}, outputChatBox
function outputChatBox(message, player)
    impactChat[#impactChat+1] = {message=message, player=player}
end
local beforeImpact = a.account[accountKey]
local beforeImpactSnapshots = #snapshots
source=car;handlers.onVehicleDamage(30);source=nil -- below threshold
assert(#impactChat==0 and #snapshots==beforeImpactSnapshots and a.account[accountKey]==beforeImpact)
assert(not snapshots[#snapshots].view.mount_disturbed)
failSave=true
source=car;handlers.onVehicleDamage(140);source=nil
failSave=false
assert(#impactChat==1 and impactChat[1].player==a and impactChat[1].message:find('impact mount shift discarded',1,true))
assert(not impactChat[1].message:find('Arnaldo',1,true)
    and #snapshots==beforeImpactSnapshots and a.account[accountKey]==beforeImpact)
source=car;handlers.onVehicleDamage(140);source=nil
assert(#impactChat==2 and impactChat[2].player==a and snapshots[#snapshots].p==a
    and #snapshots==beforeImpactSnapshots+1 and a.account[accountKey]~=beforeImpact)
local advice=impactChat[2].message
assert(advice:find('Arnaldo: That hit shifted the training camera mount.',1,true)
    and advice:find('run /gsacalibrate before taking more photos',1,true)
    and advice:find('Retake affected views.',1,true))
assert(snapshots[#snapshots].view.message==advice:sub(#'[GSA MMS] '+1))
outputChatBox=originalChat
local disturbed=snapshots[#snapshots].view
assert(disturbed.mount_disturbed and disturbed.mount_revision==1 and disturbed.mount==nil)
assert(render(disturbed):find('Mount disturbed. Stop and type /gsacalibrate.',1,true))

clock=clock+500;commands.gsacalibrate(a)
assert(snapshots[#snapshots].view.mount_disturbed,'must stop before calibrating')
assert(snapshots[#snapshots].view.message:find('Stop the vehicle',1,true))
speed=0
local disturbedSave=a.account[accountKey]
car.x=1000
clock=clock+500;commands.gsacalibrate(a)
assert(snapshots[#snapshots].view.mount_disturbed and a.account[accountKey]==disturbedSave)
assert(snapshots[#snapshots].view.message:find('Return to the training area',1,true))
car.x=0
clock=clock+500;commands.gsacalibrate(a)
local cal=snapshots[#snapshots].view
assert(not cal.mount_disturbed and cal.mount_revision==2)
assert(cal.message:find('Mount calibrated (rev 2',1,true))
local restoredCal=reconnect()
assert(not restoredCal.mount_disturbed and restoredCal.mount_revision==2)

car.x,car.y=0,0
assert(act('capture').total==3)
car.x=4
local calQc=act('capture')
assert(calQc.reconstructed==3 and calQc.status=='approved' and checkpointRMSE(calQc))
assert(act('deliver').payment==400)
print('PASS vehicle impact calibration: private Arnaldo cue after a committed shift, no truth leak, stopped in-area /gsacalibrate, reload and delivery')

-- Fleet integration: facade delivery pays the fleet ledger once; purchases are gated and persisted.
do
    local fleetKey='gsa.fleet.v1'
    local raw=assert(a.account[fleetKey],'delivery must persist fleet state')
    local F=GSA.fleet.restore(raw)
    assert(F.balance==400 and F.best_stars.facade==2)
    clock=clock+500;commands.gsabuy(a,'gsabuy','vehicle_panoramic')
    assert(a.account[fleetKey]==raw,'unaffordable purchase must not change the save')
    clock=clock+500;commands.gsabuy(a,'gsabuy','nonsense')
    assert(a.account[fleetKey]==raw)
    -- Repeat delivery and reconnect never pay the fleet twice.
    reconnect();act('deliver')
    assert(GSA.fleet.restore(a.account[fleetKey]).balance==400)
    -- Grant funds out of band, then buy; a failed save cancels the purchase.
    local rich=GSA.fleet.restore(a.account[fleetKey]);rich.balance=1000
    a.account[fleetKey]=GSA.fleet.encode(rich)
    reconnect()
    failSave=true
    clock=clock+500;commands.gsabuy(a,'gsabuy','vehicle_panoramic')
    failSave=false
    assert(GSA.fleet.restore(a.account[fleetKey]).balance==1000 and not GSA.fleet.restore(a.account[fleetKey]).owned.vehicle_panoramic)
    clock=clock+500;commands.gsabuy(a,'gsabuy','vehicle_panoramic')
    local bought=GSA.fleet.restore(a.account[fleetKey])
    assert(bought.owned.vehicle_panoramic and bought.balance==400)
    clock=clock+500;commands.gsafleet(a,'gsafleet')
    print('PASS fleet integration: delivery pays once, gated purchase, failed-save rollback and reload')
end
