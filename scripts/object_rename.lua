-- object rename: PATCH /objects/{object_id} (declared-request, free).
-- The kernel performs the request from the manifest `request` object
-- (AUTHORING.md section 6); this script reads ctx.request. Split per the #10
-- precedent: upstream's body fields are optional, templates cannot carry
-- optional args; objects have no prompt field, so this command carries `name`
-- (shared by all states) and `object state rename` carries `state_name` -
-- each exactly one required field, zero redundancy.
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
      why = "not found - wrong object_id"
    elseif req.status == 409 then
      why = "object has no state group to carry a name"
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
    meta = { usage = shared.usage_meta(j), model = "object_rename" }
  }
end
