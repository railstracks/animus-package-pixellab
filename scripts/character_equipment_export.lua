-- character equipment export: GET /characters/{character_id}/equipment/export
-- (sync, free). Downloads the character's equipment as a ZIP. Binary
-- response: written to the filespace, returned in files.
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  if a.character_id == nil or a.character_id == "" then
    return {success = false, error = "character_id required (from character list or a create result)"}
  end
  local r = shared.get(ctx, pkg, "/characters/" .. shared.encode_query_value(a.character_id) .. "/equipment/export", shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  local stamp = os.date("!%Y-%m-%dT%H:%M:%SZ", math.floor(ctx.now / 1000)):gsub("[^%w%.%-]", "")
  local f, werr = shared.write_binary(ctx, r.body, "character-" .. shared.encode_query_value(a.character_id) .. "-equipment-" .. stamp .. ".zip")
  if f == nil then
    return {success = false, error = werr}
  end
  return {
    success = true,
    data = { file = f.path },
    files = { f },
    meta = { model = "character_equipment_export", character_id = tostring(a.character_id) }
  }
end
