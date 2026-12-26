local root,path=assert(arg[1]),assert(arg[2]);dofile(root..'/core/codec.lua');dofile(root..'/core/original_kombi_rig.lua')
local C,K=GSA.codec,GSA.originalKombiRig
local f=assert(io.open(path,'rb'));local spec=C.decode(f:read('*a'));f:close()
assert(spec.source.coordinator_blob=='c85745e45a21eb55b59e8eed8c7463dd26d90cb6')
local function same(a,b)
 for k,v in pairs(b) do
  if type(v)=='number' then assert(math.abs(a[k]-v)<1e-7,k)
  elseif type(v)=='table' then assert(C.encode(a[k])==C.encode(v),k)
  else assert(a[k]==v,k) end
 end
 for k in pairs(a) do assert(b[k]~=nil,k) end
end
for _,r in ipairs(spec.configuration_cases) do same(assert(K.configure(r)),r.expected) end
for _,r in ipairs(spec.storage_cases) do assert(K.units(r[1])==r[2]) end
for _,r in ipairs(spec.corridor_cases) do local before=C.encode(r);same(assert(K.replay(r)),r.expected);assert(before==C.encode(r)) end
assert(K.units(-1)==nil and K.units(0.5)==nil and K.configure({})==nil and K.replay({})==nil)
local cmds,lines={},{};local a,b={},{}
function isElement(x) return x==a or x==b end
function getElementType() return 'player' end
function addCommandHandler(name,fn) cmds[name]=fn end
function outputChatBox(line,player) assert(#line<=256 and (player==a or player==b));lines[#lines+1]={line,player} end
function getAccountData() error('No account reads') end
function setAccountData() error('No account writes') end
function createVehicle() error('No live spawn') end
dofile(root..'/server/kombi_rig_reference.lua')
local fn=assert(cmds.gsakombirig);fn(a,'gsakombirig','en');fn(b,'gsakombirig','pt');assert(#lines==6)
for i,row in ipairs(lines) do assert(row[2]==(i<=3 and a or b)) end
assert(lines[1][1]:find('232 W',1,true) and lines[4][1]:find('23,38 kg',1,true))
assert(lines[2][1]:find('3734',1,true) and lines[5][1]:find('3734',1,true))
fn({},'gsakombirig','en');assert(#lines==6)
print('GSA_MTA_ORIGINAL_KOMBI_RIG_PASS 5 7 8 4 2')
