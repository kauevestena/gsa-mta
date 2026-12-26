local root,path=assert(arg[1]),assert(arg[2])
dofile(root..'/core/codec.lua')
dofile(root..'/core/original_van_rig.lua')
local V,C=GSA.originalVanRig,GSA.codec
local f=assert(io.open(path,'rb'));local spec=C.decode(f:read('*a'));f:close()
assert(spec.source.revision=='1f7aa32c804eb4b7e59c6071059f27b480e4560a')
assert(spec.source.coordinator_blob=='07a165164925ec8ea8114bd7fe08dc144437b628')
local function equal(a,b) assert(C.encode(a)==C.encode(b),C.encode(a)) end
equal(V.mascot(),spec.mascot_reference)
for _,row in ipairs(spec.configuration_cases) do equal(V.configure(row.level),row) end
for _,row in ipairs(spec.fleet_cases) do assert(V.fleet(row.owned)==row.preserves_all) end
for _,row in ipairs(spec.replay_cases) do
 local before=C.encode(row)
 equal(assert(V.replay(row)),row.expected)
 assert(before==C.encode(row))
end
assert(V.configure(5.5)==nil and V.configure(-1)==nil)
assert(V.replay({distance_m=0})==nil and V.replay({distance_m=1,target_speed_mps=0})==nil)
local copy=V.mascot();copy.injured=true;assert(not V.mascot().injured)
local cmds,lines={},{}
local a,b={},{}
function isElement(x) return x==a or x==b end
function getElementType() return 'player' end
function addCommandHandler(name,fn) cmds[name]=fn end
function outputChatBox(line,player) assert(#line<=256 and (player==a or player==b));lines[#lines+1]={line,player} end
function getAccountData() error('No account reads') end
function setAccountData() error('No account writes') end
function createVehicle() error('No live spawn') end
dofile(root..'/server/van_rig_reference.lua')
local fn=assert(cmds.gsavanrig)
fn(a,'gsavanrig','en');fn(b,'gsavanrig','pt');assert(#lines==6)
for i,row in ipairs(lines) do assert(row[2]==(i<=3 and a or b)) end
assert(lines[1][1]:find('405 W',1,true) and lines[1][1]:find('33.33 kg',1,true))
assert(lines[4][1]:find('33,33 kg',1,true))
assert(lines[3][1]:find('3334',1,true) and lines[6][1]:find('3334',1,true))
fn({},'gsavanrig','en');assert(#lines==6)
print('GSA_MTA_ORIGINAL_VAN_RIG_PASS 3 2 5 4 2')
