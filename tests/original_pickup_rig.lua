local root,path=assert(arg[1]),assert(arg[2])
dofile(root..'/core/codec.lua')
dofile(root..'/core/original_pickup_rig.lua')
local P,C=GSA.originalPickupRig,GSA.codec
local f=assert(io.open(path,'rb'));local spec=C.decode(f:read('*a'));f:close()
assert(spec.source.coordinator_blob=='3c06b37badac8e786f9a6729d9e18da5a11e7a01')
for _,row in ipairs(spec.configuration_cases) do assert(C.encode(P.configure(row.level))==C.encode(row)) end
for _,row in ipairs(spec.step_cases) do
 local before=C.encode(row);local actual=assert(P.step(row))
 for k,v in pairs(row.expected) do
  if type(v)=='number' then assert(math.abs(actual[k]-v)<1e-8,row.id..':'..k)
  else assert(actual[k]==v,row.id..':'..k) end
 end
 assert(before==C.encode(row))
end
assert(P.configure(-1)==nil and P.configure(5.5)==nil and P.step({})==nil and P.step({four_wheel_drive=false,initial_speed_mps=0,dt_s=0,slope_rad=0,surface_grip=1,throttle=1})==nil)
local cmds,lines={},{};local a,b={},{}
function isElement(x) return x==a or x==b end
function getElementType() return 'player' end
function addCommandHandler(name,fn) cmds[name]=fn end
function outputChatBox(line,player) assert(#line<=256 and (player==a or player==b));lines[#lines+1]={line,player} end
function getAccountData() error('No account reads') end
function setAccountData() error('No account writes') end
function createVehicle() error('No live spawn') end
dofile(root..'/server/pickup_rig_reference.lua')
local fn=assert(cmds.gsapickuprig)
fn(a,'gsapickuprig','en');fn(b,'gsapickuprig','pt');assert(#lines==6)
for i,row in ipairs(lines) do assert(row[2]==(i<=3 and a or b)) end
assert(lines[1][1]:find('256 W',1,true) and lines[1][1]:find('27.68 kg',1,true))
assert(lines[4][1]:find('27,68 kg',1,true))
assert(lines[2][1]:find('0.126 m',1,true) and lines[5][1]:find('0,126 m',1,true))
fn({},'gsapickuprig','en');assert(#lines==6)
print('GSA_MTA_ORIGINAL_PICKUP_RIG_PASS 3 5 4 2')
