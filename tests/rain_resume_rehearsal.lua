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
