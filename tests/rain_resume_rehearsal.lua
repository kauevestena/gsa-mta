local source,trace,prepared=assert(arg[1]),assert(arg[2]),assert(arg[3])
for _,name in ipairs({'codec','science','tunnel_pose','tunnel_slice','rain_reference_layout',
        'rain_recipe','rain_office_density','rain_office_panels','rain_office_closeout',
        'rain_cumulative_office','rain_resume_rehearsal'}) do
    dofile(source..'/core/'..name..'.lua')
end
local R,J,L=GSA.rain_resume_rehearsal,GSA.codec,GSA.rain_reference_layout
local function read(folder,name)
    local f=assert(io.open(folder..'/'..name..'.json','rb'))
    local text=f:read('*a'); f:close(); return J.decode(text)
end
local d,w=read(trace,'inputs'),read(trace,'expected')
local setup=read(prepared,'inputs')
assert(d.suite=='hist-08-original-resume-settlement/0.1.0' and d.suite==w.suite)
assert(d.source_revision==setup.source_revision and #d.actions==7)
local raw=dofile('tests/rain_cumulative_fixture.lua')(L,setup.batches)(d.initial.protected_batches)
local input=J.encode(raw)
assert(#raw==6016)
local view=assert(R.start(d.initial))
for i,action in ipairs(d.actions) do
    local before=J.encode(view)
    local next,result=R.step(view,action,raw)
    assert(next and before==J.encode(view) and input==J.encode(raw),i)
    assert(next.protected_batches~=view.protected_batches)
    assert(J.encode(next.protected_batches)==J.encode(d.initial.protected_batches))
    local row={next.active or J.null,next.completed,next.credits,next.active~=nil and next.filter,
        next.shown or J.null,result,#next.protected_batches,next.rain,next.night}
    assert(J.encode(row)==J.encode(w.steps[i]),i..' '..J.encode(row))
    view=next
end
assert(not R.step(view,'unknown',raw))
assert(not R.start({mission='HIST-07',contract_state='rework',rain=true,night=true,
    filter=false,protected_batches={'west'}}))
local again,detail=R.step(view,'review_and_deliver',nil)
assert(again.credits==1 and detail=='city.office.no_contract')
assert(again.protected_batches[1]=='west')
print('GSA_MTA_RAIN_RESUME_SETTLEMENT_REHEARSAL_PASS 7')


-- The player sees a bounded, stateless explanation of the exact trace.
local player, other, car = {kind='player'}, {kind='player'}, {kind='car'}
local messages, handler = {}, nil
function addCommandHandler(name, f) assert(name=='gsarainpractice' and not handler); handler=f end
function isElement(e) return e==player or e==other or e==car end
function getElementType(e) return e.kind end
function outputChatBox(message, target)
    assert((target==player or target==other) and #message<=256)
    messages[#messages+1]={text=message,target=target}
end
for _,name in ipairs({'getPlayerAccount','getAccountData','setAccountData','getTime','setWeather','setElementData','triggerClientEvent'}) do
    _G[name]=function() error('recovery practice cannot call '..name) end
end
local original_read=L.read
local expected=w.steps
assert(expected[1][4]==false and expected[1][6]=='city.rain_survey.apply_filter' and expected[1][7]==3)
assert(expected[3][4] and expected[3][5]==J.null and expected[3][6]=='restored')
assert(expected[4][3]==1 and expected[4][6]=='settled' and expected[5][2])
assert(expected[6][6]=='city.story.completed' and expected[7][6]=='city.office.no_contract' and expected[7][3]==1)
R.step=function() error('chat must not run full Office recovery') end
dofile(source..'/server/rain_practice.lua')
local function run(target)
    local before=#messages
    handler(target,'gsarainpractice','layout','recovery')
    local lines={}
    for i=before+1,#messages do
        assert(messages[i].target==target)
        lines[#lines+1]=messages[i].text
    end
    return lines
end
assert(#run(car)==0 and #run(false)==0)
local lines=run(player)
assert(#lines==5 and J.encode(lines)==J.encode(run(other)))
for i,fragment in ipairs({'geometry passes, but the Office refuses delivery','still ON, but the old report is not restored',
    'accepts the prepared delivery once','earns no second credit','no save, upload, payout, or story progress'}) do
    assert(lines[i]:find(fragment,1,true),lines[i])
end
handler(player,'gsarainpractice','layout','not-a-lesson')
assert(messages[#messages].text:find('|recovery]',1,true))
assert(L.read==original_read)
print('GSA_MTA_RAIN_RECOVERY_LESSON_PASS 5')
