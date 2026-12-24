-- Exact original reference, gsa-spec 8bd859d9f688caadfa2566851f97ef9b100e28ca.
-- Local coordinates only. Never place world objects or grant a reward here.
local S=GSA.science
local C={}
GSA.collectibleCoordinates=C
local landmarks={
    ['landmark_old_center_zero_stone']={position_enu_m={500250,7400250,100.5},geopedia_entry_id='geopedia_landmark_zero_stone',reward_coords=25,region='old_center',available_in_original_mvp=true},
    ['landmark_old_center_clock_tower']={position_enu_m={500120,7400180,100.5},geopedia_entry_id='geopedia_landmark_clock_tower',reward_coords=25,region='old_center',available_in_original_mvp=true},
    ['landmark_port_customs_pillar']={position_enu_m={500680,7400120,100},geopedia_entry_id='geopedia_datum_projection',reward_coords=25,region='porto',available_in_original_mvp=false},
    ['landmark_port_lighthouse_bench']={position_enu_m={500760,7400040,101},geopedia_entry_id='geopedia_heights',reward_coords=25,region='porto',available_in_original_mvp=false},
    ['landmark_waterfront_tide_gauge']={position_enu_m={500150,7399720,99.5},geopedia_entry_id='geopedia_heights',reward_coords=25,region='orla',available_in_original_mvp=false},
    ['landmark_waterfront_promenade_obelisk']={position_enu_m={500420,7399680,100},geopedia_entry_id='geopedia_datum_projection',reward_coords=25,region='orla',available_in_original_mvp=false},
    ['landmark_hills_triangulation_beacon']={position_enu_m={500460,7400820,145},geopedia_entry_id='geopedia_heights',reward_coords=25,region='serra',available_in_original_mvp=false},
    ['landmark_hills_viaduct_monolith']={position_enu_m={500610,7400950,142},geopedia_entry_id='geopedia_control_vs_check',reward_coords=25,region='serra',available_in_original_mvp=false},
}
local cards={
    ['card_mercator']={position_enu_m={500075,7400125,100},geopedia_entry_id='geopedia_card_mercator',reward_coords=0},
    ['card_robinson']={position_enu_m={500190,7400220,100},geopedia_entry_id='geopedia_card_robinson',reward_coords=0},
    ['card_gall_peters']={position_enu_m={500315,7400190,100},geopedia_entry_id='geopedia_card_gall_peters',reward_coords=0},
    ['card_utm']={position_enu_m={500405,7400310,100},geopedia_entry_id='geopedia_card_utm',reward_coords=0},
    ['card_lambert']={position_enu_m={500260,7400430,100},geopedia_entry_id='geopedia_card_lambert',reward_coords=0},
    ['card_stereographic']={position_enu_m={500130,7400385,100},geopedia_entry_id='geopedia_card_stereographic',reward_coords=0},
}
local candidates={
    {500045,7400035,100},
    {500155,7400080,100},
    {500265,7400145,100},
    {500340,7400270,100},
    {500410,7400380,100},
    {500110,7400420,100},
    {500290,7400310,100},
}

local function result(row,id)
    if not row then return nil,'unknown_collectible' end
    local p=row.position_enu_m
    local copy={p[1],p[2],p[3]}
    return {id=id,datum_id=S.datum_id,position_enu_m=copy,
        engine_xyz_m=S.to_engine(copy),geopedia_entry_id=row.geopedia_entry_id,
        region=row.region,available_in_original_mvp=row.available_in_original_mvp,
        reference_reward_coords=row.reward_coords}
end

function C.landmark(id) return result(landmarks[id],id) end
function C.projectionCard(id) return result(cards[id],id) end

-- Only day/slot coordinates, not the ledger or accessibility. Restrict the
-- reference to the original signed-int arithmetic's nonoverflow domain.
function C.egg(day,slot)
    if type(day)~='number' or day<0 or day>715827881 or day%1~=0
        or type(slot)~='number' or slot<0 or slot>4 or slot%1~=0 then
        return nil,'invalid_original_day_or_slot'
    end
    local index=(3*day+slot)%7
    local r=result({position_enu_m=candidates[index+1],reward_coords=10},
        string.format('egg_day_%03d_slot_%02d',day,slot))
    r.day_index,r.slot,r.candidate_index=day,slot,index
    return r
end

