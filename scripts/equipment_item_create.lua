-- equipment item create: POST /characters/{character_id}/equipment/items
-- (job: 200 + job id, tier 1+; cost charged when the item is on the
-- character). Creates one equipment item for the character, drawn after
-- description (and optional reference image), in the character's palette
-- when it has one (use_palette default true). Pass estimate=true to only
-- return the cost. Returns the standard receipt, then call job get <job id>.
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  if a.character_id == nil or a.character_id == "" then
    return {success = false, error = "character_id required (from character list or a create result)"}
  end
  if a.slot == nil or a.slot == "" then
    return {success = false, error = "slot required - one of: head, hair, top, bottoms, shoes, shoulders, back, arms, hands, waist, tack, saddle, barding, legwear"}
  end
  local err = shared.check_enum(a.slot, shared.EQUIP_SLOTS, "slot")
  if err then return {success = false, error = err} end
  if a.description == nil or a.description == "" then
    return {success = false, error = "description required - this one piece and nothing else (e.g. a single sword, not the hero's whole kit)"}
  end
  local body = { slot = a.slot, description = a.description }
  if a.name ~= nil and a.name ~= "" then
    body.name = a.name
  end
  if a.use_palette == false then body.use_palette = false end
  if a.estimate == true then body.estimate = true end
  if a.reference_image ~= nil and a.reference_image ~= "" then
    local img, ierr = shared.read_image(ctx, a.reference_image, "reference_image")
    if img == nil then
      return {success = false, error = ierr}
    end
    body.reference_image = img
  end
  local r = shared.post(ctx, pkg, "/characters/" .. shared.encode_query_value(a.character_id) .. "/equipment/items", body, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  return shared.receipt(r.json, {
    note = "submitted - then call 'job get <job id>'",
    model = "equipment_item_create", character_id = tostring(a.character_id), slot = a.slot
  })
end
