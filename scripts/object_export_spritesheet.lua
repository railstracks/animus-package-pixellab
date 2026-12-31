-- object export spritesheet: GET /objects/{object_id}/spritesheet (sync, free).
-- Small ZIP holding the uniform-grid sheet PNG plus its layout JSON (row 0
-- rotations, then one row per animation direction). Binary response:
-- written to the filespace, returned in files. Upstream 400: object has no
-- rotation images yet.
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  if a.object_id == nil or a.object_id == "" then
    return {success = false, error = "object_id required (from object list or a create result)"}
  end
  local r = shared.get(ctx, pkg, "/objects/" .. shared.encode_query_value(a.object_id) .. "/spritesheet", shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  local stamp = os.date("!%Y-%m-%dT%H:%M:%SZ", math.floor(ctx.now / 1000)):gsub("[^%w%.%-]", "")
  local f, werr = shared.write_binary(ctx, r.body, "object-" .. shared.encode_query_value(a.object_id) .. "-spritesheet-" .. stamp .. ".zip")
  if f == nil then
    return {success = false, error = werr}
  end
  return {
    success = true,
    data = { file = f.path },
    files = { f },
    meta = { model = "object_export_spritesheet", object_id = tostring(a.object_id) }
  }
end
