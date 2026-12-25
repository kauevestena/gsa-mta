local resource,fixture=assert(arg[1]),assert(arg[2])
dofile(resource..'/core/codec.lua')
local J=GSA.codec
local F=dofile(resource..'/core/story_image_fraction.lua')
local C=dofile(resource..'/core/story_photo_coverage.lua')
local R=dofile(resource..'/core/story_selected_privacy.lua')
local file=assert(io.open(fixture,'rb'))
local suite=J.decode(file:read('*a'));file:close()
assert(suite.suite=='hist-01-selected-privacy/0.1.0')
local function copy(v) return J.decode(J.encode(v)) end
local function run(source,recipe,submission) return R.evaluate(source,recipe,submission,F,C,J) end
local before=J.encode(suite)
for _,case in ipairs(suite.cases) do
    local source=copy(suite.protected)
    for _,record in ipairs(source) do
        if case.all_rejected then record.valid=false;record.facades={};record.cells={} end
        for k,v in pairs(case.overrides[record.id] or {}) do record[k]=copy(v) end
    end
    local raw=J.encode(source)
    for _,recipe in ipairs({'keep-all','prune-rejected'}) do
        local result=run(source,recipe,suite.source_format)
        assert(J.encode(result)==J.encode(case.expected[recipe]),case.id..':'..recipe)
        assert(J.encode(source)==raw,'mutated prepared source')
    end
end
assert(J.encode(suite)==before)
local source=copy(suite.protected)
source[#source+1]=copy(source[1])
assert(J.encode(run(source,'keep-all',suite.source_format))==J.encode(run(suite.protected,'keep-all',suite.source_format)))
source[#source].valid=false
assert(not pcall(run,source,'keep-all',suite.source_format))
source=copy(suite.protected);source[1].masks=nil
assert(not pcall(run,source,'prune-rejected',suite.source_format))
source=copy(suite.protected);source[1].thumbnail_full_texture_persisted=nil
assert(run(source,'prune-rejected',suite.source_format).format_valid==false)
assert(not pcall(run,{},'prune-rejected',suite.source_format))
print('GSA_MTA_HIST01_SELECTED_PRIVACY_PASS 12 4')
