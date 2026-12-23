-- Original Accessible Sidewalk display worksheet: prepared cases only.
local cues={["city.story.sidewalk_brief"]={["en"]="At each of the eight sidewalk sections, frame the three blue control marks and three measurement marks from two separated camera positions. The office will measure width and curb height from the uploaded photos. Finish the survey to unlock the scooter.",["pt"]="Em cada um dos oito trechos de calçada, enquadre os três marcos azuis de controle e os três alvos de medição de duas posições separadas. O escritório calcula a largura e a altura da guia usando as fotos descarregadas. Conclua o levantamento para liberar a motoneta."},["city.story.capture_status"]={["en"]="Targets photographed {0}/{1} · Photos on device {2}",["pt"]="Alvos fotografados {0}/{1} · Fotos no dispositivo {2}"},["city.office.collect_control"]={["en"]="Frame each section’s blue control marks and its three measurement marks from two positions. Only the blue marks constrain camera position.",["pt"]="Enquadre os marcos azuis de controle e os três alvos de medição de cada trecho de duas posições. Apenas os marcos azuis ajustam a posição da câmera."},["city.office.survey_review"]={["en"]="Office review · {0}/{1} required targets · {2}/{3} valid photos",["pt"]="Revisão do escritório · {0}/{1} alvos obrigatórios · {2}/{3} fotos válidas"},["city.office.rmse_relative"]={["en"]="Width and curb RMSE {0:F3} m (limit {1:F2} m)",["pt"]="RMSE de largura e altura da guia {0:F3} m (limite {1:F2} m)"},["city.office.sidewalk_measurement"]={["en"]="{0} · width {1:F2} m · curb height {2:F2} m",["pt"]="{0} · largura {1:F2} m · altura da guia {2:F2} m"},["city.office.need_parallax"]={["en"]="Some targets could not be measured. Photograph each from two different positions, then upload again.",["pt"]="Alguns alvos ainda não foram medidos. Fotografe cada um de duas posições diferentes e descarregue novamente."},["city.office.measurement_rework"]={["en"]="Measurements missed the quality limit. Try wider separation between camera positions and upload again.",["pt"]="As medições ficaram fora da tolerância. Aumente a distância entre as posições das fotos e descarregue novamente."},["city.office.control_adjusted"]={["en"]="Camera positions adjusted from control in {0} photos",["pt"]="Posições de câmera ajustadas com controle em {0} fotos"},["city.office.invalid_photos"]={["en"]="Too few uploaded photos pass image quality checks. Retake blurred or obstructed shots and upload them.",["pt"]="Poucas fotos enviadas passaram no controle de qualidade. Refaça e envie as imagens borradas ou obstruídas."},["city.office.upload_first"]={["en"]="Upload your photos at an upload point before processing.",["pt"]="Descarregue suas fotos em um ponto de envio antes de processar."}}
local cases={
    {["id"]="field-only-not-adjusted",["field"]={["found"]=8,["pending"]=16,["protected"]=0}},
    {["id"]="valid-images-not-all-adjusted",["field"]={["found"]=8,["pending"]=0,["protected"]=16},["office"]={["matched"]=4,["valid"]=16,["reviewed"]=16,["adjusted"]=8,["sections"]={{"sidewalk_seg_01",1.82,0.13},{"sidewalk_seg_04",1.64,0.09}},["reason"]="cq.failure.all_required_features"}},
    {["id"]="control-adjusted-relative-rework",["field"]={["found"]=8,["pending"]=0,["protected"]=24},["office"]={["matched"]=8,["valid"]=24,["reviewed"]=24,["adjusted"]=20,["relative_rmse"]=0.201,["limit"]=0.2,["sections"]={{"sidewalk_seg_01",1.56,0.11}},["reason"]="cq.failure.relative_rmse"}},
    {["id"]="valid-fraction-rework",["field"]={["found"]=8,["pending"]=3,["protected"]=24},["office"]={["matched"]=7,["valid"]=17,["reviewed"]=24,["adjusted"]=14,["relative_rmse"]=0.12,["limit"]=0.2,["sections"]={{"sidewalk_seg_02",2.1,0.15}},["reason"]="cq.failure.valid_image_fraction"}},
    {["id"]="no-adjusted-photos-no-inventory",["field"]={["found"]=8,["pending"]=0,["protected"]=16},["office"]={["matched"]=0,["valid"]=16,["reviewed"]=16,["adjusted"]=0,["sections"]={},["reason"]="cq.failure.all_required_features"}},
    {["id"]="good-display-not-approval",["field"]={["found"]=8,["pending"]=0,["protected"]=24},["office"]={["matched"]=8,["valid"]=24,["reviewed"]=24,["adjusted"]=24,["relative_rmse"]=0.071,["limit"]=0.2,["sections"]={{"sidewalk_seg_01",1.82,0.13},{"sidewalk_seg_02",2.1,0.15}}}}
}
local feedback={
  ["cq.failure.all_required_features"]="city.office.need_parallax",
  ["cq.failure.valid_image_fraction"]="city.office.invalid_photos",
  ["cq.failure.relative_rmse"]="city.office.measurement_rework"
}
local function render(template,values,lang)
    return (template:gsub("{(%d+)([^}]*)}",function(i,fmt)
        local value=values[tonumber(i)+1]
        local precision=fmt:match("^:F(%d+)$")
        if not precision then return tostring(value) end
        local s=string.format("%."..precision.."f",value)
        return lang=="pt" and (s:gsub("%.",",")) or s
    end))
