local resource,file=assert(arg[1]),assert(arg[2])
dofile(resource..'/core/codec.lua')
dofile(resource..'/core/serra_utility_offers.lua')
local J,T=GSA.codec,GSA.serra_utility_offers
local f=assert(io.open(file,'rb'));local fixture=J.decode(assert(f:read('*a')));assert(f:close())
assert(fixture.source_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(#fixture.offers==8 and #fixture.board_cases==5)
for _,e in ipairs(fixture.offers) do
    local o=assert(T.generate_tunnel(tostring(e.seed)))
    for _,k in ipairs({'id','variant','generator_area','city_area','minimum_platform_level','storage_units',
        'route_estimate_seconds','base_coords','base_xp','client_reputation','calm','city_due_seconds',
        'city_expiry_seconds','city_lidar_route_supported'}) do
        assert(o[k]==e[k],k..' seed '..tostring(e.seed))
    end
    assert(table.concat(o.generator_feature_ids,',')==table.concat(e.generator_feature_ids,','))
    assert(#o.city_feature_ids==0 and #e.city_feature_ids==0)
    for _,k in ipairs({'client_id','region_id','product','city_requirements_reference'}) do assert(o[k]==fixture[k]) end
    assert(o.title['en-US']==fixture.title['en-US'] and o.title['pt-BR']==fixture.title['pt-BR'])
    assert(table.concat(o.required_capabilities,',')==table.concat(fixture.required_capabilities,','))
end
for _,e in ipairs(fixture.board_cases) do
    local b=assert(T.tunnel_board_reference(tostring(e.seed),e.port_unlocked,e.level4_platform_available))
    assert(b.listed==e.listed and b.accept_enabled==e.accept_enabled)
end
assert(T.generate_tunnel('18446744073709551615'))
for _,bad in ipairs({'','01','-1','1.1','18446744073709551616'}) do assert(not T.generate_tunnel(bad)) end
assert(not T.tunnel_board_reference('0',nil,true) and not T.tunnel_board_reference('0',true,1))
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
dofile(resource..'/server/optional_tunnel_worksheet.lua')
local command=assert(handlers.gsatunneloffer)
command(false);command(nonplayer);assert(#chat==0)
local function call(p,expected,...)
    chat={}; command(p,'gsatunneloffer',...)
    assert(#chat==#expected)
    for i,v in ipairs(expected) do assert(chat[i][2]==p and chat[i][1]:find(v,1,true),chat[i][1]) end
end
call(player,{'no campaign credit','port_tunnel_section; 3 witness','90 units, estimated 1400 s; base quote 4360 Coords','Historical tunnel rules unchanged','listed, acceptance enabled'},'en','0')
call(other,{'sem crédito de campanha','serra_tunnel_section; 6 feições','110 unidades, 1700 s estimados; valor-base 4720 Coords','Regras históricas do túnel mantidas','listado, aceite desativado'},'pt','33')
call(player,{'no campaign credit','port_tunnel_section','90 units','Historical tunnel rules unchanged','not listed'},'0','no','yes')
call(other,{'sem crédito de campanha','serra_tunnel_section','110 unidades','Regras históricas do túnel mantidas','não listado'},'pt','1','sim','não')
call(player,{'[seed','Prepared context'},'invalid')
call(player,{'[seed','Prepared context'},'0','yes','maybe')
print('GSA_MTA_PROC_TUNEL_BOARD_REFERENCE_PASS 8 5 2')
