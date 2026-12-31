-- equipment wear on animation: POST
-- /characters/{id}/equipment/animations/{animation_group_id} (job: 200 + job
-- id, tier 1+). Puts worn items onto an animation - costs far more than the
-- item did and copies what is wrong with it, so look at each item alone
-- first (GET /characters/{id}/spritesheet?outfit=<item_id>). Defaults to
-- every worn item; item_ids and directions narrow it. Pass estimate=true to
-- only return the cost. Returns the standard receipt, then call job get.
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
  local body = {}
  if a.item_ids ~= nil and a.item_ids ~= "" then
    local ids = {}
    for p in string.gmatch(tostring(a.item_ids), "[^,]+") do
      local t = p:gsub("^%s+", ""):gsub("%s+$", "")
      if t ~= "" then ids[#ids + 1] = t end
    end
    if #ids == 0 then
      return {success = false, error = "item_ids: no usable ids (comma-separated item ids)"}
    end
    body.item_ids = ids
  end
  if a.directions ~= nil and a.directions ~= "" then
    local dirs, derr = shared.parse_direction_list(a.directions, "directions")
    if dirs == nil then
      return {success = false, error = derr}
    end
    body.directions = dirs
  end
  if a.estimate == true then body.estimate = true end
  local r = shared.post(ctx, pkg, "/characters/" .. shared.encode_query_value(a.character_id) .. "/equipment/animations/" .. shared.encode_query_value(a.animation_group_id), body, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  return shared.receipt(r.json, {
    note = "submitted - then call 'job get <job id>'",
    model = "equipment_wear_on_animation", character_id = tostring(a.character_id), animation_group_id = tostring(a.animation_group_id)
  })
end
