-- character tags set: PATCH /characters/{character_id}/tags (declared-request,
-- free). Replaces ALL tags on the character with the provided list (upstream
-- semantics). Declared-request per AUTHORING.md section 6: the kernel
-- performs the PATCH from the manifest request object; this script reads
-- ctx.request. Tags arrive as tags_json, a ready-made JSON array string
-- (a declared template cannot carry a Lua array; strings insert unescaped).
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
    if req.status == 400 then
      why = "invalid tag format - tags must be strings (max 20)"
    elseif req.status == 401 then
      why = "authentication failed - check api_token (https://pixellab.ai/account)"
    elseif req.status == 404 then
      why = "not found - wrong character_id"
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
    meta = { usage = shared.usage_meta(j), model = "character_tags_set" }
  }
end
