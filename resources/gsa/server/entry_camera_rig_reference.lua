-- Private read-only explanation of the original entry camera configurations.
local R=GSA.originalEntryCameraRigReference
local locales={en='en',['en-us']='en',pt='pt',['pt-br']='pt'}
local function tell(p,line) outputChatBox('[GSA Geopédia] '..line,p) end
local function triplet(v,lang)
    local t={}
    for i,n in ipairs(v) do
        local value=string.format('%.2f',n)
        if lang=='pt' then value=value:gsub('%.',',') end
        t[i]=value
    end
    return '('..table.concat(t,'; ')..')'
end
addCommandHandler('gsacamerarig',function(player,_,mode,locale,extra)
    if not isElement(player) or getElementType(player)~='player' then return end
    local rig=R.configuration(mode or 'scooter')
    local lang=locale and locales[locale:lower()] or 'en'
    if not rig or extra or (locale and not locales[locale:lower()]) then
        return tell(player,'Usage: /gsacamerarig [on_foot|handcart|bicycle|scooter] [en|pt]')
    end
    local trace=R.prepared_four_polls(rig.mode)
    if lang=='pt' then
        tell(player,'Agenda original ('..rig.mode..'): '..#rig.sensors..' câmera(s), 2 Hz cada, 1280 x 720, capacidade '..rig.storage_capacity_units..' unidades.')
        for _,s in ipairs(rig.sensors) do
            tell(player,s.sensor_id..' | alcance '..s.range_m..' m | braço (frente, esquerda, cima) '..triplet(s.lever_arm_body_m,lang)..' m | eixo de visada '..triplet(s.forward_body,lang))
        end
        tell(player,'Quatro instantes preparados: '..trace.expected_samples..' amostras, '..trace.expected_storage_units..' unidades; cada câmera gera quatro amostras.')
        tell(player,'Referência de configuração: não instala equipamento, captura fotos, altera armazenamento ou missão.')
    else
        tell(player,'Original agenda ('..rig.mode..'): '..#rig.sensors..' camera(s), 2 Hz each, 1280 x 720, capacity '..rig.storage_capacity_units..' units.')
        for _,s in ipairs(rig.sensors) do
            tell(player,s.sensor_id..' | range '..s.range_m..' m | lever (front, left, up) '..triplet(s.lever_arm_body_m,lang)..' m | viewing axis '..triplet(s.forward_body,lang))
        end
        tell(player,'Four prepared polls: '..trace.expected_samples..' samples, '..trace.expected_storage_units..' units; four samples per camera.')
        tell(player,'Configuration reference: no installation, capture, storage or mission changes.')
    end
end)
