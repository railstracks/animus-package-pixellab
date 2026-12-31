-- character export zip: GET /characters/{character_id}/zip (sync, free).
-- Downloads the character with all animations as a ZIP (rotations,
-- animation frames, metadata). Binary response: written to the filespace,
-- returned in files. Upstream 423: still being generated.
-- states (optional): comma-separated state ids to export, all within this
-- character's group.
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  if a.character_id == nil or a.character_id == "" then
    return {success = false, error = "character_id required (from character list or a create result)"}
  end
  local path = "/characters/" .. shared.encode_query_value(a.character_id) .. "/zip"
  if a.states ~= nil and a.states ~= "" then
    path = shared.with_query(path, { states = a.states })
  end
  local r = shared.get(ctx, pkg, path, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  local stamp = os.date("!%Y-%m-%dT%H:%M:%SZ", math.floor(ctx.now / 1000)):gsub("[^%w%.%-]", "")
  local f, werr = shared.write_binary(ctx, r.body, "character-" .. shared.encode_query_value(a.character_id) .. "-" .. stamp .. ".zip")
  if f == nil then
    return {success = false, error = werr}
  end
  return {
    success = true,
    data = { file = f.path },
    files = { f },
    meta = { model = "character_export_zip", character_id = tostring(a.character_id) }
  }
end
