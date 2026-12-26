local resource=assert(arg[1])
dofile(resource..'/core/codec.lua')
local f=assert(io.open(resource..'/../../tests/fixtures/original-vehicle-recovery.json','rb'))
local fixture=GSA.codec.decode(f:read('*a'));f:close()
local null=GSA.codec.null
assert(fixture.source.revision=='1f7aa32c804eb4b7e59c6071059f27b480e4560a')
assert(fixture.source.blobs['VehicleAccidentRecoveryCoordinator.cs']=='014115b664c1026b6c8f74a0890019bede41efff')
assert(fixture.scope=='original_vehicle_accident_coordinator_prepared_reference_not_native_death_gate')
assert(#fixture.custody_cases==5 and #fixture.contract_cases==6 and #fixture.mode_cases==3)
local function equal(a,b)assert(GSA.codec.encode(a)==GSA.codec.encode(b),GSA.codec.encode(a)..' != '..GSA.codec.encode(b))end
for _,c in ipairs(fixture.custody_cases) do
    local manifest,lost,protected={},{},{}
    for _,id in ipairs(c.manifest) do manifest[id]=true;protected[#protected+1]=id end
    for _,entry in ipairs(c.entries) do
        if (entry[2]=='Buffered' or entry[2]=='Offloading') and not manifest[entry[1]] then lost[#lost+1]=entry[1] end
    end
    table.sort(protected);equal(lost,c.expected_lost);equal(protected,c.expected_protected)
end
local active={}
for _,s in ipairs(fixture.active_states) do active[s]=true end
for _,c in ipairs(fixture.contract_cases) do
    local state=c.state
    local status,discarded,events=null,{},{}
    if state~=null then
        if state=='Expirado' then status='RejectedExpired'
        elseif not active[state] then status='RejectedInvalidState'
        else
            status='Executed'
            for _,entry in ipairs(fixture.contract_inputs) do
                if entry[2]=='PendingField' then discarded[#discarded+1]=entry[1] end
            end
            if c.time>c.expiry then state='Expirado';events[1]='ContractExpired'
            else for _=1,#discarded do events[#events+1]='PendingBatchDiscarded' end end
        end
    end
    assert(status==c.status and state==c.after);equal(discarded,c.discarded);equal(events,c.events)
end
for _,c in ipairs(fixture.mode_cases) do assert(c.mounted~='OnFoot' and c.mounted==c.expected)end
local reset=fixture.default_reset
assert(reset.summary_key=='mobility.recovery.safe_office_reposition' and reset.heading_rad==0 and reset.forward_speed_mps==0)
assert(reset.destroyed==false and reset.damage_points==0 and reset.used_virtual_storage==0 and reset.gimbalina_fled==false)
assert(reset.locomotion_autonomy=='mounted_profile_physical_autonomy')
equal(reset.safe_position_enu_m,{500020,7400010,100});equal(reset.velocity_enu_mps,{0,0,0})
dofile(resource..'/core/science.lua');dofile(resource..'/core/camera.lua')
local player,vehicle,lines,handler={},{},{},nil
function isElement(e)return e==player or e==vehicle end
function getElementType(e)return e==player and 'player' or 'vehicle' end
function outputChatBox(line,who)assert(who==player and #line<200,line);lines[#lines+1]=line end
function addCommandHandler(name,fn)assert(name=='gsageopedia' and handler==nil);handler=fn end
function getPlayerAccount()error('archive cannot read player data')end
function setAccountData()error('archive cannot mutate player data')end
function setElementPosition()error('archive cannot teleport')end
function fixVehicle()error('archive cannot repair vehicle')end
function spawnPlayer()error('archive cannot respawn player')end
dofile(resource..'/server/survey_geopedia.lua')
local function has(i,token)assert(lines[i]:find(token,1,true),lines[i])end
for _,locale in ipairs({'en','pt-BR'}) do
    lines={};handler(player,'gsageopedia','recovery',locale);assert(#lines==7)
    local pt=locale=='pt-BR'
    has(2,pt and 'manifesto confirmado' or 'committed manifest')
    has(3,pt and 'No instante exato' or 'At exact expiry')
    has(4,pt and 'Contrato inativo' or 'An inactive')
    has(5,'ENU');has(5,pt and 'modo montado anterior' or 'previously mounted mode')
    has(6,'GimbalinaFled');has(6,pt and 'contador automotivo separado' or 'separate automotive counter')
    has(7,pt and 'Morte nativa no GTA é outro evento' or 'Native GTA player death is a different event')
end
lines={};handler(vehicle,'gsageopedia','recovery','en');assert(#lines==0)
handler(player,'gsageopedia','recovery','en','apply');assert(#lines==6);has(3,'recovery')
print('GSA_MTA_ORIGINAL_VEHICLE_RECOVERY_LORE_PASS 2 14')
