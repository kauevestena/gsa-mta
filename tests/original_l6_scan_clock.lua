local root,path=assert(arg[1]),assert(arg[2]);dofile(root..'/core/codec.lua');dofile(root..'/core/original_l6_scan_clock.lua')
local C,L=GSA.codec,GSA.originalL6ScanClock
local f=assert(io.open(path,'rb'));local s=C.decode(f:read('*a'));f:close()
assert(s.source.optimizer_blob=='de133dfa11d7a7c1613bc44c13733163123ecfed')
for _,r in ipairs(s.schedule_cases) do
 local before=C.encode(r);local a=assert(L.schedule(r));local b=r.expected
 assert(a.render_ticks==b.render_ticks and a.scan_count==b.scan_count and a.scheduled_primary_rays==b.scheduled_primary_rays and a.expired_snapshot_epochs==b.expired_snapshot_epochs)
 assert(#a.scan_times_s==#b.scan_times_s)
 for i,t in ipairs(a.scan_times_s) do assert(math.abs(t-b.scan_times_s[i])<1e-9) end
 assert(before==C.encode(r))
end
for _,r in ipairs(s.snapshot_cases) do local a=assert(L.nearest(r.query_s,r.snapshots));assert(a.selected==r.expected.selected and a.dropped==r.expected.dropped,r.id) end
assert(L.schedule({})==nil and L.nearest(0,{{'bad',math.huge}})==nil and L.schedule({render_fps=0})==nil)
local cmds,lines={},{};local a,b={},{}
function isElement(x) return x==a or x==b end
function getElementType() return 'player' end
function addCommandHandler(name,fn) cmds[name]=fn end
function outputChatBox(line,player) assert(#line<=256 and (player==a or player==b));lines[#lines+1]={line,player} end
function getAccountData() error('No account reads') end
function setAccountData() error('No account writes') end
dofile(root..'/server/l6_scan_clock_reference.lua')
local fn=assert(cmds.gsal6clock);fn(a,'gsal6clock','en');fn(b,'gsal6clock','pt');assert(#lines==6)
for i,row in ipairs(lines) do assert(row[2]==(i<=3 and a or b)) end
assert(lines[1][1]:find('40/120/240',1,true) and lines[1][1]:find('32000',1,true) and lines[4][1]:find('32000',1,true))
fn({},'gsal6clock','en');assert(#lines==6)
print('GSA_MTA_ORIGINAL_L6_SCAN_CLOCK_PASS 8 8 3 2')
