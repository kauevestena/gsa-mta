local resource=assert(arg[1])
root,localPlayer,resourceRoot={},{},{}
local events,commands,drawn={},{},{}
function addEvent(name,remote)assert(name=='gsa:storyGuideView' and remote)end
function addEventHandler(n,target,fn,propagate)events[n]={target=target,fn=fn,propagate=propagate}end
function addCommandHandler(n,fn)commands[n]=fn end
function guiGetScreenSize()return 960,540 end
function tocolor(...)return 1 end
function dxDrawRectangle()end
function dxDrawText(line,x,y,right,bottom,...)
    assert(x>=0 and y>=0 and right<=960 and bottom<=540)
    drawn[#drawn+1]=line
end
function triggerServerEvent()error('Presentation must not send an action')end
local function update(payload,origin)
    source=origin or resourceRoot
    events['gsa:storyGuideView'].fn(payload);source=nil
end
local function render()
    drawn={};events.onClientRender.fn();return table.concat(drawn,'\n')
end
dofile(resource..'/client/story_guide_hud.lua')
assert(events['gsa:storyGuideView'].target==resourceRoot and events['gsa:storyGuideView'].propagate==false)
assert(render()=='')
local prefixes={['HIST-01']='gsastory',['HIST-02']='gsadrain',['HIST-03']='gsasidewalk',['HIST-04']='gsasigns'}
local count=0
for mission,prefix in pairs(prefixes) do
    for _,lang in ipairs({'en','pt'}) do
        update({active=true,mission=mission,locale=lang,label='Public station 02',returning=false,world=false,frames=3,pending=3,protected=0})
        local visible=render()
        assert(visible:find(mission,1,true) and visible:find('/'..prefix..'capture',1,true))
        assert(not visible:find('/'..prefix..'offload',1,true))
        assert(visible:find(lang=='en' and 'Stored exposures: 3 (not approved)' or 'Fotos salvas: 3 (sem aprovação)',1,true))
        update({active=true,mission=mission,locale=lang,label='Saved anchor',returning=true,world=true,frames=11,pending=11,protected=0})
        assert(render():find('/'..prefix..'offload',1,true))
        assert(render():find(lang=='en' and 'Stored exposures: 11 (not approved)' or 'Fotos salvas: 11 (sem aprovação)',1,true))
        count=count+1
    end
end
local before=render()
update({active=false},{})
assert(render()==before,'Spoofed source changed view')
commands.gsaguidehud();assert(render()=='')
commands.gsaguidehud();assert(render()==before)
update({active=true,mission='HIST-05',locale='en',label='Not supported',returning=false,world=false,frames=3,pending=3,protected=0})
assert(render()=='')
for _,event in ipairs({'onClientPlayerWasted','onClientElementDimensionChange','onClientElementInteriorChange','onClientResourceStop'}) do
    update({active=true,mission='HIST-01',locale='en',label='Public station 01',returning=false,world=false,frames=3,pending=3,protected=0})
    assert(render():find('/gsastorycapture',1,true))
    events[event].fn();assert(render()=='')
end
for _,bad in ipairs({-1,101,1.5,math.huge,0/0,'3'}) do
    update({active=true,mission='HIST-01',locale='en',label='Public station 01',returning=false,world=false,frames=bad})
    assert(render()=='')
end
update({active=true,mission='HIST-01',locale='en',label='Public station 01',returning=false,world=false,frames=0,pending=0,protected=0})
assert(render():find('Stored exposures: 0 (not approved)',1,true))
update({active=true,mission='HIST-01',locale='en',label='Public station 01',returning=false,world=false,frames=100,pending=100,protected=0})
assert(render():find('Stored exposures: 100 (not approved)',1,true))
update({active=true,mission='HIST-02',locale='en',label='Saved anchor',returning=true,world=true,frames=12,pending=0,protected=12})
assert(render():find('On device: 0  |  Protected: 12',1,true))
update({active=true,mission='HIST-02',locale='pt',label='Origem salva',returning=true,world=true,frames=12,pending=false,protected=false})
assert(render():find('Custódia das fotos não verificada',1,true))
update({active=true,mission='HIST-02',locale='en',label='Saved anchor',returning=true,world=true,frames=12,pending=1,protected=12})
assert(render()=='')
update({active=false});assert(render()=='')
print('GSA_MTA_ACT1_GUIDE_HUD_CLIENT_PASS '..count)
