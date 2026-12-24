local root,filename=assert(arg[1]),assert(arg[2])
dofile(root..'/core/codec.lua')
dofile(root..'/core/original_skill_tree.lua')
local Q,J=GSA.originalSkillTree,GSA.codec
local f=assert(io.open(filename,'rb'));local data=J.decode(f:read('*a'));f:close()
assert(data.scope=='original_core_skill_budget_reference_only')
assert(data.source.original_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(data.xp_per_skill_point==500 and data.max_rank==3 and data.benefit_per_rank==0.1)
assert(#data.tracks==6 and #data.cases==14)
for _,case in ipairs(data.cases) do
    local saved=J.encode(case)
    local result=assert(Q.reference(case.total_xp,case.ranks,case.request_track))
    assert(J.encode(result)==J.encode(case.expected),case.id)
    local inspection=assert(Q.inspect(case.total_xp,case.ranks))
    assert(inspection.earned==result.earned and inspection.spent==result.spent and inspection.available==result.available)
    for i,row in ipairs(inspection.tracks) do
        local original=data.tracks[i]
        assert(row.id==original.id and row.effect_key==original.effect_key)
        assert(row.rank==case.ranks[row.id] and math.abs(row.benefit_fraction-row.rank*data.benefit_per_rank)<1e-15)
        assert(row.non_scientific_guarantee_key==data.non_scientific_guarantee_key)
    end
    inspection.tracks[1].rank=999
    assert(Q.inspect(case.total_xp,case.ranks).tracks[1].rank==case.ranks[data.tracks[1].id])
    assert(J.encode(case)==saved)
end
local seq=data.original_test_sequence
local rank={}
for _,row in ipairs(data.tracks) do rank[row.id]=0 end
for _,track in ipairs(seq.requests) do
    local next=assert(Q.reference(seq.total_xp,rank,track));assert(next.success)
    assert(rank[track]==next.new_rank-1)
    rank[track]=next.new_rank -- detached test caller, not the production helper
end
assert(J.encode(rank)==J.encode(seq.final_ranks))
local inspection=Q.inspect(seq.total_xp,rank)
assert(inspection.earned==7 and inspection.spent==7 and inspection.available==0)
local function changed(k,v)
    local copy={};for key,value in pairs(rank) do copy[key]=value end;copy[k]=v;return copy
end
assert(not Q.inspect(1.5,rank) and not Q.inspect(math.huge,rank) and not Q.inspect(0/0,rank))
assert(not Q.inspect(2147483648,rank) and not Q.inspect(0,{}))
for _,pair in ipairs({{'NightShift',4},{'NightShift',-1},{'NightShift',0.5},{'NightShift','1'},{'unexpected',0},{'NightShift',math.huge},{'NightShift',0/0}}) do
    assert(not Q.inspect(3500,changed(pair[1],pair[2])))
end
assert(not Q.reference(3500,rank,'unknown'))
assert(GSA.ledger==nil and GSA.progression==nil and GSA.quality==nil)
for key in pairs(Q) do assert(key=='reference' or key=='inspect') end
print('GSA_MTA_ORIGINAL_SKILL_TREE_PASS 6 14 7')
