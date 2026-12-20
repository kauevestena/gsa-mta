-- Plain wire values only: frame closures stay inside the survey resource.
function parkArtControl(start, finish, check, observations)
    local park=GSA.park_sprint
    local fit, why=park.course_visual_control(start,finish,check)
    if not fit then return nil,why end
    local samples=park.course_visual_ground_targets(fit)
    if not samples then return nil,'invalid_course_samples' end
    if observations~=nil then
        local report=park.course_visual_ground_report(fit,observations)
        if not report then return nil,'unverified_course_ground' end
        if not report.ok then
            -- Return bounded plain data, not frame functions or caller values.
            -- The operator can find the failed ray without mounting the model.
            for _,issue in ipairs(report.issues) do issue.target=samples[issue.sample] end
            return nil,'unverified_course_ground',report
        end
    end
    return {position=fit.model_pivot, heading_deg=math.deg(fit.heading_rad), samples=samples}
end
