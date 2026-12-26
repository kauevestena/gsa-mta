local resource=assert(arg[1])
dofile(resource..'/core/codec.lua')
local file=assert(io.open(resource..'/../../tests/fixtures/original-rack-impact.json','rb'))
local fixture=GSA.codec.decode(file:read('*a'));file:close()
assert(fixture.source.revision=='1f7aa32c804eb4b7e59c6071059f27b480e4560a')
assert(fixture.source.blobs['CarSuspensionMobility.cs']=='ebba3123cccd25a338d3305e930a848bdc7fd891')
assert(fixture.source.blobs['CityTraffic.cs']=='6662a675268f66f266519bdddbab09ab713b8309')
assert(fixture.scope=='original_automotive_impact_prepared_reference_not_native_damage_gate')
assert(#fixture.impact_cases==14 and #fixture.contact_cases==10)
local r=fixture.rules
local function close(a,b)assert(math.abs(a-b)<1e-10,tostring(a)..' != '..tostring(b))end
assert(r.closing_min_mps==.75 and r.closing_delta_factor==.65 and r.rank_max==3 and r.contact_grace_s==.45)
for _,c in ipairs(fixture.impact_cases) do
    local dv,rank,before,speed=c[2],c[3],c[4],c[5]
    local threshold=r.base_threshold_mps*(1+r.rank_increment*math.max(0,math.min(r.rank_max,rank)))
    local trigger=dv>=threshold
    -- Prepared cases avoid half-cent ties and non-exact floating thresholds.
    local damage=math.floor((trigger and (dv-threshold+1)*r.above_damage_factor or dv*r.below_damage_factor)*100+.5)/100
    local after=math.min(r.destroyed_damage,math.max(0,before+damage))
    close(threshold,c[6]);assert(trigger==c[7]);close(damage,c[8]);close(after,c[9])
    close(speed>=0 and math.max(0,speed-dv) or math.min(0,speed+dv),c[10])
    assert((after>=r.destroyed_damage)==c[11])
end
for _,c in ipairs(fixture.contact_cases) do
    local eligible=not c[3] and c[2]:sub(1,4)~='ped_' and c[2]:sub(1,4)~='npc_' and c[4] and c[5] and c[6]>=r.closing_min_mps
    local dv=eligible and c[6]*r.closing_delta_factor or GSA.codec.null
    local misaligned,yaw=c[7],c[8]
    if eligible and dv>=r.base_threshold_mps then misaligned=true;if yaw==0 then yaw=r.first_yaw_rad end end
    if eligible then close(dv,c[9]) else assert(c[9]==GSA.codec.null) end
    assert(misaligned==c[10]);close(yaw,c[11])
end
dofile(resource..'/core/science.lua')
dofile(resource..'/core/camera.lua')
local player,vehicle,lines,handler={},{},{},nil
function isElement(e)return e==player or e==vehicle end
function getElementType(e)return e==player and 'player' or 'vehicle' end
function outputChatBox(line,who)assert(who==player and #line<200,line);lines[#lines+1]=line end
function addCommandHandler(name,fn)assert(name=='gsageopedia' and handler==nil);handler=fn end
function getPlayerAccount()error('archive cannot read player data')end
function setAccountData()error('archive cannot mutate player data')end
function setElementHealth()error('archive cannot mutate health')end
function triggerServerEvent()error('archive cannot trigger impact event')end
dofile(resource..'/server/survey_geopedia.lua')
local function has(i,token)assert(lines[i]:find(token,1,true),lines[i])end
for _,locale in ipairs({'en','pt-BR'}) do
    lines={};handler(player,'gsageopedia','impact',locale);assert(#lines==7)
    local pt=locale=='pt-BR'
    has(2,pt and '0,75 m/s' or '0.75 m/s');has(2,pt and '0,65' or '0.65')
    has(3,pt and '3,0 x (1 + 0,10' or '3.0 x (1 + 0.10')
    has(4,pt and '12,5' or '12.5');has(4,'100')
    for _,token in ipairs(pt and {'4,8','3,12','14,00','4,68'} or {'4.8','3.12','14.00','4.68'}) do has(5,token) end
    has(6,pt and '0,01 rad' or '0.01 rad');has(7,pt and 'não é delta-v' or 'is not this measured delta-v')
end
lines={};handler(vehicle,'gsageopedia','impact','en');assert(#lines==0)
handler(player,'gsageopedia','impact','en','apply');assert(#lines==6);has(3,'impact')
print('GSA_MTA_ORIGINAL_RACK_IMPACT_LORE_PASS 2 24')
