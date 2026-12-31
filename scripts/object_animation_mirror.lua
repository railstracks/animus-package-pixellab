-- object animation mirror: POST /objects/{object_id}/animations/{animation_group_id}/mirror
-- (sync, free - nothing is generated). Creates the missing opposite
-- direction of an animation by flipping source_direction horizontally (the
-- website's Mirror); the new direction joins the same animation group.
-- Upstream enum: east|west|south-east|south-west|north-east|north-west
-- (north/south cannot be mirrored horizontally). Upstream 400: target
-- direction already exists, or is not on this asset.
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  if a.object_id == nil or a.object_id == "" then
    return {success = false, error = "object_id required (from object list or a create result)"}
  end
  if a.animation_group_id == nil or a.animation_group_id == "" then
    return {success = false, error = "animation_group_id required (from object get)"}
  end
  local sd = tostring(a.source_direction or "")
  local ok = false
  for _, d in ipairs({ "east", "west", "south-east", "south-west", "north-east", "north-west" }) do
    if sd == d then ok = true end
  end
  if not ok then
    return {success = false, error = "source_direction must be one of: east, west, south-east, south-west, north-east, north-west (north and south have no horizontal mirror)"}
  end
  local r = shared.post(ctx, pkg, "/objects/" .. shared.encode_query_value(a.object_id) .. "/animations/" .. shared.encode_query_value(a.animation_group_id) .. "/mirror", { source_direction = sd }, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  local j = r.json
  return {
    success = true,
    data = j,
    meta = { usage = shared.usage_meta(j), model = "object_animation_mirror", object_id = tostring(a.object_id), source_direction = sd }
  }
end
