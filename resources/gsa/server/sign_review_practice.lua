-- Prepared display cases from shared HIST-04 original presentation 0.1.0.
-- No account, vehicle, camera, evaluator, memory, or campaign state is read.
local cases={
    {id="field_single_views", field={12,12,12}, protected=0},
    {id="first_protected_single_views", field={12,12,0}, protected=12, office={0,12,12,12}, feedback="city.office.need_parallax"},
    {id="pending_opposite_not_in_office", field={12,12,12}, protected=12, office={0,12,12,12}, feedback="city.office.need_parallax"},
    {id="all_targets_low_image_quality", field={12,12,0}, protected=24, office={12,12,20,24}, feedback="city.office.invalid_photos"},
    {id="measurement_rework", field={12,12,0}, protected=24, office={12,12,24,24}, feedback="city.office.measurement_rework"},
    {id="privacy_rework", field={12,12,0}, protected=24, office={12,12,24,24}, feedback="city.office.review_privacy"},
}
local copy={
    en={
        field="Targets photographed %d/%d · Photos on device %d",
        office="Office review · %d/%d required targets · %d/%d valid photos",
        collect="Photograph each target from two separated positions, then upload your photos.",
        feedback={
            ["city.office.need_parallax"]="Some targets could not be measured. Photograph each from two different positions, then upload again.",
            ["city.office.measurement_rework"]="Measurements missed the quality limit. Try wider separation between camera positions and upload again.",
            ["city.office.invalid_photos"]="Too few uploaded photos pass image quality checks. Retake blurred or obstructed shots and upload them.",
            ["city.office.review_privacy"]="Confirm the privacy masks in the Office tab, then process again.",
        },
        title="HIST-04 Avenue Traffic Signs: prepared display only.",
        protected="Photos protected: %d.",
        absent="No protected Office review yet.",
        notice="No mission acceptance, spacing result, privacy approval or delivery.",
        name={"First field pass","First protected review","Pending opposite views","Low image quality","Measurement rework","Privacy rework"},
    },
    pt={
        field="Alvos fotografados %d/%d · Fotos no dispositivo %d",
        office="Revisão do escritório · %d/%d alvos obrigatórios · %d/%d fotos válidas",
        collect="Fotografe cada alvo de duas posições separadas e descarregue as fotos.",
        feedback={
            ["city.office.need_parallax"]="Alguns alvos ainda não foram medidos. Fotografe cada um de duas posições diferentes e descarregue novamente.",
            ["city.office.measurement_rework"]="As medições ficaram fora da tolerância. Aumente a distância entre as posições das fotos e descarregue novamente.",
            ["city.office.invalid_photos"]="Poucas fotos enviadas passaram no controle de qualidade. Refaça e envie as imagens borradas ou obstruídas.",
            ["city.office.review_privacy"]="Confirme as máscaras de privacidade na aba Escritório e processe novamente.",
        },
        title="HIST-04 Placas da Avenida: exemplo de apresentação.",
        protected="Fotos protegidas: %d.",
        absent="Ainda não há revisão protegida no Escritório.",
        notice="Não aceita missão, calcula distâncias, aprova privacidade nem entrega.",
        name={"Primeira passagem de campo","Primeira revisão protegida","Vistas opostas pendentes","Baixa qualidade de imagem","Refazer medições","Refazer privacidade"},
    },
}
local function tell(p,line) outputChatBox('[GSA Signs] '..line,p,190,220,200,false) end
addCommandHandler('gsasignreview', function(p,_,lang,choice,extra)
    if not isElement(p) or getElementType(p)~='player' then return end
    if not choice and type(lang)=='string' and lang:match('^[1-6]$') then choice=lang;lang='en' end
    local t=copy[lang or 'en']
    if extra or not t or type(choice)~='string' or not choice:match('^[1-6]$') then
        return tell(p,'Use /gsasignreview [en|pt] <1-6>.')
    end
    local i=tonumber(choice)
    local c=cases[i]
    tell(p,t.title)
    tell(p,t.name[i])
    tell(p,t.field:format(c.field[1],c.field[2],c.field[3]))
    tell(p,t.protected:format(c.protected))
    if c.office then
        tell(p,t.office:format(c.office[1],c.office[2],c.office[3],c.office[4]))
        tell(p,t.feedback[c.feedback])
    else
        tell(p,t.absent)
        tell(p,t.collect)
    end
    tell(p,t.notice)
end)
