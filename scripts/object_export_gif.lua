-- object export gif: GET /objects/{object_id}/gif (sync, free).
-- Without parameters: the rotations as a GIF turning through every
-- direction (200 ms each). With animation_group_id (+ direction): that
-- animation direction as a looping GIF. Pixels kept exact. Binary response:
-- written to the filespace, returned in files. Upstream 400: not completed,
-- or a bad parameter combination. No outfit param on objects (equipment is
-- characters-only).
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  if a.object_id == nil or a.object_id == "" then
    return {success = false, error = "object_id required (from object list or a create result)"}
  end
  local q = {}
  if a.animation_group_id ~= nil and a.animation_group_id ~= "" then
    q.animation_group_id = a.animation_group_id
  end
  if a.direction ~= nil and a.direction ~= "" then
    q.direction = a.direction
  end
  local n = 0
  for _ in pairs(q) do n = n + 1 end
  local path = "/objects/" .. shared.encode_query_value(a.object_id) .. "/gif"
  if n > 0 then
    path = shared.with_query(path, q)
  end
  local r = shared.get(ctx, pkg, path, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  local stamp = os.date("!%Y-%m-%dT%H:%M:%SZ", math.floor(ctx.now / 1000)):gsub("[^%w%.%-]", "")
  local f, werr = shared.write_binary(ctx, r.body, "object-" .. shared.encode_query_value(a.object_id) .. "-" .. stamp .. ".gif")
  if f == nil then
    return {success = false, error = werr}
  end
  return {
    success = true,
    data = { file = f.path },
    files = { f },
    meta = { model = "object_export_gif", object_id = tostring(a.object_id) }
  }
end
