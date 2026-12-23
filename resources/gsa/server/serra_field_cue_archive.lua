-- Original bilingual HIST-09 cue archive, never a live survey or hazard event.
local cues={
    {id="city.boundary.field_brief",kind="briefing",en="Drive to the Serra service road. Stop at both orange stations for each of the six monuments and press C to record a reading. Upload at the blue pads and process in the Office.",pt="Siga até a via de serviço da Serra. Pare nas duas estações laranja de cada um dos seis marcos e pressione C para registrar a leitura. Envie os lotes nos pontos azuis e processe no Escritório."},
    {id="city.boundary.office_help",kind="instruction",en="Two readings locate each monument. The Office checks agreement within 0.08 m and compares the resulting position to the published coordinates. A horizontal offset of at least 1.50 m confirms displacement.",pt="Duas leituras localizam cada marco. O Escritório verifica a concordância em até 0,08 m e compara a posição estimada às coordenadas publicadas. Um desvio horizontal de pelo menos 1,50 m confirma o deslocamento."},
    {id="city.boundary.capture_status",kind="status",en="Monuments with both readings {0}/6 · Pending {1} · Uploaded {2}",pt="Marcos com duas leituras {0}/6 · Pendentes {1} · Enviadas {2}"},
    {id="city.boundary.use_station",kind="instruction",en="Stop on an orange A or B station and press C.",pt="Pare em uma estação laranja A ou B e pressione C."},
    {id="city.boundary.station_occluded",kind="conditional_feedback",en="The instrument cannot see the monument from this station.",pt="O instrumento está sem visada para o marco nesta estação."},
    {id="city.boundary.storage",kind="conditional_feedback",en="The instrument cannot record. Check storage and vehicle status.",pt="O instrumento está sem condição de registrar. Confira o armazenamento e o estado do veículo."},
    {id="city.boundary.shot_recorded",kind="conditional_feedback",en="Monument {0} · Station {1} reading recorded",pt="Marco {0} · Leitura da estação {1} registrada"},
    {id="city.boundary.pursuit",kind="conditional_feedback",en="The claim jumpers are following you. Blue upload pads are protected.",pt="Os grileiros estão seguindo você. Os pontos azuis de envio são protegidos."},
    {id="city.boundary.vehicle_lost",kind="conditional_feedback",en="Boundary readings lost {0} · Uploaded readings preserved {1}",pt="Leituras de divisas perdidas {0} · Leituras enviadas preservadas {1}"},
    {id="city.boundary.recollect",kind="instruction",en="Check the station readings listed in the Office and return to the indicated monuments.",pt="Confira as leituras de estação no Escritório e retorne aos marcos indicados."},
    {id="city.boundary.unconfirmed",kind="review_label",en="Displacement unconfirmed",pt="Deslocamento a confirmar"},
    {id="city.boundary.moved",kind="review_label",en="Displacement confirmed",pt="Deslocamento confirmado"},
    {id="city.boundary.missing_station",kind="conditional_feedback",en="Monument {0} · Missing station {1}",pt="Marco {0} · Falta a estação {1}"},
    {id="city.boundary.result",kind="status",en="Monument {0} · Horizontal offset {1:F2} m · Repeat difference {2:F3} m · {3}",pt="Marco {0} · Desvio horizontal {1:F2} m · Diferença entre leituras {2:F3} m · {3}"}
}
local groups={briefing={1,2},field={3,4,5,6,7},recovery={8,9},review={10,11,12,13,14}}
local function archive(language,group)
    if (language~='en' and language~='pt') or not groups[group] then return nil end
    local out={}
    for _,i in ipairs(groups[group]) do
        local c=cues[i];out[#out+1]={id=c.id,kind=c.kind,text=c[language]}
    end
    return out
end
GSA.serraFieldCueArchive={read=archive}
local function tell(player,text) outputChatBox('[GSA Serra Archive] '..text,player,190,220,200,false) end
addCommandHandler('gsaserrafield',function(player,_,language,group,extra)
    if not isElement(player) or getElementType(player)~='player' then return end
    language=language or 'en';group=group or 'briefing'
    local rows=not extra and archive(language,group) or nil
    if not rows then return tell(player,'/gsaserrafield [en|pt] [briefing|field|recovery|review]') end
    local pt=language=='pt'
    tell(player,pt and 'Grileiros no Retrovisor · Levantamento de limites na Serra: arquivo do jogo original, não estado atual.'
        or 'Grilleiros in the Rearview · Serra Boundary Survey: original game archive, not current state.')
    tell(player,pt and 'Teclas e locais descritos são do original. Avisos e valores entre chaves são apenas modelos, não eventos ou medições.'
        or 'Keys and locations describe the original game. Notices and values in braces are templates, not events or measurements.')
    for _,row in ipairs(rows) do
        local template=row.kind=='conditional_feedback' or row.kind=='status' or row.kind=='review_label'
        tell(player,(template and (pt and '[Modelo] ' or '[Template] ') or '')..row.text)
    end
end)
