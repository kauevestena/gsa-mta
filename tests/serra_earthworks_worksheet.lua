local resource,file=assert(arg[1]),assert(arg[2])
dofile(resource..'/core/codec.lua')
dofile(resource..'/core/serra_utility_offers.lua')
local J,E=GSA.codec,GSA.serra_utility_offers
local f=assert(io.open(file,'rb'));local fixture=J.decode(assert(f:read('*a')));assert(f:close())
assert(fixture.source_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(#fixture.offers==8 and #fixture.upload_cases==6 and #fixture.office_cases==5)
for _,e in ipairs(fixture.offers) do
    local o=assert(E.generate_earthworks(tostring(e.seed)))
    for _,k in ipairs({'id','variant','generator_area','city_area','minimum_platform_level','storage_units',
        'route_estimate_seconds','base_coords','base_xp','client_reputation'}) do
        assert(o[k]==e[k],k..' '..tostring(e.seed))
    end
    assert(table.concat(o.generator_feature_ids,',')==table.concat(e.generator_feature_ids,','))
    assert(#o.city_feature_ids==0 and #e.city_feature_ids==0)
    assert(o.client_id==fixture.client_id and o.product==fixture.product)
    assert(o.title['en-US']==fixture.title['en-US'] and o.title['pt-BR']==fixture.title['pt-BR'])
    assert(table.concat(o.required_capabilities,',')==table.concat(fixture.required_capabilities,','))
end
assert(E.generate_earthworks('18446744073709551615'))
for _,bad in ipairs({'','01','-1','1.1','18446744073709551616'}) do assert(not E.generate_earthworks(bad)) end
for i,e in ipairs(fixture.upload_cases) do
    local a=E.earthworks_upload_examples()[i]
    assert(a.id==e.id and a.distance==e.distance_to_pad_m and a.speed==e.speed_mps and a.sector==e.correct_sector and a.level==e.platform_level)
    assert(E.earthworks_upload(a.distance,a.speed,a.sector,a.level)==e.allowed)
end
assert(E.earthworks_upload(5,-.5,true,5) and not E.earthworks_upload(-1,0,true,5))
assert(not E.earthworks_upload(4,0/0,true,5) and not E.earthworks_upload(4,0,true,5.5))
for i,e in ipairs(fixture.office_cases) do
    local a=E.earthworks_office_examples()[i]
    assert(a.id==e.id and a.pending==e.pending_returns and a.slices==e.selected_calibrated_slices and a.points==e.accepted_points and a.cloud==e.prepared_cloud_pass)
    assert(E.earthworks_office(a.pending,a.slices,a.points,a.cloud)==e.approved)
end
assert(not E.earthworks_office(0,.1,12,true) and not E.earthworks_office(0,1,math.huge,true))
local handlers,chat={},{}
local player,other,nonplayer={kind='player'},{kind='player'},{kind='vehicle'}
function addCommandHandler(n,h) handlers[n]=h end
function isElement(x) return x==player or x==other or x==nonplayer end
function getElementType(x) return x.kind end
function getPlayerAccount() error('worksheet must not read accounts') end
function getAccountData() error('worksheet must not read saves') end
function setAccountData() error('worksheet must not write saves') end
function getElementPosition() error('worksheet must not read live positions') end
function outputChatBox(s,p) assert(p==player or p==other);chat[#chat+1]={s,p} end
dofile(resource..'/server/serra_earthworks_worksheet.lua')
local command=assert(handlers.gsaearthworksworksheet)
command(false);command(nonplayer);assert(#chat==0)
local function call(p,expected,...)
    chat={}; command(p,'gsaearthworksworksheet',...)
    assert(#chat==#expected)
    for i,v in ipairs(expected) do assert(chat[i][2]==p and chat[i][1]:find(v,1,true),chat[i][1]) end
end
call(player,{'optional practice','serra_earthworks_cut; 3 witness','no required feature list','120 units, estimated 1800 s; base quote 7360 Coords'},'offer','0')
call(other,{'exercício opcional','serra_retaining_corridor; 6 feições','serra_earthworks_cut na cidade','150 unidades, estimativa de 2100 s; valor-base 7720 Coords'},'pt','offer','33')
call(player,{'up to 5 m','allowed yes','allowed no','allowed no','allowed no','allowed no','allowed yes'},'upload')
call(other,{'até 5 m','permitido sim','permitido não','permitido não','permitido não','permitido não','permitido sim'},'pt','upload')
call(player,{'already evaluated cloud report','delivery yes','delivery no','delivery no','delivery no','delivery no','does not measure density'},'office')
call(other,{'relatório de nuvem já avaliado','entrega sim','entrega não','entrega não','entrega não','entrega não','não mede densidade'},'pt','office')
call(player,{'[offer seed|upload|office]'},'offer','bad')
print('GSA_MTA_PROC_OBRAS_HANDOFF_PRACTICE_PASS 8 6 5 2')
