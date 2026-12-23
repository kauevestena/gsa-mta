-- Original Commerce Street display worksheet. Prepared inputs, never a live survey.
local cues={
    ["city.story.facades_brief"]={en="Photograph the full south-facing surface of all 20 façades. Step back or take overlapping photos to cover the edges. Upload your photos and review coverage at the office.",pt="Fotografe toda a face sul das 20 fachadas. Afaste-se ou faça fotos sobrepostas para cobrir as bordas. Descarregue as fotos e confira a cobertura no escritório."},
    ["city.story.step_back_framing"]={en="Too close to the wall! Step back to the opposite curb (~9 m) and face north so all window cells fit in frame.",pt="Perto demais da parede! Afaste-se para a calçada oposta (~9 m) olhando para o norte para enquadrar toda a fachada."},
    ["city.story.coverage_status"]={en="Façades: {0}/{1} · Surface coverage: {2}% / 90% · Photos: {3}",pt="Fachadas: {0}/{1} · Cobertura: {2}% / 90% · Fotos: {3}"},
    ["city.office.collect_surface"]={en="Frame the whole south-facing surface of each target. Use overlapping photos when one frame is too narrow.",pt="Enquadre toda a face sul de cada alvo. Faça fotos sobrepostas quando uma só for insuficiente."},
    ["city.office.survey_review"]={en="Office review · {0}/{1} required targets · {2}/{3} valid photos",pt="Revisão do escritório · {0}/{1} alvos obrigatórios · {2}/{3} fotos válidas"},
    ["city.office.surface_coverage"]={en="Surface coverage {0:P0} · required {1:P0}",pt="Cobertura da superfície {0:P0} · mínimo {1:P0}"},
    ["city.office.incomplete_surfaces"]={en="Surfaces to revisit · {0}",pt="Superfícies a revisitar · {0}"},
    ["city.office.missing_photo_targets"]={en="Some required targets are missing from the valid uploaded photos. Collect and upload them.",pt="Faltam alvos obrigatórios nas fotos válidas já enviadas. Colete e envie as fotos restantes."},
    ["city.office.coverage_rework"]={en="Some surfaces are still uncovered. Step back or capture overlapping views of the edges, then upload again.",pt="Ainda há superfícies sem cobertura. Afaste-se ou faça fotos sobrepostas das bordas e descarregue novamente."},
    ["city.office.invalid_photos"]={en="Too few uploaded photos pass image quality checks. Retake blurred or obstructed shots and upload them.",pt="Poucas fotos enviadas passaram no controle de qualidade. Refaça e envie as imagens borradas ou obstruídas."}
}
local cases={
    {id="field-ahead-of-protected-review",field={matched=20,total=20,covered_cells=72,total_cells=80,pending_photos=4,protected_photos=10},office={matched=19,total=20,valid_photos=8,reviewed_photos=10,covered_cells=71,total_cells=80,incomplete_surfaces={"facade_04","facade_13","facade_20"},primary_failure="cq.failure.all_required_features"}},
    {id="enough-area-not-enough-valid",field={matched=20,total=20,covered_cells=72,total_cells=80,pending_photos=0,protected_photos=13},office={matched=20,total=20,valid_photos=9,reviewed_photos=13,covered_cells=72,total_cells=80,incomplete_surfaces={},primary_failure="cq.failure.valid_image_fraction"}},
    {id="area-passes-target-missing",field={matched=19,total=20,covered_cells=76,total_cells=80,pending_photos=0,protected_photos=20},office={matched=19,total=20,valid_photos=18,reviewed_photos=20,covered_cells=76,total_cells=80,incomplete_surfaces={},primary_failure="cq.failure.all_required_features"}},
    {id="field-only-no-office-review",field={matched=20,total=20,covered_cells=72,total_cells=80,pending_photos=20,protected_photos=0},office=nil},
    {id="all-photographic-check-display-only",field={matched=20,total=20,covered_cells=80,total_cells=80,pending_photos=0,protected_photos=21},office={matched=20,total=20,valid_photos=21,reviewed_photos=21,covered_cells=80,total_cells=80,incomplete_surfaces={},primary_failure=nil}},
    {id="required-targets-but-uncovered-cells",field={matched=20,total=20,covered_cells=67,total_cells=80,pending_photos=0,protected_photos=20},office={matched=20,total=20,valid_photos=20,reviewed_photos=20,covered_cells=67,total_cells=80,incomplete_surfaces={"facade_03","facade_07","facade_12","facade_16"},primary_failure="cq.failure.area_coverage"}}
}
local feedback={
    ["cq.failure.all_required_features"]="city.office.missing_photo_targets",
    ["cq.failure.area_coverage"]="city.office.coverage_rework",
    ["cq.failure.valid_image_fraction"]="city.office.invalid_photos"
}
local function render(template,values)
    return (template:gsub("{(%d+)}",function(i) return tostring(values[tonumber(i)+1]) end))
