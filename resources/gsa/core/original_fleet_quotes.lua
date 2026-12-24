-- Original GSA quote reference, gsa-spec #244 at
-- 70a640ec3347ea776ee141d7728276cdcbaa819d. No ledger or world writes.
local Q={}
GSA.originalFleetQuote=Q
local catalog={
    handcart={price=0,level=0,global=0},
    bicycle={price=400,level=1,global=0,coreStory='HIST-02'},
    scooter={price=1200,level=2,global=0,coreStory='HIST-03'},
    car={price=4500,level=3,global=10,cityStory='HIST-04'},
    kombi={price=14000,level=4,global=0,client=20,cityStory='HIST-05'},
    pickup={price=30000,level=5,global=40,cityStory='HIST-07'},
    van={price=60000,level=6,global=60,cityStory='HIST-10'}
}
function Q.basePrice(id)
    return catalog[id] and catalog[id].price
end

function Q.price(id,rep)
    local base=Q.basePrice(id)
    if not base or type(rep)~='number' or math.abs(rep)==math.huge or rep~=math.floor(rep) then return nil end
    -- Preserve the exact existing MTA multiplication and nonnegative
    -- midpoint rounding; integer-rational reassociation can differ by
    -- a Coord when the original binary64 product lies just below a half.
    local fraction=math.min(math.max(0,rep)/1000,0.15)
    local discount=math.floor(base*fraction+0.5)
    return base-discount,discount
end

local function contains(values,id)
    for _,value in ipairs(values or {}) do if value==id then return true end end
    return false
end

-- Prepared original coordinator/city quote. Later tiers remain reference
-- only in MTA until actual supported missions, routes and purchases exist.
function Q.reference(input)
    if type(input)~='table' then return nil end
    local row=catalog[input.platform]
    local final,discount=Q.price(input.platform,input.global_reputation)
    if not row or not final then return nil end
    local reason
    if row.coreStory and not contains(input.completed_missions,row.coreStory)
        and not contains(input.progression_story_unlocks,row.coreStory) then
        reason='shop.error.story_prerequisite_missing'
    elseif row.global>0 and input.global_reputation<row.global then
        reason='shop.error.reputation_prerequisite_missing'
    elseif row.client and (input.city_hall_reputation or 0)<row.client then
        reason='shop.error.client_reputation_prerequisite_missing'
    end
    local city=input.sandbox==true or not row.cityStory or contains(input.completed_missions,row.cityStory)
    return {core_unlocked=not reason,city_story_unlocked=city,core_lock_reason=reason or GSA.codec.null,
        discount_coords=discount,final_price_coords=final,
        eligible_before_debit=not reason and city and not input.already_owned}
end
