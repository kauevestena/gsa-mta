-- Original core skill reference, gsa-spec #248 (54bc86dcad7fdb59ab000ec3ea1b5d6d3e9ecd47).
-- Pure prepared-state inspection. No account, reward, XP, rank or QC writes.
GSA = GSA or {}
local Q = {}
GSA.originalSkillTree = Q
local tracks = {
    {'DefensiveDriving','skill.defensive_driving.impact_fine_reduction'},
    {'Navigation','skill.navigation.autonomy_efficiency'},
    {'Calibration','skill.calibration.fee_reduction'},
    {'Processing','skill.processing.time_reduction'},
    {'Negotiation','skill.negotiation.service_discount'},
    {'NightShift','skill.night_shift.night_stamina_bonus'}
}
local known = {}
for _,row in ipairs(tracks) do known[row[1]]=true end

local function integer(n,low,high)
    return type(n)=='number' and n>=low and n<=high and n==math.floor(n)
end

function Q.inspect(xp,ranks)
    if not integer(xp,-2147483648,2147483647) or type(ranks)~='table' then return nil end
    for id in pairs(ranks) do if not known[id] then return nil end end
    local spent, rows=0,{}
    for _,row in ipairs(tracks) do
        local rank=ranks[row[1]]
        if not integer(rank,0,3) then return nil end
        spent=spent+rank
        rows[#rows+1]={id=row[1],rank=rank,benefit_fraction=0.10*rank,
            effect_key=row[2],non_scientific_guarantee_key='skill.guarantee.no_qc_mutation'}
    end
    local earned=math.floor(math.max(0,xp)/500)
    return {earned=earned,spent=spent,available=math.max(0,earned-spent),tracks=rows}
end

-- Prepared outcome only. The caller's ranks are not changed, and no
-- transaction or gameplay benefit is applied. Cap rejection precedes budget.
function Q.reference(xp,ranks,track)
    local summary=Q.inspect(xp,ranks)
    if not summary or not known[track] then return nil end
    local current=ranks[track]
    local reason
    if current>=3 then reason='progression.error.track_maxed'
    elseif summary.available<=0 then reason='progression.error.insufficient_skill_points' end
    return {earned=summary.earned,spent=summary.spent,available=summary.available,
        success=reason==nil,new_rank=current+(reason and 0 or 1),reason_key=reason or GSA.codec.null}
end
