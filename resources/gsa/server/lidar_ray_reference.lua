-- Private original prepared per-ray diagnostic, with no campaign/scanner access.
local R=GSA.originalLidarRayReference
local locales={en='en',['en-us']='en',pt='pt',['pt-br']='pt'}
local function tell(p,line) outputChatBox('[GSA Geopédia] '..line,p) end
local function num(x,pt)
    local s=string.format('%.2f',x)
    return pt and (s:gsub('%.',',')) or s
end
addCommandHandler('gsalidarposition',function(player,_,case,locale,extra)
    if not isElement(player) or getElementType(player)~='player' then return end
    local lang=locale and locales[locale:lower()] or 'en'
    local rays,offset=R.example(case or 'out_of_order_and_both_window_edges')
    if not rays or extra or (locale and not locales[locale:lower()]) then
        return tell(player,'Usage: /gsalidarposition [out_of_order_and_both_window_edges|one_accepted_ray|same_accepted_time|all_outside|empty|negative_clock_offset] [en|pt]')
    end
    local pt=lang=='pt'
    local row=R.report(rays,offset)
    tell(player,(pt and 'Tempo corrigido = tempo bruto + desvio: ' or 'Corrected time = raw time + offset: ')..num(offset,pt)..' s')
    for _,p in ipairs(row.samples) do
        local xyz=p.map_position_enu_m
        tell(player,(pt and 'Raio ' or 'Ray ')..p.sample_id..' | t='..num(p.physical_timestamp_s,pt)..' s | ENU ('..num(xyz[1],pt)..'; '..num(xyz[2],pt)..'; '..num(xyz[3],pt)..') m')
    end
    tell(player,(pt and 'Aceitos: ' or 'Accepted: ')..#row.samples..(pt and ' | Rejeitados: ' or ' | Rejected: ')..row.rejected..(pt and ' | Espaçamento: ' or ' | Spacing: ')..num(row.spacing_m,pt)..' m')
    if row.rejected>0 then tell(player,pt and 'Sem pose estimada fora da janela; nenhum ponto inventado.' or 'No estimated pose outside the window; no point invented.') end
    tell(player,pt and 'Referência preparada: não é aquisição real nem aprovação de missão.' or 'Prepared reference: not live acquisition or mission acceptance.')
end)
