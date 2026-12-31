-- character get: GET /characters/{character_id} (sync, free) - full detail.
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  if a.character_id == nil or a.character_id == "" then
    return {success = false, error = "character_id required (from character list or a create result)"}
  end
  local r = shared.get(ctx, pkg, "/characters/" .. shared.encode_query_value(a.character_id))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  local j = r.json
  if type(j) ~= "table" or j.id == nil then
    return {success = false, error = "unexpected response shape (no character detail)"}
  end
  return {
    success = true,
    data = j,
    meta = { usage = shared.usage_meta(j), model = "character_get", character_id = tostring(a.character_id) }
  }
end
