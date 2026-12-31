-- character animation mirror: POST
-- /characters/{character_id}/animations/{animation_group_id}/mirror (sync,
-- free). Creates a mirrored copy of one direction as a new direction
-- (nothing is generated). Upstream enum: east|west|south-east|south-west|
-- north-east|north-west (north/south have no horizontal mirror). Upstream
-- 200 returns {usage, animation_group_id, source_direction, target_direction,
-- frames_created}.
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  if a.character_id == nil or a.character_id == "" then
    return {success = false, error = "character_id required (from character list or a create result)"}
  end
  if a.animation_group_id == nil or a.animation_group_id == "" then
    return {success = false, error = "animation_group_id required ([group: ...] from character get)"}
  end
  local sd = a.source_direction
  if sd == nil or sd == "" then
    return {success = false, error = "source_direction required (east, west, south-east, south-west, north-east, north-west - north and south have no horizontal mirror)"}
  end
  local valid = false
  for _, d in ipairs({ "east", "west", "south-east", "south-west", "north-east", "north-west" }) do
    if sd == d then valid = true break end
  end
  if not valid then
    return {success = false, error = "source_direction must be one of: east, west, south-east, south-west, north-east, north-west (north and south have no horizontal mirror)"}
  end
  local r = shared.post(ctx, pkg, "/characters/" .. shared.encode_query_value(a.character_id) .. "/animations/" .. shared.encode_query_value(a.animation_group_id) .. "/mirror", { source_direction = sd }, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  local j = r.json
  return {
    success = true,
    data = j,
    meta = { usage = shared.usage_meta(j), model = "character_animation_mirror", character_id = tostring(a.character_id), animation_group_id = tostring(a.animation_group_id), source_direction = sd }
  }
end
