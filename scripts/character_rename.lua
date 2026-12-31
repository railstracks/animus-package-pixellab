-- character rename: PATCH /characters/{character_id} (declared-request, free).
-- The kernel performs the request from the manifest `request` object
-- (AUTHORING.md section 6); this script reads ctx.request and returns the
-- standard shape. Split proposal on issue #10: this command carries `name`
-- (shared by all states); `state_name` + `prompt` live on
-- `character state rename`.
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
      why = "not found - wrong character_id"
    elseif req.status == 409 then
      why = "character has no state group to carry a name"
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
    meta = { usage = shared.usage_meta(j), model = "character_rename" }
  }
end
