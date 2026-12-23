-- Original bilingual HIST-10 cue archive, never a live survey or hazard event.
local cues={
    {id="city.works.field_brief",kind="briefing",en="Scan all four sides of the 100 × 100 m Port worksite with LiDAR (L). Stop at a red field pad and select Upload survey data in the Office tab. Hold position until the transfer finishes.",pt="Escaneie com o LiDAR (L) os quatro lados da obra de 100 × 100 m no Porto. Pare em um ponto vermelho e selecione Enviar dados de levantamento na aba Escritório. Mantenha a posição até concluir a transferência."},
    {id="city.works.office_help",kind="instruction",en="The perimeter needs 90% coverage on every side and at least one protected LiDAR batch from a red field pad.",pt="O perímetro precisa de 90% de cobertura em cada lado e de pelo menos um lote LiDAR protegido enviado em um ponto vermelho."},
    {id="city.works.stop_for_upload",kind="conditional_feedback",en="Stop the vehicle on the red pad to start the transfer.",pt="Pare o veículo no ponto vermelho para iniciar a transferência."},
    {id="city.works.upload_started",kind="conditional_feedback",en="Field transfer started. Hold position for four seconds.",pt="Transferência de campo iniciada. Mantenha a posição por quatro segundos."},
    {id="city.works.upload_progress",kind="status",en="Field transfer · {0:N0} s remaining",pt="Transferência de campo · faltam {0:N0} s"},
    {id="city.works.upload_interrupted",kind="conditional_feedback",en="Field transfer interrupted. The scan is still on board.",pt="Transferência de campo interrompida. A varredura permanece a bordo."},
    {id="city.works.interception",kind="conditional_feedback",en="The construction faction is approaching the field pad. Hold position to protect the scan, or move to interrupt the transfer.",pt="A facção da obra se aproxima do ponto de envio. Mantenha a posição para proteger a varredura ou saia para interromper a transferência."},
    {id="city.works.field_required",kind="instruction",en="Send a calibrated scan from a red field pad before delivering.",pt="Envie uma varredura calibrada em um ponto vermelho antes de entregar."},
    {id="city.works.side_gap",kind="instruction",en="Review the coverage of each side and the checkpoint errors, then revisit the missing sections.",pt="Confira a cobertura de cada lado e os erros de checagem. Depois recolete os trechos ausentes."},
    {id="city.works.side_report",kind="status",en="{0} {1}/{2} cells ({3:P0})",pt="{0} {1}/{2} células ({3:P0})"},
    {id="city.works.quality_report",kind="status",en="Mean density {0:F1} pts/m² · Worst check panel RMSE {1} m · Relative RMSE {2} m · Field uploads {3}",pt="Densidade média {0:F1} pts/m² · Maior RMSE de painel {1} m · RMSE relativo {2} m · Envios em campo {3}"},
    {id="city.works.side.south",kind="direction_label",en="South",pt="Sul"},
    {id="city.works.side.east",kind="direction_label",en="East",pt="Leste"},
    {id="city.works.side.north",kind="direction_label",en="North",pt="Norte"},
    {id="city.works.side.west",kind="direction_label",en="West",pt="Oeste"}
}
local groups={briefing={1,2},transfer={3,4,5,6},recovery={7,8,9},review={10,11,12,13,14,15}}
local function archive(language,group)
    if (language~='en' and language~='pt') or not groups[group] then return nil end
    local out={}
    for _,i in ipairs(groups[group]) do
        local c=cues[i];out[#out+1]={id=c.id,kind=c.kind,text=c[language]}
    end
    return out
end
GSA.worksFieldCueArchive={read=archive}
local function tell(player,text) outputChatBox('[GSA Works Archive] '..text,player,190,220,200,false) end
addCommandHandler('gsaworksfield',function(player,_,language,group,extra)
    if not isElement(player) or getElementType(player)~='player' then return end
    language=language or 'en';group=group or 'briefing'
    local rows=not extra and archive(language,group) or nil
    if not rows then return tell(player,'/gsaworksfield [en|pt] [briefing|transfer|recovery|review]') end
    local pt=language=='pt'
    tell(player,pt and 'Obra Fantasma · HIST-10: arquivo do jogo original, não estado atual.'
        or 'Ghost Construction · HIST-10: original game archive, not current state.')
    tell(player,pt and 'Teclas e locais descritos são do original. Avisos e valores entre chaves são apenas modelos, não eventos ou medições.'
        or 'Keys and locations describe the original game. Notices and values in braces are templates, not events or measurements.')
    for _,row in ipairs(rows) do
        local template=row.kind=='conditional_feedback' or row.kind=='status' or row.kind=='review_label'
        tell(player,(template and (pt and '[Modelo] ' or '[Template] ') or '')..row.text)
    end
end)
