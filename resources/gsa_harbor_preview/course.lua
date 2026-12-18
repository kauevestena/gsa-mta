-- Fixed +X placement above the base map in a private test dimension.
-- x=0 is the west reference, x=124 the blue offload reference, x=248 east.
-- This visual preview does not start recording or give mission credit.
HarborPreview = {
    west_z=450,
    west_x=0,
    blue_x=124,
    east_x=248,
    stage_x=-8,
    drive_x=-2,
    drive_y=-2,
    drive_model=482,
    first_dimension=60000,
    last_dimension=60007,
    mount='gsa.harborPreview.mount',
    dismiss='gsa.harborPreview.dismiss',
    report='gsa.harborPreview.report',
    deck_probe='gsa.harborPreview.deckProbe',
}
