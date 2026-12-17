local resource, height_path, input_path, expected_path = assert(arg[1]), assert(arg[2]), assert(arg[3]), assert(arg[4])
for _, name in ipairs({'codec','viaduct_height_form','port_works_review','finale_sector_cloud_grid',
    'viaduct_underside_grid','viaduct_prepared_office'}) do
    dofile(resource..'/core/'..name..'.lua')
end
local Office, J=GSA.viaduct_prepared_office,GSA.codec
local function read(path)
    local f=assert(io.open(path,'rb'))
    local report=J.decode(f:read('*a'))
    assert(f:close())
    return report
end
local inputs, expected, height=read(input_path),read(expected_path),read(height_path)
assert(inputs.suite=='hist-07-viaduct-recollection/0.1.0' and expected.suite==inputs.suite)
local forms={}
for _, case in ipairs(height.cases) do forms[case.id]=case.submissions end

local function fixture(case)
    local counts, sparse, points={}, {}, {}
    for _,cell in ipairs(case.sparse_cell_indices) do sparse[50*cell[2]+cell[1]+1]=true end
    local add_to,remain=nil,case.eligible_distinct_returns
    for i=1,100 do
        counts[i]=sparse[i] and 0 or 20
        if counts[i]>0 and not add_to then add_to=i end
        remain=remain-counts[i]
    end
    local function record(east,north,up)
        local id=#points+1
        points[id]={id=id,time_s=id*.001,number=1,east=east,north=north,up=up,spurious_rain=false}
    end
    for panel=1,3 do
        local e=500620+30*panel
        local cell=51+(e-500630)/2
        -- Main cell centers are deliberately outside the +/-0.8 m panels.
        -- Reserve five of this cell's returns for its measured panel.
        if counts[cell]>=5 then counts[cell]=counts[cell]-5 else remain=remain-5 end
        local h=105.6-.04*(panel+1)+(case.panel_checks_passed and 0 or .21)
        for _=1,5 do record(e+.1,7401200.1,h) end
    end
    assert(remain>=0)
    counts[add_to]=counts[add_to]+remain
    for i,n in ipairs(counts) do
        local e, north=500631+2*((i-1)%50),7401199+2*math.floor((i-1)/50)
        for _=1,n do record(e,north,105.6) end
    end
    assert(#points==case.eligible_distinct_returns)
    return points
end

for _,case in ipairs(inputs.cases) do
    local result=assert(Office.review({batch_ids={'receipt-1'},samples=fixture(case)},
        height.published_controls,forms[case.height_form_passed and 'correct' or 'one-control-swapped']))
    local want=assert(expected.cases[case.id])
    assert(result.grid.covered_cells==want.covered_cells and result.grid.mean_density==want.mean_density,case.id)
    assert(result.cloud_passed==want.cloud_passed and result.heights.height_gate_passed==case.height_form_passed,case.id)
    local spans={}
    for i,s in ipairs(result.recollection_sections) do spans[i]={s.start_m,s.end_m} end
    assert(J.encode(spans)==J.encode(want.sections_m),case.id)
end
print('GSA_MTA_VIADUCT_RECOLLECTION_PASS five Office cases, no rule changes')
