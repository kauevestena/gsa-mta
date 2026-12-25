-- Private server-requested local geometry, not a camera or campaign receipt.
-- There is intentionally no event sent back to the server.
local function kit()
    local resource=getResourceFromName('gsa_bus_course')
    return resource and getResourceState(resource)=='running' and exports.gsa_bus_course or nil
end
local function mount(corner,port,waterfront,dimension)
    if source~=resourceRoot then return end
    local course=kit()
    if course then course:mountBusCourse(corner,port,waterfront,dimension) end
end
local function unmount()
    if source~=resourceRoot then return end
    local course=kit()
    if course then course:unmountBusCourse() end
end
addEvent('gsa:busCourseMount',true)
addEventHandler('gsa:busCourseMount',resourceRoot,mount,false)
addEvent('gsa:busCourseUnmount',true)
addEventHandler('gsa:busCourseUnmount',resourceRoot,unmount,false)
addEventHandler('onClientResourceStop',resourceRoot,unmount,false)
