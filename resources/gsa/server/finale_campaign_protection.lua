-- Server account adapter for the original finale's independent marker.
-- No event registration and no release or advancement here.
local P={}
GSA.finale_campaign_protection=P
local Receipt=assert(GSA.finale_campaign_receipt)
local transfer={accepted=true,collecting=true,rework=true}

function P.bind(player,read_storage,current_assignment)
    if type(current_assignment)~='function' then return nil end
    local function account()
        if not isElement(player) or getElementType(player)~='player' then return nil end
        local a=getPlayerAccount(player)
        return a and not isGuestAccount(a) and a or nil
    end
    local owner=account()
    if not owner then return nil end
    local career=getAccountName(owner)
    local function owns(assignment)
        if account()~=owner or getAccountName(owner)~=career then return false end
        local a=current_assignment(player,owner)
        return type(a)=='table' and a.id==assignment and a.contract=='HIST-11'
            and a.area=='sao_datum_final_corridors' and a.product=='pavement_profile'
            and a.mode=='van' and transfer[a.state]==true and a.expired==false
    end
    return Receipt.bind(career,owns,read_storage,
        function(key) return getAccountData(owner,key) end,
        function(key,data) return setAccountData(owner,key,data) end,
        function(bytes) return hash('sha256',bytes) end)
end
