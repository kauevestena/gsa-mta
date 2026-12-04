-- Career profile: delivered-contract ledger, equipment purchases and unlocks.
-- The Coords balance is derived (payments minus purchase prices), never
-- stored, so a repeated delivery or purchase cannot create or destroy money.
local K,J=GSA.contracts,GSA.codec
local C={}
GSA.career=C

function C.new()
    -- calm: the PLAY-04 variant without hazard interruptions.
    return {schema_version=1,active=K.training,delivered={},purchases={},calm=false}
end
function C.balance(c)
    local total=0
    for _,entry in pairs(c.delivered) do total=total+entry.payment end
    for _,id in ipairs(c.purchases) do total=total-K.item[id].price end
    return total
end
function C.owns(c,item)
    if item=='handheld' or item==GSA.facades.standard then return true end
    for _,id in ipairs(c.purchases) do if id==item then return true end end
    return false
end
-- Training lends every mount and lens; paid contracts use owned equipment.
function C.may_use(c,contract,item)
    return contract.training==true or C.owns(c,item)
end
function C.available(c,contract)
    for _,id in ipairs(contract.requires or {}) do
        if not c.delivered[id] then return false,id end
    end
    return true
end
function C.status(c,contract)
    if c.delivered[contract.id] then return 'delivered' end
    if not C.available(c,contract) then return 'locked' end
    if c.active==contract.id then return 'active' end
    return 'available'
end
-- Idempotent: one ledger entry per contract, keyed by contract id. The
-- payment must be a reachable settlement for the contract and its stars.
function C.credit(c,contract_id,payment,stars)
    local contract=K.get(contract_id)
    assert(contract and K.valid_payment(contract,payment,stars),'invalid credit')
    if c.delivered[contract_id] then return false,'already_credited' end
    c.delivered[contract_id]={payment=payment,stars=stars}
    return true
end
function C.select(c,contract_id)
    local contract=K.get(contract_id)
    if not contract then return false,'unknown_contract' end
    local ok,missing=C.available(c,contract)
    if not ok then return false,'requires '..K.get(missing).title end
    c.active=contract_id
    return true
end
function C.buy(c,item)
    local entry=K.item[item]
    if not entry then return false,'unknown_item' end
    if C.owns(c,item) then return false,'already_owned' end
    if C.balance(c)<entry.price then return false,'insufficient_coords' end
    c.purchases[#c.purchases+1]=item
    return true
end
function C.restore(raw)
    local d=J.decode(raw)
    assert(type(d)=='table' and d.schema_version==1 and type(d.active)=='string' and K.get(d.active)
        and type(d.delivered)=='table' and type(d.purchases)=='table'
        and (d.calm==nil or type(d.calm)=='boolean'),'invalid career save')
    local c=C.new()
    for id,entry in pairs(d.delivered) do
        assert(type(entry)=='table','invalid ledger entry')
        assert(C.credit(c,id,entry.payment,entry.stars),'invalid ledger entry')
    end
    for _,item in ipairs(d.purchases) do
        assert(K.item[item] and not C.owns(c,item),'invalid purchase')
        c.purchases[#c.purchases+1]=item
    end
    assert(#c.purchases==#d.purchases,'invalid purchases')
    assert(C.balance(c)>=0,'negative balance')
    assert(C.available(c,K.get(d.active)),'locked active contract')
    c.active=d.active
    c.calm=d.calm==true
    return c
end
