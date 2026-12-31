local root,path=assert(arg[1]),assert(arg[2]);dofile(root..'/core/codec.lua');dofile(root..'/core/original_octree_store.lua')
local C,O=GSA.codec,GSA.originalOctreeStore
local f=assert(io.open(path,'rb'));local s=C.decode(f:read('*a'));f:close()
assert(s.source.store_blob=='036ab44fb853e454438577f054226fde1667d7a3')
local function same(a,b) assert(C.encode(a)==C.encode(b)) end
for _,r in ipairs(s.chunk_cases) do local a,b=O.chunks(r.samples);same(a,r.sizes);same(b,r.bytes) end
for _,r in ipairs(s.depth16_cases) do local a,b=O.overflow(r.samples);assert(a==r.primary);same(b,r.overflow_pages) end
for _,r in ipairs(s.visual_budget_cases) do assert(O.visual_budget(r[1])==r[2]) end
for _,r in ipairs(s.scientific_box_cases) do local ids={};for _,row in ipairs(s.records) do if O.contains(row,r.min,r.max) then ids[#ids+1]=row[1] end end;same(ids,r.ids) end
local before=C.encode(s.cache_case);local results=assert(O.replay(s.cache_case));assert(before==C.encode(s.cache_case))
for i,r in ipairs(s.cache_case.steps) do local a=results[i];same(a.mru,r.mru);assert(a.resident_bytes==r.resident_bytes and a.evictions==r.evictions and a.reloads==r.reloads) end
assert(not O.chunks(-1) and not O.overflow(.5) and not O.visual_budget(0))
local cmds,lines={},{};local a,b={},{}
function isElement(x) return x==a or x==b end
function getElementType() return 'player' end
function addCommandHandler(name,fn) cmds[name]=fn end
function outputChatBox(line,player) assert(#line<=256 and (player==a or player==b));lines[#lines+1]={line,player} end
function getAccountData() error('No account reads') end
function setAccountData() error('No account writes') end
dofile(root..'/server/octree_store_reference.lua')
local fn=assert(cmds.gsacloudstore);fn(a,'gsacloudstore','en');fn(b,'gsacloudstore','pt');assert(#lines==6)
for i,row in ipairs(lines) do assert(row[2]==(i<=3 and a or b)) end
assert(lines[1][1]:find('3145728',1,true) and lines[2][1]:find('1904',1,true) and lines[5][1]:find('250000',1,true))
fn({},'gsacloudstore','en');assert(#lines==6)
print('GSA_MTA_ORIGINAL_OCTREE_STORE_PASS 5 4 3 7 3 3 2')

local pf=assert(io.open(assert(arg[3]),'rb'));local p=C.decode(pf:read('*a'));pf:close()
assert(p.source.store_blob=='80074eab942ea26537c291e07fb27ebbcad5d752')
for _,row in ipairs(p.admission_cases) do assert(O.admission(row.samples,row.budget_bytes,row.weight_bytes_decimal)==row.fits,row.id) end
for _,row in ipairs(p.revision_cases) do local before=C.encode(row);local result=assert(O.replay_admission(row));assert(before==C.encode(row));for i,s in ipairs(row.steps) do local a=result[i];assert(a.accepted==s.accepted and a.revision==s.revision and a.derived_valid==s.derived_valid);same(a.committed_ids,s.committed_ids) end end
for _,bad in ipairs({'0','01','-1','1e2','9223372036854775808','18446744073709551615'}) do assert(O.admission(0,48,bad)==nil) end
assert(O.admission(2,48,'48')==false and O.admission(0,48,'9223372036854775807')==true)
local pre=assert(cmds.gsacloudpreflight);pre(a,'gsacloudpreflight','en');pre(b,'gsacloudpreflight','pt');assert(#lines==12)
for i=7,12 do assert(lines[i][2]==(i<=9 and a or b)) end
assert(lines[7][1]:find('previous revision',1,true) and lines[11][1]:find('3145728',1,true))
pre({},'gsacloudpreflight','en');assert(#lines==12)
print('GSA_MTA_ORIGINAL_OCTREE_PREFLIGHT_PASS 8 5 6 2')
