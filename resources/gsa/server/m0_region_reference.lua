-- Exact original M0 proxy reference, not the playable city.
-- gsa-spec 7b6c15bcec102f56c2afb63812a266fc85d46a71
-- fixtures/original-m0-regions/0.1.0/*.json
local regions = {
    {id="old_center", lo={500000, 7400000, 90}, hi={501000, 7401000, 150}, areas={"commerce_street_facades", "commerce_street_drainage", "commerce_street_sidewalks", "commerce_street_signs", "central_park_calm", "old_center_ring_avenue"}, features={
        {"facade_01", "commerce_street_facades", "commerce_facade_planes", "building_facade", "concrete", {500020, 7400005, 101}, {"facade", "privacy_review"}, false},
        {"facade_02", "commerce_street_facades", "commerce_facade_planes", "building_facade", "concrete", {500030, 7400005, 101}, {"facade", "privacy_review"}, false},
        {"facade_03", "commerce_street_facades", "commerce_facade_planes", "building_facade", "concrete", {500040, 7400005, 101}, {"facade", "privacy_review"}, false},
        {"facade_04", "commerce_street_facades", "commerce_facade_planes", "building_facade", "concrete", {500050, 7400005, 101}, {"facade", "privacy_review"}, false},
        {"facade_05", "commerce_street_facades", "commerce_facade_planes", "building_facade", "concrete", {500060, 7400005, 101}, {"facade", "privacy_review"}, false},
        {"facade_06", "commerce_street_facades", "commerce_facade_planes", "building_facade", "concrete", {500070, 7400005, 101}, {"facade", "privacy_review"}, false},
        {"facade_07", "commerce_street_facades", "commerce_facade_planes", "building_facade", "concrete", {500080, 7400005, 101}, {"facade", "privacy_review"}, false},
        {"facade_08", "commerce_street_facades", "commerce_facade_planes", "building_facade", "concrete", {500090, 7400005, 101}, {"facade", "privacy_review"}, false},
        {"facade_09", "commerce_street_facades", "commerce_facade_planes", "building_facade", "concrete", {500100, 7400005, 101}, {"facade", "privacy_review"}, false},
        {"facade_10", "commerce_street_facades", "commerce_facade_planes", "building_facade", "concrete", {500110, 7400005, 101}, {"facade", "privacy_review"}, false},
        {"facade_11", "commerce_street_facades", "commerce_facade_planes", "building_facade", "concrete", {500120, 7400005, 101}, {"facade", "privacy_review"}, false},
        {"facade_12", "commerce_street_facades", "commerce_facade_planes", "building_facade", "concrete", {500130, 7400005, 101}, {"facade", "privacy_review"}, false},
        {"facade_13", "commerce_street_facades", "commerce_facade_planes", "building_facade", "concrete", {500140, 7400005, 101}, {"facade", "privacy_review"}, false},
        {"facade_14", "commerce_street_facades", "commerce_facade_planes", "building_facade", "concrete", {500150, 7400005, 101}, {"facade", "privacy_review"}, false},
        {"facade_15", "commerce_street_facades", "commerce_facade_planes", "building_facade", "concrete", {500160, 7400005, 101}, {"facade", "privacy_review"}, false},
        {"facade_16", "commerce_street_facades", "commerce_facade_planes", "building_facade", "concrete", {500170, 7400005, 101}, {"facade", "privacy_review"}, false},
        {"facade_17", "commerce_street_facades", "commerce_facade_planes", "building_facade", "concrete", {500180, 7400005, 101}, {"facade", "privacy_review"}, false},
        {"facade_18", "commerce_street_facades", "commerce_facade_planes", "building_facade", "concrete", {500190, 7400005, 101}, {"facade", "privacy_review"}, false},
        {"facade_19", "commerce_street_facades", "commerce_facade_planes", "building_facade", "concrete", {500200, 7400005, 101}, {"facade", "privacy_review"}, false},
        {"facade_20", "commerce_street_facades", "commerce_facade_planes", "building_facade", "concrete", {500210, 7400005, 101}, {"facade", "privacy_review"}, false},
        {"manhole_01", "commerce_street_drainage", "commerce_drainage_surface", "manhole", "metal", {500020, 7400025, 100}, {"drainage", "manhole"}, false},
        {"manhole_02", "commerce_street_drainage", "commerce_drainage_surface", "manhole", "metal", {500035, 7400025, 100}, {"drainage", "manhole"}, false},
        {"manhole_03", "commerce_street_drainage", "commerce_drainage_surface", "manhole", "metal", {500050, 7400025, 100}, {"drainage", "manhole"}, false},
        {"manhole_04", "commerce_street_drainage", "commerce_drainage_surface", "manhole", "metal", {500065, 7400025, 100}, {"drainage", "manhole"}, false},
        {"manhole_05", "commerce_street_drainage", "commerce_drainage_surface", "manhole", "metal", {500080, 7400025, 100}, {"drainage", "manhole"}, false},
        {"manhole_06", "commerce_street_drainage", "commerce_drainage_surface", "manhole", "metal", {500095, 7400025, 100}, {"drainage", "manhole"}, false},
        {"manhole_07", "commerce_street_drainage", "commerce_drainage_surface", "manhole", "metal", {500110, 7400025, 100}, {"drainage", "manhole"}, false},
        {"manhole_08", "commerce_street_drainage", "commerce_drainage_surface", "manhole", "metal", {500125, 7400025, 100}, {"drainage", "manhole"}, false},
        {"manhole_09", "commerce_street_drainage", "commerce_drainage_surface", "manhole", "metal", {500140, 7400025, 100}, {"drainage", "manhole"}, false},
        {"manhole_10", "commerce_street_drainage", "commerce_drainage_surface", "manhole", "metal", {500155, 7400025, 100}, {"drainage", "manhole"}, false},
        {"manhole_11", "commerce_street_drainage", "commerce_drainage_surface", "manhole", "metal", {500170, 7400025, 100}, {"drainage", "manhole"}, false},
        {"manhole_12", "commerce_street_drainage", "commerce_drainage_surface", "manhole", "metal", {500185, 7400025, 100}, {"drainage", "manhole"}, false},
        {"sidewalk_seg_01", "commerce_street_sidewalks", "commerce_sidewalk_surface", "sidewalk_segment", "concrete", {500025, 7400015, 100.1}, {"sidewalk", "accessibility", "local_control"}, false},
        {"sidewalk_seg_02", "commerce_street_sidewalks", "commerce_sidewalk_surface", "sidewalk_segment", "concrete", {500050, 7400015, 100.1}, {"sidewalk", "accessibility", "local_control"}, false},
        {"sidewalk_seg_03", "commerce_street_sidewalks", "commerce_sidewalk_surface", "sidewalk_segment", "concrete", {500075, 7400015, 100.1}, {"sidewalk", "accessibility", "local_control"}, false},
        {"sidewalk_seg_04", "commerce_street_sidewalks", "commerce_sidewalk_surface", "sidewalk_segment", "concrete", {500100, 7400015, 100.1}, {"sidewalk", "accessibility", "local_control"}, false},
        {"sidewalk_seg_05", "commerce_street_sidewalks", "commerce_sidewalk_surface", "sidewalk_segment", "concrete", {500125, 7400015, 100.1}, {"sidewalk", "accessibility", "local_control"}, false},
        {"sidewalk_seg_06", "commerce_street_sidewalks", "commerce_sidewalk_surface", "sidewalk_segment", "concrete", {500150, 7400015, 100.1}, {"sidewalk", "accessibility", "local_control"}, false},
        {"sidewalk_seg_07", "commerce_street_sidewalks", "commerce_sidewalk_surface", "sidewalk_segment", "concrete", {500175, 7400015, 100.1}, {"sidewalk", "accessibility", "local_control"}, false},
        {"sidewalk_seg_08", "commerce_street_sidewalks", "commerce_sidewalk_surface", "sidewalk_segment", "concrete", {500200, 7400015, 100.1}, {"sidewalk", "accessibility", "local_control"}, false},
        {"sign_01", "commerce_street_signs", "commerce_sign_planes", "traffic_sign", "metal", {500035, 7400035, 102.5}, {"sign", "inventory_target"}, false},
        {"sign_02", "commerce_street_signs", "commerce_sign_planes", "traffic_sign", "metal", {500095, 7400080, 102.5}, {"sign", "inventory_target"}, false},
        {"sign_03", "commerce_street_signs", "commerce_sign_planes", "traffic_sign", "metal", {500165, 7400050, 102.5}, {"sign", "inventory_target"}, false},
        {"sign_04", "commerce_street_signs", "commerce_sign_planes", "traffic_sign", "metal", {500215, 7400140, 102.5}, {"sign", "inventory_target"}, false},
        {"sign_05", "commerce_street_signs", "commerce_sign_planes", "traffic_sign", "metal", {500280, 7400180, 102.5}, {"sign", "inventory_target"}, false},
        {"sign_06", "commerce_street_signs", "commerce_sign_planes", "traffic_sign", "metal", {500340, 7400110, 102.5}, {"sign", "inventory_target"}, false},
        {"sign_07", "commerce_street_signs", "commerce_sign_planes", "traffic_sign", "metal", {500390, 7400230, 102.5}, {"sign", "inventory_target"}, false},
        {"sign_08", "commerce_street_signs", "commerce_sign_planes", "traffic_sign", "metal", {500120, 7400280, 102.5}, {"sign", "inventory_target"}, false},
        {"sign_09", "commerce_street_signs", "commerce_sign_planes", "traffic_sign", "metal", {500240, 7400330, 102.5}, {"sign", "inventory_target"}, false},
        {"sign_10", "commerce_street_signs", "commerce_sign_planes", "traffic_sign", "metal", {500360, 7400370, 102.5}, {"sign", "inventory_target"}, false},
        {"sign_11", "commerce_street_signs", "commerce_sign_planes", "traffic_sign", "metal", {500440, 7400420, 102.5}, {"sign", "inventory_target"}, false},
        {"sign_12", "commerce_street_signs", "commerce_sign_planes", "traffic_sign", "metal", {500180, 7400450, 102.5}, {"sign", "inventory_target"}, false},
        {"park_bench_01", "central_park_calm", "central_park_planes", "park_feature", "wood", {500260, 7400260, 100.5}, {"park", "calm_target"}, false},
        {"park_bench_02", "central_park_calm", "central_park_planes", "park_feature", "wood", {500285, 7400265, 100.5}, {"park", "calm_target"}, false},
        {"park_bench_03", "central_park_calm", "central_park_planes", "park_feature", "wood", {500310, 7400290, 100.5}, {"park", "calm_target"}, false},
        {"park_bench_04", "central_park_calm", "central_park_planes", "park_feature", "wood", {500325, 7400325, 100.5}, {"park", "calm_target"}, false},
        {"ring_sign_01", "old_center_ring_avenue", "old_center_ring_surface", "traffic_sign", "metal", {500600, 7400120, 102}, {"sign", "ring_road"}, false},
        {"ring_sign_02", "old_center_ring_avenue", "old_center_ring_surface", "traffic_sign", "metal", {500850, 7400420, 102}, {"sign", "ring_road"}, false},
        {"ring_sign_03", "old_center_ring_avenue", "old_center_ring_surface", "traffic_sign", "metal", {500760, 7400720, 102}, {"sign", "ring_road"}, false},
        {"ring_sign_04", "old_center_ring_avenue", "old_center_ring_surface", "traffic_sign", "metal", {500560, 7400880, 102}, {"sign", "ring_road"}, false},
    }},
    {id="port", lo={500000, 7401000, 90}, hi={501000, 7402000, 150}, areas={"port_warehouses", "port_viaduct_rails", "port_tunnel_approach"}, features={
        {"port_warehouse_01", "port_warehouses", "port_warehouse_planes", "warehouse_facade", "metal", {500160, 7401180, 104}, {"warehouse", "multipath_risk"}, false},
        {"port_warehouse_02", "port_warehouses", "port_warehouse_planes", "warehouse_facade", "concrete", {500320, 7401280, 104}, {"warehouse"}, false},
        {"port_rail_sign_01", "port_viaduct_rails", "port_viaduct_surface", "traffic_sign", "metal", {500680, 7401320, 103}, {"sign", "rail_crossing"}, false},
        {"port_tunnel_mouth_01", "port_tunnel_approach", "port_tunnel_mouth_surface", "tunnel_portal", "concrete", {500920, 7401820, 105}, {"tunnel_mouth", "gnss_denied"}, false},
        {"survey_control_port_viaduct", "port_viaduct_rails", "port_viaduct_surface", "survey_control", "concrete", {500620, 7401200, 100.8}, {"control", "landmark"}, false},
        {"survey_control_port_tunnel", "port_tunnel_approach", "port_tunnel_mouth_surface", "survey_control", "concrete", {500760, 7401740, 101.2}, {"control", "landmark"}, false},
    }},
    {id="waterfront", lo={501000, 7400000, 90}, hi={502000, 7401000, 150}, areas={"waterfront_promenade", "waterfront_glass_avenue"}, features={
        {"waterfront_promenade_01", "waterfront_promenade", "waterfront_promenade_surface", "promenade_curb", "concrete", {501180, 7400220, 98.5}, {"promenade", "water_adjacent"}, false},
        {"waterfront_glass_tower_01", "waterfront_glass_avenue", "waterfront_glass_planes", "commercial_tower", "glass", {501680, 7400360, 112}, {"glass_facade", "privacy_review"}, false},
        {"waterfront_glass_tower_02", "waterfront_glass_avenue", "waterfront_glass_planes", "commercial_tower", "glass", {501820, 7400640, 114}, {"glass_facade", "privacy_review"}, false},
        {"survey_control_waterfront_pier", "waterfront_promenade", "waterfront_promenade_surface", "survey_control", "concrete", {501320, 7400310, 98.8}, {"control", "landmark"}, false},
        {"survey_control_waterfront_plaza", "waterfront_glass_avenue", "waterfront_glass_planes", "survey_control", "concrete", {501610, 7400520, 100.2}, {"control", "landmark"}, false},
    }},
}
local by_region, by_feature = {}, {}
for _, region in ipairs(regions) do
    by_region[region.id]=region
    for _, feature in ipairs(region.features) do by_feature[feature[1]]={region.id,feature} end
end
local languages={en='en',['en-us']='en',pt='pt',['pt-br']='pt'}
local function tell(player,line) outputChatBox('[GSA M0] '..line,player) end
local function vector(value)
    -- The source coordinates are numbers, not measured player position.
    return ('[%.1f, %.1f, %.1f]'):format(value[1],value[2],value[3])
end
local function notice(player,pt)
    tell(player,pt and 'Proxy técnico original; não é mapa jogável, observação, acesso ou aprovação.'
        or 'Original technical proxy; not playable map, observation, access or approval.')
end
local function help(player,pt)
    tell(player,'/gsaregionproxy [list|region_id|feature_id] [en|pt]')
    for _, region in ipairs(regions) do
        tell(player,region.id..': '..#region.areas..(pt and ' áreas, ' or ' areas, ')..#region.features..(pt and ' feições' or ' features'))
    end
    notice(player,pt)
end
addCommandHandler('gsaregionproxy',function(player,_,key,locale,...)
    if not isElement(player) or getElementType(player)~='player' then return end
    local lang=locale==nil and 'en' or (type(locale)=='string' and languages[locale:lower()] or nil)
    local pt=lang=='pt'
    key=type(key)=='string' and key:lower() or 'list'
    if select('#',...)>0 or not lang or key=='list' or (not by_region[key] and not by_feature[key]) then
        help(player,pt);return
    end
    local region=by_region[key]
    if region then
        tell(player,region.id)
        tell(player,(pt and 'Limites E,N,U da fonte: ' or 'Source E,N,U bounds: ')..vector(region.lo)..' → '..vector(region.hi))
        tell(player,(pt and 'Áreas: ' or 'Areas: ')..#region.areas..(pt and '; feições: ' or '; features: ')..#region.features)
        for _, area in ipairs(region.areas) do tell(player,(pt and 'Área: ' or 'Area: ')..area) end
        for first=1,#region.features,6 do
            local ids={}
            for i=first,math.min(first+5,#region.features) do ids[#ids+1]=region.features[i][1] end
            tell(player,table.concat(ids,' | '))
        end
    else
        local item=by_feature[key]
        local row=item[2]
        tell(player,row[1]..' · '..item[1])
        tell(player,(pt and 'Área: ' or 'Area: ')..row[2]..(pt and '; superfície: ' or '; surface: ')..row[3])
        tell(player,(pt and 'Classe: ' or 'Class: ')..row[4]..(pt and '; material: ' or '; material: ')..row[5])
        tell(player,(pt and 'E,N,U da fonte: ' or 'Source E,N,U: ')..vector(row[6]))
        tell(player,(pt and 'Tags: ' or 'Tags: ')..table.concat(row[7],', '))
        tell(player,(pt and 'Dinâmica na fonte: ' or 'Dynamic in source: ')..tostring(row[8]))
    end
    notice(player,pt)
end)
