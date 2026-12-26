local resource=assert(arg[1])
dofile(resource..'/core/codec.lua')
local file=assert(io.open(resource..'/../../tests/fixtures/original-erratic-traffic.json','rb'))
local fixture=GSA.codec.decode(file:read('*a'));file:close()
assert(fixture.source.revision=='1f7aa32c804eb4b7e59c6071059f27b480e4560a')
assert(fixture.scope=='original_city_traffic_prepared_reference_not_mission_gate')
assert(#fixture.spawn_cases==8 and #fixture.classifier_trace==5 and #fixture.infraction_cases==3
    and #fixture.sweep_cases==5 and #fixture.respawn_cases==6)
assert(fixture.rules.day==.02 and fixture.rules.night==.08 and fixture.rules.weekend_bar==.12
    and fixture.rules.bar_radius_m==85 and fixture.rules.warning_physical_s==2.5
    and fixture.rules.blitz_radius_m==10.5 and fixture.rules.respawn_min_player_distance_m==80)
dofile(resource..'/core/science.lua')
dofile(resource..'/core/camera.lua')
local player,vehicle,lines,handler={},{},{},nil
function isElement(e)return e==player or e==vehicle end
function getElementType(e)return e==player and 'player' or 'vehicle' end
function outputChatBox(line,who)
    assert(who==player and #line<200,line)
    lines[#lines+1]=line
end
function addCommandHandler(name,fn)assert(name=='gsageopedia' and handler==nil);handler=fn end
function getPlayerAccount()error('archive cannot read player data')end
function setAccountData()error('archive cannot mutate player data')end
function createVehicle()error('archive cannot create actors')end
function destroyElement()error('archive cannot remove actors')end
dofile(resource..'/server/survey_geopedia.lua')
local function has(i,token)assert(lines[i]:find(token,1,true),lines[i])end
for _,locale in ipairs({'en','pt-BR'}) do
    lines={}
    handler(player,'gsageopedia','traffic',locale)
    assert(#lines==7)
    local pt=locale=='pt-BR'
    local lang=pt and 'pt' or 'en'
    has(2,fixture.cues.warning[lang]);has(3,fixture.cues.checkpoint[lang])
    for _,token in ipairs({'2%','8%','12%','85 m'}) do has(4,token) end
    has(5,pt and '2,5 segundos físicos' or '2.5 physical-second')
    has(5,pt and 'sem reativá-lo' or 'does not reactivate')
    has(6,pt and '10,5 m' or '10.5 m');has(6,'80 m')
    has(7,pt and 'não muda trânsito nativo' or 'no native traffic')
end
lines={};handler(vehicle,'gsageopedia','traffic','en');assert(#lines==0)
handler(player,'gsageopedia','traffic','en','spawn');assert(#lines==6);has(2,'traffic')
print('GSA_MTA_ORIGINAL_ERRATIC_TRAFFIC_LORE_PASS 2 27')
