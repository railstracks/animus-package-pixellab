-- character export spritesheet: GET /characters/{character_id}/spritesheet
-- (sync, free). Small ZIP holding the uniform-grid sheet PNG plus its layout
-- JSON (row 0 rotations, then one row per animation direction). Binary
-- response: written to the filespace, returned in files. Upstream 423:
-- still being generated; 409: outfit=worn with nothing worn, or an item not
-- made yet. outfit (optional): 'worn' = the character wearing its outfit,
-- or an item's item_id.
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  if a.character_id == nil or a.character_id == "" then
    return {success = false, error = "character_id required (from character list or a create result)"}
  end
  local path = "/characters/" .. shared.encode_query_value(a.character_id) .. "/spritesheet"
  if a.outfit ~= nil and a.outfit ~= "" then
    path = shared.with_query(path, { outfit = a.outfit })
  end
  local r = shared.get(ctx, pkg, path, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  local stamp = os.date("!%Y-%m-%dT%H:%M:%SZ", math.floor(ctx.now / 1000)):gsub("[^%w%.%-]", "")
  local f, werr = shared.write_binary(ctx, r.body, "character-" .. shared.encode_query_value(a.character_id) .. "-spritesheet-" .. stamp .. ".zip")
  if f == nil then
    return {success = false, error = werr}
  end
  return {
    success = true,
    data = { file = f.path },
    files = { f },
    meta = { model = "character_export_spritesheet", character_id = tostring(a.character_id) }
  }
end
