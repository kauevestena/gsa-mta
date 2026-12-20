local source,fixtures=assert(arg[1]),assert(arg[2])
for _,name in ipairs({'codec','science','tunnel_pose','tunnel_slice','rain_reference_layout',
        'rain_recipe','rain_office_density','rain_office_panels','rain_office_closeout','rain_cumulative_office'}) do
    dofile(source..'/core/'..name..'.lua')
end
local Core,J,L=GSA.rain_cumulative_office,GSA.codec,GSA.rain_reference_layout
local function read(name)
    local f=assert(io.open(fixtures..'/'..name..'.json','rb'))
    local s=f:read('*a'); f:close(); return J.decode(s)
end
local spec,witness=read('inputs'),read('expected')
assert(spec.source_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(spec.suite=='hist-08-original-cumulative-office/0.1.0' and spec.suite==witness.suite)
local function append(raw,p,intensity)
    local id=#raw+1
    raw[id]={id=id,time_s=1+id/60,number=1,position_enu_m=p,intensity=intensity or 0.75}
end
local site=L.read()
local lo,_,road=L.office_bounds(site)
local catalog={}
for name,batch in pairs(spec.batches) do
    local positions={}
    for cell=batch.first_cell,batch.end_cell-1 do
        for j=0,19 do
            positions[#positions+1]={lo[1]+math.floor(cell/2)*2+0.125+(j%6)*0.25,
                lo[2]+(cell%2)*2+0.125+math.floor(j/6)*0.25,road}
        end
    end
    for _,slot in ipairs(batch.panels) do
        local p=site.panels[slot+1].point
        for _,de in ipairs({-0.30,-0.15,0,0.15,0.30}) do
            positions[#positions+1]={p[1]+de,p[2],p[3]}
        end
    end
    if batch.isolated then positions[#positions+1]={lo[1]+100,lo[2]+2,road+1.8} end
    catalog[name]=positions
end
local function witness_view(case)
    local raw={}
    for _,name in ipairs(case.protected) do
        for _,p in ipairs(catalog[name]) do append(raw,p) end
    end
    return raw
end
local reports,number={},0
for name,case in pairs(spec.cases) do
    local raw=witness_view(case)
    local before=J.encode(raw)
    local r=assert(Core.review_prepared(raw,#case.protected,case.filter and 'filtered' or 'unfiltered'))
    local actual={r.eligible_raw_returns,r.closeout.removed_by_recipe or J.null,r.inside_pavement,
        r.density and r.density.covered or J.null,r.cloud_pass,r.closeout.passed,r.closeout.next}
    if r.cloud_pass==nil then actual[5]=J.null end
    assert(J.encode(actual)==J.encode(witness.reports[name]),name..': '..J.encode(actual))
    assert(J.encode(raw)==before,name..' mutated the input')
    reports[name]=r
    number=number+1
end
assert(number==5)
assert(J.encode(reports.west_offloaded)==J.encode(reports.middle_still_pending))
assert(J.encode(reports.full_filter_off.derived_ids)==J.encode(reports.full_same_batches_filter_on.derived_ids))
assert(#reports.full_filter_off.retained_ids==6016 and #reports.full_same_batches_filter_on.retained_ids==6015)
assert(reports.full_filter_off.retained_ids[3006]==3006)
assert(reports.full_same_batches_filter_on.retained_ids[3006]==3007)
print('GSA_MTA_RAIN_CUMULATIVE_OFFICE_PASS 5')

-- Verify exact retained IDs against the original bounded implementation,
-- including dark and soon-to-be-cropped support near a bucket seam.
local function match(raw)
    local state=assert(Core.review_prepared(raw,1,'filtered'))
    local original=GSA.rain_recipe.review_original_office(raw,'filtered',site)
    assert(J.encode(state.retained_ids)==J.encode(original.retained_ids))
    assert(J.encode(state.derived_ids)==J.encode(original.derived_ids))
    return state
end
local boundary={}
append(boundary,{lo[1]+0.02,lo[2]+0.49,road})
append(boundary,{lo[1]-0.02,lo[2]+0.51,road},0.05)
append(boundary,{lo[1]+0.02,lo[2]+0.89,road},0.05)
assert(J.encode(match(boundary).derived_ids)=='[1]')
local dense={}
for i=1,224 do
    append(dense,{lo[1]-0.32+(i%19)*0.13,lo[2]-0.17+(i%7)*0.15,road+(i%29)*0.048},
        i%3==0 and 0.1 or 0.75)
end
match(dense)
assert(not Core.review_prepared(boundary,0,'filtered'))
assert(not Core.review_prepared({[2]=boundary[1]},1,'filtered'))
assert(not Core.review_prepared(boundary,1,'other'))
assert(not Core.review_prepared(boundary,0/0,'filtered'))
local overflow={}; for i=1,7201 do overflow[i]=boundary[1] end
assert(not Core.review_prepared(overflow,1,'filtered'))
assert(not pcall(GSA.rain_recipe.review_original_office,overflow,'filtered',site))
print('GSA_MTA_RAIN_CUMULATIVE_NEIGHBORS_PASS')

-- The player sees the measured fixture outcomes without re-running the
-- full scan on the server thread or reading anything about the player.
local guest,second,ped={},{},{}
local handler,inbox=nil,{}
function addCommandHandler(name,cb) assert(name=='gsarainpractice' and not handler);handler=cb end
function isElement(player) return player==guest or player==second or player==ped end
function getElementType(player) return player==ped and 'ped' or 'player' end
function outputChatBox(msg,to)
    assert(to==guest or to==second)
    assert(#msg<=256)
    inbox[to]=inbox[to] or {}
    table.insert(inbox[to],msg)
end
function getElementPosition() error('prepared comparison read a live position') end
function getPlayerAccount() error('prepared comparison read an account') end
function triggerClientEvent() error('prepared comparison triggered a live action') end
Core.review_prepared=function() error('chat lesson recalculated the full review') end
dofile(source..'/server/rain_practice.lua')
handler(false,'gsarainpractice','layout','cumulative')
handler(ped,'gsarainpractice','layout','cumulative')
assert(next(inbox)==nil)
handler(guest,'gsarainpractice','layout','cumulative')
assert(not inbox[second] and #inbox[guest]==5)
local function contains(row,part) assert(inbox[guest][row]:find(part,1,true),inbox[guest][row]) end
local west=reports.west_offloaded
local pending=reports.middle_still_pending
local all_off=reports.full_filter_off
local all_on=reports.full_same_batches_filter_on
local function facts(row,report)
    contains(row,string.format('%d raw, %d removed by the recipe, %d in pavement, %d/%d cells',
        report.eligible_raw_returns,report.closeout.removed_by_recipe,report.inside_pavement,
        report.density.covered,report.density.useful_cells))
end
assert(not reports.nothing_protected.closeout.report_available)
contains(1,'No protected upload: no Office report')
facts(2,west)
assert(not west.cloud_pass); contains(2,'Geometry fails')
contains(3,string.format('unchanged (%d raw, %d/%d cells)',
    pending.eligible_raw_returns,pending.density.covered,pending.density.useful_cells))
facts(4,all_off)
assert(all_off.cloud_pass and not all_off.closeout.passed)
contains(4,'Geometry passes but the report is not eligible')
facts(5,all_on)
assert(all_on.closeout.passed); contains(5,'does not submit or pay')
handler(second,'gsarainpractice','layout','cumulative')
assert(J.encode(inbox[second])==J.encode(inbox[guest]))
print('GSA_MTA_RAIN_CUMULATIVE_OFFICE_PRACTICE_PASS')