end
local function ids()
    local out={};for _,c in ipairs(cases) do out[#out+1]=c.id end;return out
end
local function read(lang,id)
    if lang~='en' and lang~='pt' then return nil end
    for _,c in ipairs(cases) do
        if c.id==id then
            local field,office=c.field,c.office
            local args={field.matched,field.total,math.floor(100*field.covered_cells/field.total_cells),field.pending_photos+field.protected_photos}
            local out={id=id,field_args=args,field_text=render(cues["city.story.coverage_status"][lang],args)}
            if office then
                out.office_args={office.matched,office.total,office.valid_photos,office.reviewed_photos}
                out.office_text=render(cues["city.office.survey_review"][lang],out.office_args)
                out.coverage_fraction={office.covered_cells,office.total_cells}
                out.coverage_template=cues["city.office.surface_coverage"][lang]
                out.feedback=feedback[office.primary_failure]
                if out.feedback then out.feedback_text=cues[out.feedback][lang] end
                if #office.incomplete_surfaces>0 then
                    out.revisit_text=render(cues["city.office.incomplete_surfaces"][lang],{table.concat(office.incomplete_surfaces,", ")})
                end
            end
            return out
        end
    end
    return nil
end
local function briefing(lang)
    if lang~='en' and lang~='pt' then return nil end
    local out={}
    for _,id in ipairs({"city.story.facades_brief","city.office.collect_surface","city.story.step_back_framing"}) do
        out[#out+1]={id=id,text=cues[id][lang]}
    end
    return out
end
GSA.originalFacadePresentation={read=read,ids=ids,briefing=briefing}
local function tell(player,text) outputChatBox('[GSA Facade Display] '..text,player,190,220,200,false) end
addCommandHandler('gsafacadedisplay',function(player,_,lang,id,extra)
    if not isElement(player) or getElementType(player)~='player' then return end
    lang=lang or 'en';id=id or 'list'
    if extra or (lang~='en' and lang~='pt') then return tell(player,'/gsafacadedisplay [en|pt] [list|briefing|case-id]') end
    local pt=lang=='pt'
    if id=='list' then
        tell(player,pt and 'Exemplos preparados, não dados atuais:' or 'Prepared examples, not current data:')
        for _,name in ipairs(ids()) do tell(player,name) end
        return
    end
    if id=='briefing' then
        tell(player,pt and 'Instruções do jogo original; a distância é do mapa original.' or 'Original game instructions; distance is from the original map.')
        for _,row in ipairs(briefing(lang)) do tell(player,row.text) end
        return
    end
    local row=read(lang,id)
    if not row then return tell(player,'/gsafacadedisplay [en|pt] [list|briefing|case-id]') end
    tell(player,pt and 'Exemplo preparado: apresentação, não aprovação ou pagamento.' or 'Prepared example: display, not approval or payment.')
    tell(player,row.field_text)
    if not row.office_text then return tell(player,pt and 'Sem revisão de escritório neste exemplo.' or 'No Office review in this example.') end
    tell(player,row.office_text)
    tell(player,(pt and 'Células da revisão: ' or 'Reviewed cells: ')..row.coverage_fraction[1]..'/'..row.coverage_fraction[2])
    if row.revisit_text then tell(player,row.revisit_text) end
    if row.feedback_text then tell(player,row.feedback_text) end
end)
