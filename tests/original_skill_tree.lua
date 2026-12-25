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

local commands,lines={},{}
local player={account={}}
function addCommandHandler(name,handler) commands[name]=handler end
function isElement(p) return p==player end
function getElementType(_) return 'player' end
function getPlayerAccount(p) return p.account end
function isGuestAccount(a) return a.guest==true end
function outputChatBox(s,p) assert(p==player and #s<200);lines[#lines+1]=s end
function setAccountData() error('Skill reference must not write campaign data') end
GSA.story={load=function(p,id)
    if p.account.broken then return nil,nil,'invalid_save' end
    return {xp=id=='HIST-01' and 100 or id=='HIST-02' and 100 or id=='HIST-03' and 125 or 180},p.account
end}
GSA.progression={view=function(c) return {story_xp=c.xp} end}
GSA.university_commission={earned=function(a) if a.bad_university then return nil end;return {xp=750} end}
GSA.drainage_commission={earned=function(a) if a.corrupt then return nil end;return {xp=245} end}
dofile(root..'/server/skill_budget_reference.lua')
local cmd=assert(commands.gsaskillbook)
local function invoke(...)
    lines={};cmd(player,'gsaskillbook',...);return lines
end
local function has(rows,fragment)
    for _,line in ipairs(rows) do if line:find(fragment,1,true) then return true end end
    return false
end
for _,lang in ipairs({'en','pt'}) do
    local rows=invoke('career',lang)
    assert(#rows==9 and has(rows,'505') and has(rows,'750') and has(rows,'245') and has(rows,'1500') and has(rows,'3'))
    for _,case in ipairs(data.cases) do
        local values={}
        for _,track in ipairs(data.tracks) do values[#values+1]=case.ranks[track.id] end
        rows=invoke('example',lang,tostring(case.total_xp),table.concat(values,','),case.request_track)
        assert(#rows==10)
        if case.expected.success then assert(has(rows,lang=='pt' and ('Chegaria ao nível '..case.expected.new_rank) or ('Would reach rank '..case.expected.new_rank)))
        elseif case.expected.reason_key=='progression.error.track_maxed' then assert(has(rows,lang=='pt' and 'limite verificado' or 'cap checked'))
        else assert(has(rows,lang=='pt' and 'Não há ponto' or 'No available skill point')) end
    end
end
player.account.corrupt=true;assert(#invoke('career','en')==1 and has(lines,'Could not verify'))
player.account.corrupt=nil;player.account.bad_university=true;assert(#invoke('career','en')==1 and has(lines,'Could not verify'))
player.account.bad_university=nil;player.account.broken=true;assert(#invoke('career','en')==1 and has(lines,'Could not verify'))
player.account.broken=nil;player.account.guest=true;assert(#invoke('career','pt')==1 and has(lines,'Não foi possível'))
player.account.guest=nil
assert(#invoke('example','en','499','0,0,0,0,0,4','Navigation')==2 and has(lines,'Use /gsaskillbook'))
assert(#invoke('example','en','499','0,0,0,0,0,0','invalid')==2 and has(lines,'Use /gsaskillbook'))
print('GSA_MTA_SKILL_BUDGET_COMMAND_PASS 14 2')
