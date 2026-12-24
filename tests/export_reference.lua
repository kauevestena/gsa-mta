local root,fixture=assert(arg[1]),assert(arg[2])
dofile(root..'/core/codec.lua')
local h=assert(io.open(fixture,'rb'));local shared=GSA.codec.decode(h:read('*a'));h:close()
assert(shared.source.original_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(shared.scope=='original_F20_planned_expansion_reference_not_export_implementation')
local p,q,v={},{},{};local command;local rows={}
function addCommandHandler(n,fn) assert(n=='gsaexportreference' and not command);command=fn end
function isElement(x) return x==p or x==q or x==v end
function getElementType(x) return x==v and 'vehicle' or 'player' end
function outputChatBox(m,who) assert(who==p or who==q);rows[#rows+1]={m,who} end
local function blocked() error('Reference accessed live data or file I/O') end
getPlayerAccount,getAccountData,setAccountData,givePlayerMoney,fileCreate,fileOpen,triggerEvent=blocked,blocked,blocked,blocked,blocked,blocked,blocked
dofile(root..'/server/export_reference.lua')
local original_open=io.open;io.open=blocked
local ref=GSA.exportReference
for i,x in ipairs(shared.geojson.examples) do
    local r=ref.example(i);assert(r and r.synthetic_world and r.H==x.local_orthometric_height_m)
    for j=1,3 do
        assert(r.enu[j]==x.local_enu_m[j])
        assert(math.abs(r.lon_lat_h[j]-x.synthetic_geojson_lon_lat_h[j])<(j==3 and 1e-6 or 1e-10))
    end
    assert(r.residual_m<shared.geojson.max_round_trip_error_m)
end
assert(ref.example(4)==nil)
command(v,'gsaexportreference','en');assert(#rows==0)
command(p,'gsaexportreference','en');assert(#rows==6 and rows[3][1]:find('-29.9991016854',1,true) and rows[3][1]:find('H 3.25',1,true))
assert(rows[6][1]:find('No exporter',1,true))
command(q,'gsaexportreference','pt');assert(#rows==12 and rows[12][2]==q and rows[12][1]:find('Sem exportador',1,true))
command(p,'gsaexportreference','bad');assert(#rows==13 and rows[13][1]:find('/gsaexportreference',1,true))
io.open=original_open
print('GSA_MTA_ORIGINAL_EXPORT_REFERENCE_PASS 3 2')
