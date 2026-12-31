-- object export zip: GET /objects/{object_id}/zip (sync, free).
-- Every completed state of the object as one ZIP (the website's export):
-- rotation and animation frame PNGs plus a top-level metadata.json.
-- Binary response: written to the filespace, returned in files.
-- Upstream 400: not completed, or a bad parameter combination.
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  if a.object_id == nil or a.object_id == "" then
    return {success = false, error = "object_id required (from object list or a create result)"}
  end
  local r = shared.get(ctx, pkg, "/objects/" .. shared.encode_query_value(a.object_id) .. "/zip", shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  local stamp = os.date("!%Y-%m-%dT%H:%M:%SZ", math.floor(ctx.now / 1000)):gsub("[^%w%.%-]", "")
  local f, werr = shared.write_binary(ctx, r.body, "object-" .. shared.encode_query_value(a.object_id) .. "-" .. stamp .. ".zip")
  if f == nil then
    return {success = false, error = werr}
  end
  return {
    success = true,
    data = { file = f.path },
    files = { f },
    meta = { model = "object_export_zip", object_id = tostring(a.object_id) }
  }
end
