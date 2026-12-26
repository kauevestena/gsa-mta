-- Original fictional survey context, not a live disturbance or survey permit.
GSA = GSA or {}
local Context = {}
GSA.originalTerritorySurveyContext = Context
local rows = {
    zone_old_center_ring={{'marco_old_ring_01'},{0,0,0}},
    zone_old_center_marco={{'marco_zero_estacao','marco_pracaprata_02'},{0,0,0}},
    zone_port_cimento={{'marco_doca_04'},{0,0,0}},
    zone_port_mapafacil={{},{0,0,0}},
    zone_waterfront_terra_plana={{},{18,-14,4.5}},
    zone_waterfront_marco={{'marco_orla_maregrafo'},{0,0,0}},
    zone_hills_cimento={{'marco_serra_oeste'},{0,0,0}},
    zone_hills_terra_plana={{},{-22,16,6}},
    zone_serra_cimento={{'survey_control_serra_foothill'},{0,0,0}},
    zone_serra_terra_plana={{},{-22,16,6}},
    zone_serra_divisas_marco={{'survey_control_serra_summit','serra_divisa_marco_01','serra_divisa_marco_02','serra_divisa_marco_03','serra_divisa_marco_04','serra_divisa_marco_05','serra_divisa_marco_06'},{0,0,0}},
    zone_serra_tunnel_mafia={{},{0,0,0}},
    zone_serra_ridge_mapafacil={{},{0,0,0}},
}
function Context.find(zone_id)
    if type(zone_id)~='string' then return nil end
    local row=rows[zone_id]
    if not row then return nil end
    local names={}
    for i,name in ipairs(row[1]) do names[i]=name end
    return {zone_id=zone_id,benchmark_ids=names,synthetic_gnss_offset_enu_m={row[2][1],row[2][2],row[2][3]}}
end
