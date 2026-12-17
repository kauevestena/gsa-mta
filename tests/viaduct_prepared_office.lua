local resource, height_fixture = assert(arg[1]), assert(arg[2])
for _, path in ipairs({'codec','viaduct_height_form','port_works_review','finale_sector_cloud_grid',
    'viaduct_underside_grid','viaduct_prepared_office'}) do
    dofile(resource..'/core/'..path..'.lua')
end
local V, J = GSA.viaduct_prepared_office, GSA.codec
local file = assert(io.open(height_fixture, 'rb'))
local height = J.decode(file:read('*a'))
assert(file:close())
assert(height.suite == 'hist-07-height-form/0.1.0')
local forms = {}
for _, case in ipairs(height.cases) do forms[case.id] = case.submissions end

local function fixture(covered, total, panel_errors)
    local rows = {}
    local function push(east, north, up)
        local id = #rows+1
        rows[id] = {id=id,time_s=id*.001,number=1,east=east,north=north,up=up,spurious_rain=false}
    end
    for cell = 0, covered-1 do
        local east, north = 500631+2*(cell%50),7401199+2*math.floor(cell/50)
        local count = cell == 0 and (20+total-covered*20-15) or 20
        for _ = 1, count do push(east,north,105.6) end
    end
    for panel=1,3 do
        for _=1,5 do push(500620+30*panel,7401200,105.6-.04*(panel+1)+panel_errors[panel]) end
    end
    return rows
end

local exact, protocol = fixture(90,2000,{0,0,0}), {'protected-01'}
local before = J.encode(exact)
local function review(rows, ids, mode)
    local original = assert(V.review({samples=rows,batch_ids=ids},height.published_controls,forms[mode]))
    local stream = V.accumulator()
    for _, point in ipairs(rows) do assert(stream.add(point) ~= nil) end
    local streamed = assert(stream.finish(ids,height.published_controls,forms[mode]))
    assert(J.encode(original) == J.encode(streamed), mode)
    assert(stream.finish(ids,height.published_controls,forms[mode]) == nil)
    return original
end
local pass = review(exact,protocol,'correct')
assert(pass.all_checks_pass and pass.cloud_passed and pass.format_valid and pass.grid.point_count == 2000)
assert(pass.panels.absolute == 'passed' and pass.panels.relative == 'passed')
assert(J.encode(exact) == before, 'Office review mutated prepared rows')
local swapped = review(exact,protocol,'one-control-swapped')
assert(swapped.cloud_passed and not swapped.all_checks_pass
    and swapped.heights.reason_key == 'cq.error.vertical_reference_h_and_orthometric_H_swapped')
local no_ids = review(exact,{},'correct')
assert(no_ids.cloud_passed and no_ids.heights.height_gate_passed and not no_ids.format_valid and not no_ids.all_checks_pass)
local short = review(fixture(89,2000,{0,0,0}),protocol,'correct')
assert(short.grid.density_pass and not short.grid.coverage_pass and not short.all_checks_pass)
local low_mean = review(fixture(90,1999,{0,0,0}),protocol,'correct')
assert(low_mean.grid.coverage_pass and not low_mean.grid.density_pass and not low_mean.all_checks_pass)
local common = review(fixture(90,2000,{.21,.21,.21}),protocol,'correct')
assert(common.panels.absolute == 'failed' and common.panels.relative == 'passed' and not common.all_checks_pass)
local opposite = review(fixture(90,2000,{.12,-.12,.12}),protocol,'correct')
assert(opposite.panels.absolute == 'passed' and opposite.panels.relative == 'failed' and not opposite.all_checks_pass)
local duplicated = fixture(90,2000,{0,0,0})
duplicated[#duplicated-5].time_s = duplicated[#duplicated-6].time_s
local dedup = review(duplicated,protocol,'correct')
assert(dedup.grid.point_count == 1999 and dedup.panels.plane_counts[2] == 4
    and dedup.panels.relative == 'passed' and not dedup.all_checks_pass)
table.insert(exact,1,{id=1,time_s=.001,number=1,east=500631,north=7401199,up=104,spurious_rain=false})
table.insert(exact,1,{id=2,time_s=.002,number=1,east=500631,north=7401199,up=105.6,spurious_rain=true})
assert(review(exact,protocol,'correct').grid.point_count == 2000)
print('GSA_MTA_VIADUCT_PREPARED_OFFICE_PASS independent gates, no settlement')

local broken = V.accumulator()
assert(broken.add(exact[3]))
assert(broken.add({east=500650, north=7401200, up=105.52, spurious_rain=false}) == nil)
assert(broken.finish(protocol,height.published_controls,forms.correct) == nil)
local malformed = V.accumulator()
assert(malformed.finish({[1]='protected-1', [3]='protected-2'},height.published_controls,forms.correct) == nil)
assert(malformed.finish(protocol,height.published_controls,forms.correct) == nil)
assert(review({}, {}, 'correct').all_checks_pass == false)
print('GSA_MTA_VIADUCT_PREPARED_OFFICE_STREAM_PASS')
