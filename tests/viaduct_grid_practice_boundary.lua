local resource = assert(arg[1])
local fixture_path = assert(arg[2])
for _, name in ipairs({'codec','tunnel_pose','viaduct_field_range','viaduct_height_form','port_works_review','finale_sector_cloud_grid',
    'viaduct_underside_grid','viaduct_prepared_office'}) do
    dofile(resource .. '/core/' .. name .. '.lua')
end
local f=assert(io.open(fixture_path,'rb'))
local fixture=GSA.codec.decode(f:read('*a'))
assert(f:close())
assert(GSA.codec.encode(GSA.viaduct_height_form.published_controls())==GSA.codec.encode(fixture.published_controls))
local views=0
local accumulator=GSA.viaduct_prepared_office.accumulator
GSA.viaduct_prepared_office.accumulator=function()
    views=views+1
    return accumulator()
end
local Grid, messages, command, observed = GSA.viaduct_underside_grid, {}, nil, {}
local player, other, vehicle = {kind='player'},{kind='player'},{kind='vehicle'}
local eval = Grid.evaluate_prepared
Grid.evaluate_prepared = function(rows)
    local r = assert(eval(rows))
    observed[#observed+1] = r
    return r
end
local hooks={}
root={}
function addEventHandler(name,at,fn)
    assert(at==root and not hooks[name])
    hooks[name]=fn
end
local positions={[player]={45,-82,6},[other]={-20,26,18}}
local interiors,dimensions,dead={},{},{}
function getElementPosition(p) return (table.unpack or unpack)(positions[p]) end
function getElementInterior(p) return interiors[p] or 0 end
function getElementDimension(p) return dimensions[p] or 7 end
function isPedDead(p) return dead[p]==true end
local function event(name,p)
    source=p
    hooks[name]()
    source=nil
end
function addCommandHandler(name,handler)
    assert(name=='gsaviaductpractice' and not command)
    command=handler
end
local blips, blip_failure = {}, nil
function createBlip(x,y,z,icon,size,r,g,b,a,order,range,owner)
    assert(owner==player or owner==other)
    assert(icon==0 and size==2 and a==255 and order==0 and range==240)
    if blip_failure=='create_east' and r==85 then return false end
    local marker={kind='blip',owner=owner,x=x,y=y,z=z,r=r,g=g,b=b,alive=true}
    blips[#blips+1]=marker
    return marker
end
function setElementDimension(marker,dim)
    assert(marker.kind=='blip' and marker.alive and dim==getElementDimension(marker.owner))
    if blip_failure=='dimension_east' and marker.r==85 then return false end
    marker.dimension=dim
    return true
end
function destroyElement(marker)
    assert(marker.kind=='blip' and marker.alive)
    marker.alive=false
    return true
end
function isElement(x)
    return x==player or x==other or x==vehicle or (type(x)=='table' and x.kind=='blip' and x.alive)
end
local function active_blips(owner)
    local found={}
    for _,m in ipairs(blips) do if m.alive and m.owner==owner then found[#found+1]=m end end
    return found
end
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
local lesson=run(player,3,'office')
has(lesson,'V02: h 101.0 m, N_g 11.2815 m')
assert(not lesson:find('89.7185',1,true) and views==0)
has(run(other,1,'office','1e2','89.7185'),'<h> <H>')
has(run(other,1,'office','101','89.7185','extra'),'<h> <H>')
assert(views==0)
local crossed=run(other,2,'office','89.7185','101')
has(crossed,'h and H are swapped')
has(crossed,'on the same cloud; do not rescan')
local corrected=run(player,2,'office','101','89,7185')
has(corrected,'Height form passed. No new scan needed.')
has(corrected,'no campaign credit')
assert(crossed:match('^[^\n]+')==corrected:match('^[^\n]+') and views==1)
has(corrected,'90/100 cells, 5.0000 returns/m²; underside panels passed')
has(run(player,2,'office','101.021','89.7185'),'Height form outside 0.02 m')
assert(views==1 and #observed==4)
has(run(player,1,'handoff'),'handoff pending')
has(run(other,1,'handoff','protected','extra'),'handoff pending')
assert(views==1)
local pending=run(other,2,'handoff','pending')
has(pending,'Same synthetic drive: Office sees 50/100 cells and 1190 returns.')
has(pending,'Cloud needs rework. East scans are still in the recorder.')
local protected=run(player,2,'handoff','protected')
has(protected,'Same synthetic drive: Office sees 90/100 cells and 2000 returns.')
has(protected,'Cloud passes with both protected halves. The height form still needs its own check.')
has(protected,'no campaign credit')
assert(run(player,2,'handoff','pending')==pending and views==2 and #observed==4)
has(run(player,1,'pad'),'offsets in metres')
has(run(other,1,'pad','roof','0','0','0'),'offsets in metres')
has(run(player,1,'pad','east','0','1e0','0'),'offsets in metres')
has(run(player,1,'pad','west','0','0','0','extra'),'offsets in metres')
local rim=run(player,2,'pad','west','0','8','0')
has(rim,'8.000 m horizontal, 8.000 m in 3D')
has(rim,'Inside the west field pad. Location only')
local abroad=run(other,2,'pad','west','3','4','7')
has(abroad,'5.000 m horizontal, 8.602 m in 3D')
has(abroad,'Outside both field pads')
has(run(other,2,'pad','east','0','0','8,001'),'Outside both field pads')
has(run(player,2,'pad','east','0','0','8'),'Inside the east field pad')
has(run(other,2,'pad','west','120','0','0'),'Inside the east field pad')
assert(views==2 and #observed==4)
has(run(player,1,'field'),'No active walk-through here')
has(run(player,2,'field','start'),'Radar: amber west, blue east')
local placed=active_blips(player)
assert(#placed==2 and #active_blips(other)==0)
assert(placed[1].x==45 and placed[2].x==165 and placed[1].y==-82 and placed[2].y==-82)
assert(placed[1].z==6 and placed[2].z==6 and placed[1].dimension==7 and placed[2].dimension==7)
assert(placed[1].r==225 and placed[2].b==221)
has(run(player,2,'field','start'),'120 m along map +X')
assert(not placed[1].alive and not placed[2].alive and #active_blips(player)==2)
has(run(player,2,'field','status'),'Inside the west practice pad')
has(run(other,1,'field','status'),'No active walk-through here')
positions[player]={165,-82,14}
local boundary=run(player,2,'field')
has(boundary,'east 8.00 m')
has(boundary,'Inside the east practice pad')
positions[player]={165,-82,14.01}
has(run(player,2,'field','status'),'Outside both practice pads')
positions[player]={165,-82,14}
dimensions[player]=11
has(run(player,1,'field','status'),'No active walk-through here')
assert(#active_blips(player)==0)
dimensions[player]=7
has(run(player,1,'field'),'No active walk-through here')
has(run(other,2,'field','start'),'West practice pad anchored here')
assert(#active_blips(other)==2)
event('onPlayerWasted',other)
assert(#active_blips(other)==0)
has(run(other,1,'field','status'),'No active walk-through here')
has(run(other,2,'field','start'),'West practice pad anchored here')
event('onElementDimensionChange',other)
assert(#active_blips(other)==0)
has(run(other,1,'field','status'),'No active walk-through here')
has(run(other,2,'field','start'),'West practice pad anchored here')
event('onElementInteriorChange',other)
assert(#active_blips(other)==0)
has(run(other,1,'field','status'),'No active walk-through here')
has(run(other,2,'field','start'),'West practice pad anchored here')
event('onPlayerQuit',other)
assert(#active_blips(other)==0)
has(run(other,1,'field','status'),'No active walk-through here')
interiors[other]=3
has(run(other,1,'field','start'),'outdoors on clear ground')
dead[player]=true
has(run(player,1,'field','start'),'Spawn before')
dead[player]=false
has(run(player,2,'field','start'),'West practice pad anchored here')
has(run(player,1,'field','stop'),'Nothing was uploaded or saved')
has(run(player,1,'field','status'),'No active walk-through here')
assert(views==2 and #observed==4)
assert(#active_blips(player)==0)
for _,failure in ipairs({'create_east','dimension_east'}) do
    blip_failure=failure
    has(run(player,2,'field','start'),'Radar unavailable')
    assert(#active_blips(player)==0)
    has(run(player,2,'field','status'),'Inside the west practice pad')
end
blip_failure=nil
interiors[other]=nil
has(run(player,2,'field','start'),'Radar: amber west')
has(run(other,2,'field','start'),'Radar: amber west')
has(run(player,1,'field','stop'),'Nothing was uploaded or saved')
assert(#active_blips(player)==0 and #active_blips(other)==2)
event('onPlayerQuit',other)
assert(#active_blips(other)==0)
positions[player]={45,-82,6}
has(run(player,2,'field','start'),'synthetic handoff')
has(run(other,2,'field','start'),'synthetic handoff')
has(run(player,1,'field','review'),'0/100 cells and 0 returns')
has(run(player,1,'field','form'),'practice cloud has not passed')
has(run(player,1,'field','form','101','89.7185'),'practice cloud has not passed')
has(run(player,2,'field','status'),'Inside the west practice pad')
has(run(player,1,'field','review'),'0/100 cells and 0 returns')
positions[player]={45,-82,14.01}
has(run(player,1,'field','offload'),'prepared samples stay pending')
has(run(player,1,'field','review'),'0/100 cells and 0 returns')
positions[player]={45,-82,14}
has(run(player,1,'field','offload'),'west: 1/2 prepared batches protected')
positions[player]={95,-82,6}
has(run(player,2,'field','review'),'50/100 cells and 1190 returns')
has(run(player,1,'field','form'),'practice cloud has not passed')
has(run(player,1,'field','offload'),'prepared samples stay pending')
has(run(other,1,'field','review'),'0/100 cells and 0 returns')
positions[player]={165,-82,6}
has(run(player,2,'field','review'),'one prepared batch is pending')
-- The second handoff may use the same pad; east is not a required visit.
positions[player]={45,-82,6}
has(run(player,1,'field','offload'),'west: 2/2 prepared batches protected')
has(run(player,2,'field','review'),'90/100 cells and 2000 returns')
has(run(player,2,'field','review'),'Use field form to check the heights without rescanning')
positions[player]={95,-82,6}
has(run(player,1,'field','form','101'),'field form <h> <H>')
local field_cue=run(player,3,'field','form')
has(field_cue,'V02: h 101.0 m, N_g 11.2815 m')
assert(not field_cue:find('89.7185',1,true))
has(run(other,1,'field','form'),'practice cloud has not passed')
local wrong=run(player,2,'field','form','89.7185','101')
has(wrong,'h and H are swapped')
has(wrong,'do not rescan')
has(run(player,2,'field','review'),'90/100 cells and 2000 returns')
local corrected_field=run(player,2,'field','form','101','89,7185')
has(corrected_field,'Height form passed. No new scan needed.')
has(corrected_field,'no campaign credit')
assert(wrong:match('^[^\n]+')==corrected_field:match('^[^\n]+'))
positions[player]={45,-82,6}

has(run(player,1,'field','offload'),'No prepared samples remain pending')
assert(views==2 and #observed==4)
event('onElementDimensionChange',player)
has(run(player,1,'field','review'),'No active walk-through')
has(run(player,1,'field','form','101','89.7185'),'No active walk-through')
has(run(player,2,'field','start'),'synthetic handoff')
has(run(player,1,'field','review'),'0/100 cells and 0 returns')
has(run(player,1,'field','stop'),'Nothing was uploaded or saved')
has(run(other,1,'field','stop'),'Nothing was uploaded or saved')
print('GSA_MTA_VIADUCT_LIVE_HEIGHT_FORM_PASS')
print('GSA_MTA_VIADUCT_LIVE_HANDOFF_PRACTICE_PASS')
print('GSA_MTA_VIADUCT_PRIVATE_PAD_RADAR_PASS')
print('GSA_MTA_VIADUCT_LIVE_PAD_WALK_PASS')
print('GSA_MTA_VIADUCT_PAD_PRACTICE_PASS')
print('GSA_MTA_VIADUCT_HANDOFF_PRACTICE_PASS')
print('GSA_MTA_VIADUCT_OFFICE_PRACTICE_PASS')
print('GSA_MTA_VIADUCT_GRID_PRACTICE_PASS private east/west comparisons, no campaign writes')
