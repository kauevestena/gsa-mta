-- Original drainage display worksheet: prepared cases, never a live survey or weather update.
local cues={["city.story.drainage_brief"]={["en"]="Photograph each of the 12 drains from two separated positions. Rain arrives after three in-game hours. Upload your photos, then deliver the inventory at the office to unlock the bicycle.",["pt"]="Fotografe cada um dos 12 bueiros de duas posições separadas. A chuva chega após três horas de jogo. Descarregue as fotos e entregue o inventário no escritório para liberar a bicicleta."},["city.story.capture_status"]={["en"]="Targets photographed {0}/{1} · Photos on device {2}",["pt"]="Alvos fotografados {0}/{1} · Fotos no dispositivo {2}"},["city.office.collect_inventory"]={["en"]="Photograph each target from two separated positions, then upload your photos.",["pt"]="Fotografe cada alvo de duas posições separadas e descarregue as fotos."},["city.office.survey_review"]={["en"]="Office review · {0}/{1} required targets · {2}/{3} valid photos",["pt"]="Revisão do escritório · {0}/{1} alvos obrigatórios · {2}/{3} fotos válidas"},["city.office.rmse_absolute"]={["en"]="Position RMSE {0:F3} m (limit {1:F2} m)",["pt"]="RMSE de posição {0:F3} m (limite {1:F2} m)"},["city.office.need_parallax"]={["en"]="Some targets could not be measured. Photograph each from two different positions, then upload again.",["pt"]="Alguns alvos ainda não foram medidos. Fotografe cada um de duas posições diferentes e descarregue novamente."},["city.office.measurement_rework"]={["en"]="Measurements missed the quality limit. Try wider separation between camera positions and upload again.",["pt"]="As medições ficaram fora da tolerância. Aumente a distância entre as posições das fotos e descarregue novamente."},["city.office.invalid_photos"]={["en"]="Too few uploaded photos pass image quality checks. Retake blurred or obstructed shots and upload them.",["pt"]="Poucas fotos enviadas passaram no controle de qualidade. Refaça e envie as imagens borradas ou obstruídas."},["city.office.rain_forecast"]={["en"]="Rain expected in {0} game minutes.",["pt"]="Chuva prevista em {0} minutos de jogo."},["city.office.rain_arrived"]={["en"]="Rain has arrived. Slow down or stop for clearer photos.",["pt"]="A chuva chegou. Reduza a velocidade ou pare para fotografar com mais nitidez."},["city.office.upload_first"]={["en"]="Upload your photos at an upload point before processing.",["pt"]="Descarregue suas fotos em um ponto de envio antes de processar."}}
local cases={
    {["id"]="pending-first-pass",["field"]={["found"]=12,["total"]=12,["pending_photos"]=12,["protected_photos"]=0},["forecast"]={["accepted_at_s"]=79200,["now_s"]=86459,["is_raining"]=false}},
    {["id"]="protected-first-pass",["field"]={["found"]=12,["total"]=12,["pending_photos"]=0,["protected_photos"]=12},["office"]={["matched"]=0,["total"]=12,["valid_photos"]=12,["reviewed_photos"]=12,["primary_failure"]="cq.failure.all_required_features"},["forecast"]={["accepted_at_s"]=79200,["now_s"]=86519,["is_raining"]=false}},
    {["id"]="wet-blurred-revisit",["field"]={["found"]=12,["total"]=12,["pending_photos"]=4,["protected_photos"]=24},["office"]={["matched"]=10,["total"]=12,["valid_photos"]=17,["reviewed_photos"]=24,["absolute_rmse_m"]=1.1,["limit_m"]=2,["primary_failure"]="cq.failure.valid_image_fraction"},["forecast"]={["accepted_at_s"]=79200,["now_s"]=90000,["is_raining"]=true}},
    {["id"]="wide-baseline-needed",["field"]={["found"]=12,["total"]=12,["pending_photos"]=0,["protected_photos"]=24},["office"]={["matched"]=12,["total"]=12,["valid_photos"]=24,["reviewed_photos"]=24,["absolute_rmse_m"]=2.001,["limit_m"]=2,["primary_failure"]="cq.failure.absolute_rmse"},["forecast"]={["accepted_at_s"]=79200,["now_s"]=90000,["is_raining"]=true}},
    {["id"]="complete-display-not-delivery",["field"]={["found"]=12,["total"]=12,["pending_photos"]=0,["protected_photos"]=24},["office"]={["matched"]=12,["total"]=12,["valid_photos"]=24,["reviewed_photos"]=24,["absolute_rmse_m"]=0.912,["limit_m"]=2},["forecast"]={["accepted_at_s"]=79200,["now_s"]=90000,["is_raining"]=true}},
    {["id"]="partial-minute-forecast",["field"]={["found"]=2,["total"]=12,["pending_photos"]=3,["protected_photos"]=0},["forecast"]={["accepted_at_s"]=79200,["now_s"]=89999,["is_raining"]=false}}
}
local feedback={
    ["cq.failure.all_required_features"]="city.office.need_parallax",
    ["cq.failure.valid_image_fraction"]="city.office.invalid_photos",
    ["cq.failure.absolute_rmse"]="city.office.measurement_rework",
    ["cq.failure.relative_rmse"]="city.office.measurement_rework",
    ["cq.failure.insufficient_checkpoints"]="city.office.measurement_rework"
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
local function ids() local a={};for _,c in ipairs(cases) do a[#a+1]=c.id end;return a end
local function cue(lang,id)
    if lang~="en" and lang~="pt" then return nil end
    return cues[id] and cues[id][lang]
end
local function read(lang,id)
    if lang~="en" and lang~="pt" then return nil end
    for _,c in ipairs(cases) do
        if c.id==id then
            local f,o,w=c.field,c.office,c.forecast
            local out={id=id,field_args={f.found,f.total,f.pending_photos}}
            out.field_text=render(cue(lang,"city.story.capture_status"),out.field_args,lang)
            if o then
                out.office_args={o.matched,o.total,o.valid_photos,o.reviewed_photos}
                out.office_text=render(cue(lang,"city.office.survey_review"),out.office_args,lang)
                if o.absolute_rmse_m~=nil then
                    out.rmse_args={o.absolute_rmse_m,o.limit_m}
                    out.rmse_text=render(cue(lang,"city.office.rmse_absolute"),out.rmse_args,lang)
                end
                out.feedback=feedback[o.primary_failure]
                if out.feedback then out.feedback_text=cue(lang,out.feedback) end
            end
            if not w.is_raining then
                out.forecast_minutes=math.ceil(math.max(0,(w.accepted_at_s+10800-w.now_s)/60))
                out.forecast_text=render(cue(lang,"city.office.rain_forecast"),{out.forecast_minutes},lang)
            end
            return out
        end
    end
    return nil
end
GSA.originalDrainagePresentation={ids=ids,read=read,cue=cue}
local function tell(p,s) outputChatBox("[GSA Drainage Display] "..s,p,190,220,200,false) end
addCommandHandler("gsadraindisplay",function(player,_,lang,id,extra)
    if not isElement(player) or getElementType(player)~="player" then return end
    lang=lang or "en";id=id or "list"
    if extra or (lang~="en" and lang~="pt") then return tell(player,"/gsadraindisplay [en|pt] [list|briefing|case-id]") end
    local pt=lang=="pt"
    if id=="list" then
        tell(player,pt and "Exemplos preparados, não dados atuais:" or "Prepared examples, not current data:")
        for _,name in ipairs(ids()) do tell(player,name) end
        return
    end
    if id=="briefing" then
        tell(player,pt and "Instruções e aviso originais; não iniciam a chuva nem liberam compras." or "Original instructions and notice; these do not start rain or unlock purchases.")
        for _,key in ipairs({"city.story.drainage_brief","city.office.upload_first","city.office.collect_inventory","city.office.rain_arrived"}) do tell(player,cue(lang,key)) end
        return
    end
    local row=read(lang,id)
    if not row then return tell(player,"/gsadraindisplay [en|pt] [list|briefing|case-id]") end
    tell(player,pt and "Exemplo preparado: apresentação, não aprovação ou pagamento." or "Prepared example: display, not approval or payment.")
    tell(player,row.field_text)
    if row.forecast_text then tell(player,row.forecast_text) end
    if not row.office_text then return tell(player,pt and "Sem revisão de escritório neste exemplo." or "No Office review in this example.") end
    tell(player,row.office_text)
    if row.rmse_text then tell(player,row.rmse_text) end
    if row.feedback_text then tell(player,row.feedback_text) end
end)
