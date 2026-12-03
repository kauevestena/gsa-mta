-- Presentation only; numerical decisions belong to the server.
addEventHandler("onClientResourceStart",resourceRoot,function()
    outputChatBox("GSA survey core loaded. /gsaenu shows the current datum position.")
end)

addEventHandler("onClientResourceStart",resourceRoot,function()
    outputChatBox("MMS synthetic training: /gsastart, move sideways, /gsacapture, /gsastatus, /gsadeliver.")
    bindKey("c","down","gsacapture")
end)
