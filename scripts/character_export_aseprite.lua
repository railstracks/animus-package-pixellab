-- character export aseprite: GET /characters/{character_id}/aseprite
-- (sync, free). One .aseprite file: a single layer with every image as a
-- frame, a 'rotations' tag over the rotation set, one tag per animation
-- direction (e.g. walk-south). Covers this state only. Binary response
-- written to the filespace, returned in files. Upstream 400: not completed,
-- or a bad parameter combination; 423: still being generated.
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  if a.character_id == nil or a.character_id == "" then
    return {success = false, error = "character_id required (from character list or a create result)"}
  end
  local r = shared.get(ctx, pkg, "/characters/" .. shared.encode_query_value(a.character_id) .. "/aseprite", shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  local stamp = os.date("!%Y-%m-%dT%H:%M:%SZ", math.floor(ctx.now / 1000)):gsub("[^%w%.%-]", "")
  local f, werr = shared.write_binary(ctx, r.body, "character-" .. shared.encode_query_value(a.character_id) .. "-" .. stamp .. ".aseprite")
  if f == nil then
    return {success = false, error = werr}
  end
  return {
    success = true,
    data = { file = f.path },
    files = { f },
    meta = { model = "character_export_aseprite", character_id = tostring(a.character_id) }
  }
end
