local resource = assert(arg[1])
dofile(resource .. '/core/finale_sector_cloud_grid.lua')
dofile(resource .. '/core/viaduct_underside_grid.lua')
local Grid, messages, command, observed = GSA.viaduct_underside_grid, {}, nil, {}
local player, other, vehicle = {kind='player'},{kind='player'},{kind='vehicle'}
local eval = Grid.evaluate_prepared
Grid.evaluate_prepared = function(rows)
    local r = assert(eval(rows))
    observed[#observed+1] = r
    return r
end
function addCommandHandler(name,handler)
    assert(name=='gsaviaductpractice' and not command)
    command=handler
end
function isElement(x) return x==player or x==other or x==vehicle end
function getElementType(x) return x.kind end
function outputChatBox(text,target)
    assert((target==player or target==other) and #text<200)
    messages[#messages+1]={text=text,target=target}
end
function getPlayerAccount() error('standalone practice accessed an account') end
function setAccountData() error('standalone practice wrote an account') end
function triggerClientEvent() error('standalone practice broadcast an event') end
dofile(resource .. '/server/viaduct_grid_practice.lua')
local function run(target,n,...)
    local start, text = #messages, {}
    command(target,'gsaviaductpractice',...)
    assert(#messages==start+n)
    for i=start+1,#messages do
        assert(messages[i].target==target)
        text[#text+1]=messages[i].text
    end
    return table.concat(text,'\n')
end
local function has(text,phrase) assert(text:find(phrase,1,true),text) end

run(false,0,'west')
run(vehicle,0,'east')
has(run(player,2),'Standalone exercise')
has(run(other,1,'start'),'[west|east|pass|density]')
has(run(player,1,'west','unexpected'),'[west|east|pass|density]')
assert(#observed==0)
local west,east=run(player,2,'west'),run(other,2,'east')
has(west,'2000 returns · 89/100 covered (fail) · mean 5.0000 returns/m² (pass)')
has(east,'2000 returns · 89/100 covered (fail) · mean 5.0000 returns/m² (pass)')
has(west,'Recollect 0–20 m from the west edge')
has(east,'Recollect 80–100 m from the west edge')
local pass,density=run(player,2,'pass'),run(other,2,'density')
has(pass,'2000 returns · 90/100 covered (pass) · mean 5.0000 returns/m² (pass)')
has(pass,'No campaign credit')
assert(not pass:find('Recollect',1,true))
has(density,'1999 returns · 90/100 covered (pass) · mean 4.9975 returns/m² (fail)')
assert(run(other,2,'west')==west and #observed==4)
print('GSA_MTA_VIADUCT_GRID_PRACTICE_PASS private east/west comparisons, no campaign writes')
