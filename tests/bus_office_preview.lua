-- Server API double: private command selects only the verified current host.
local owner,p,other={name='qa'},{kind='player'},{kind='player'}
local db={kind='db'}
local commands,events,messages,queue={}, {}, {}, {}
local opens,closes,reviews=0,0,0
local state={id='bus_1',revision=1,contract='HIST-05',expired=false}
local current_owner=owner
local handle={current_assignment=function()return state end}
local active=true
local has_batches=true
local result_fail=nil
GSA={bus_calendar_session={handle=function(who)return active and who==p and handle or nil end}}
root={}
function isElement(e)return type(e)=='table' and e.kind~=nil end
function getElementType(e)return e.kind end
function getPlayerAccount(who)return who==p and current_owner or nil end
function isGuestAccount(a)return false end
function getAccountName(a)return a.name end
function addCommandHandler(name,fn)commands[name]=fn end
function addEventHandler(name,_,fn)events[name]=fn end
function outputChatBox(s,who)assert(who==p);messages[#messages+1]=s end
function destroyElement(e)assert(e==db);closes=closes+1 end
GSA.bus_photo_store={open=function(done)
    opens=opens+1;queue[#queue+1]=function()done(true,function(career)assert(career=='qa');return {} end,db)end
end}
GSA.bus_campaign_protection={bind=function(who,id,read)
    assert(who==p and id==state.id and read==handle.current_assignment)
    return {inspect=function()return {batches=has_batches and {{} } or {}} end,
        office_review=function(store,prune,done)
            reviews=reviews+1
            queue[#queue+1]=function()
                if result_fail then done(nil,result_fail);return end
                local selected,eligible={},{}
                for i=1,prune and 13 or 15 do selected[i]=i end
                for i=1,prune and 9 or 11 do eligible[i]=i end
                done({scope={full_selected_sweep_ids=selected,fraction_face_ids=eligible,
                    valid_face_count=9,valid_image_fraction=9/#eligible}})
            end
        end}
end}
local function flush()while #queue>0 do table.remove(queue,1)()end end
dofile('resources/gsa/server/bus_office_preview.lua')
local run=assert(commands.gsabusoffice)
local function cmd(...)run(p,'gsabusoffice',...)end
local function contains(s,last)return messages[#messages-(last or 0)]:find(s,1,true)~=nil end
active=false;cmd();assert(contains('No active') and opens==0)
active=true;has_batches=false;cmd();assert(contains('Upload') and opens==0)
has_batches=true;cmd('garbage');assert(contains('Use') and opens==0)
cmd();cmd('prune-rejected');assert(contains('already running'));flush()
assert(contains('15 selected faces; 9/11',1) and contains('not native camera') and closes==1 and reviews==1)
cmd('prune-rejected','pt');flush();assert(contains('13 faces selecionadas; 9/9',1) and closes==2 and reviews==2)
cmd();current_owner={name='new'};local n=#messages;flush();assert(#messages==n and reviews==2 and closes==3)
current_owner=owner;cmd();table.remove(queue,1)();state.revision=2;n=#messages;flush();assert(#messages==n and reviews==3 and closes==4)
cmd();table.remove(queue,1)();source=p;events.onPlayerLogout();n=#messages;flush();assert(#messages==n and closes==5)
result_fail='unverified_office_batch';cmd();flush();assert(contains('unavailable') and closes==6)
assert(opens==6 and reviews==5)
print('GSA_MTA_BUS_OFFICE_PRIVATE_PREVIEW_PASS 9')