end
local function cue(lang,id)
    if lang~="en" and lang~="pt" then return nil end
    return cues[id] and cues[id][lang]
end
local function ids() local a={};for _,c in ipairs(cases) do a[#a+1]=c.id end;return a end
local function read(lang,id)
    if lang~="en" and lang~="pt" then return nil end
    for _,c in ipairs(cases) do
        if c.id==id then
            local f,o=c.field,c.office
            local out={id=id,field_args={f.found,8,f.pending},selected_section_args={},selected_section_text={}}
            out.field_text=render(cue(lang,"city.story.capture_status"),out.field_args,lang)
            if o then
                out.office_args={o.matched,8,o.valid,o.reviewed}
                out.office_text=render(cue(lang,"city.office.survey_review"),out.office_args,lang)
                if o.relative_rmse~=nil then
                    out.relative_rmse_args={o.relative_rmse,o.limit}
                    out.relative_rmse_text=render(cue(lang,"city.office.rmse_relative"),out.relative_rmse_args,lang)
                end
                if o.adjusted>0 then
                    out.control_adjusted_args={o.adjusted}
                    out.control_adjusted_text=render(cue(lang,"city.office.control_adjusted"),out.control_adjusted_args,lang)
                end
                for _,s in ipairs(o.sections) do
                    local a={s[1],s[2],s[3]}
                    out.selected_section_args[#out.selected_section_args+1]=a
                    out.selected_section_text[#out.selected_section_text+1]=render(cue(lang,"city.office.sidewalk_measurement"),a,lang)
                end
                out.feedback=feedback[o.reason]
                if out.feedback then out.feedback_text=cue(lang,out.feedback) end
            end
            return out
        end
    end
    return nil
end
GSA.originalSidewalkPresentation={ids=ids,read=read,cue=cue}
local function tell(p,s) outputChatBox("[GSA Sidewalk Display] "..s,p,190,220,200,false) end
addCommandHandler("gsasidewalkdisplay",function(player,_,lang,id,extra)
    if not isElement(player) or getElementType(player)~="player" then return end
    lang=lang or "en";id=id or "list"
    if extra or (lang~="en" and lang~="pt") then return tell(player,"/gsasidewalkdisplay [en|pt] [list|briefing|case-id]") end
    local pt=lang=="pt"
    if id=="list" then
        tell(player,pt and "Exemplos preparados, não dados atuais:" or "Prepared examples, not current data:")
        for _,name in ipairs(ids()) do tell(player,name) end
        return
    end
    if id=="briefing" then
        tell(player,pt and "Instruções originais; a liberação de compra não concede a motoneta." or "Original instructions; purchase eligibility does not grant the scooter.")
        for _,key in ipairs({"city.story.sidewalk_brief","city.office.collect_control","city.office.upload_first"}) do tell(player,cue(lang,key)) end
        return
    end
    local row=read(lang,id)
    if not row then return tell(player,"/gsasidewalkdisplay [en|pt] [list|briefing|case-id]") end
    tell(player,pt and "Exemplo preparado: apresentação, não aprovação ou pagamento." or "Prepared example: display, not approval or payment.")
    tell(player,row.field_text)
    if not row.office_text then return tell(player,pt and "Sem revisão de escritório neste exemplo." or "No Office review in this example.") end
    tell(player,row.office_text)
    if row.relative_rmse_text then tell(player,row.relative_rmse_text) end
    if row.control_adjusted_text then tell(player,row.control_adjusted_text) end
    if #row.selected_section_text>0 then
        tell(player,pt and "Trechos selecionados no exemplo:" or "Selected sections in this example:")
        for _,s in ipairs(row.selected_section_text) do tell(player,s) end
    end
    if row.feedback_text then tell(player,row.feedback_text) end
end)
