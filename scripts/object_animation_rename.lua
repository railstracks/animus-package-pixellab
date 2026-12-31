-- object animation rename: PATCH /objects/{object_id}/animations/{animation_group_id}
-- (declared-request, free). Renames one animation (every direction of it),
-- addressed by the animation_group_id `object get` returns. Declared-request
-- per AUTHORING.md section 6: the kernel performs the PATCH; this script
-- reads ctx.request. display_name is required upstream (RenameAnimationRequest).
function run(ctx)
  local req = ctx.request
  if req == nil then
    return {success = false, error = "declared request did not run (no ctx.request) - this kernel image may not support declared-request commands"}
  end
  if req.error ~= nil and req.error ~= "" then
    return {success = false, error = "declared request failed: " .. tostring(req.error)}
  end
  if req.status ~= 200 then
    local why
    if req.status == 401 then
      why = "authentication failed - check api_token (https://pixellab.ai/account)"
    elseif req.status == 404 then
      why = "not found - wrong object_id or animation_group_id"
    elseif req.status == 429 then
      why = "rate limited - wait and retry"
    else
      why = "HTTP " .. tostring(req.status)
    end
    local detail = ""
    if type(req.json) == "table" and req.json.detail ~= nil then
      detail = " - " .. json.encode(req.json.detail):sub(1, 300)
    end
    return {success = false, error = why .. detail, http_status = req.status}
  end
  local j = req.json
  return {
    success = true,
    data = j,
    meta = { usage = shared.usage_meta(j), model = "object_animation_rename" }
  }
end
