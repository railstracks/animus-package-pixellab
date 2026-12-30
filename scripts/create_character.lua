-- create character: upstream's recommended entry point
-- (POST /v2/create-character-v3) — a reference image -> 8 views, or from
-- scratch. Answers 200 with a job receipt; the character lands in the
-- account's library when the job completes (read it back with 0.4.0's
-- 'character list'). data carries character_id alongside the job id.
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  if a.description == nil or a.description == "" then
    return {success = false, error = "description required (what the character looks like, used as prompt + display name)"}
  end
  local description = tostring(a.description)
  if #description < 1 or #description > 2000 then
    return {success = false, error = "description must be 1-2000 characters"}
  end
  local err = shared.check_enum(a.view, shared.VIEWS, "view")
  if err then return {success = false, error = err} end
  if a.n_directions ~= nil and a.n_directions ~= "" then
    local nd = tonumber(a.n_directions)
    if nd ~= 4 and nd ~= 8 then
      return {success = false, error = "n_directions must be 4 or 8"}
    end
  end
  local seed, serr = shared.int_arg(a, "seed")
  if serr then return {success = false, error = serr} end
  if seed ~= nil and seed < 0 then
    return {success = false, error = "seed must be >= 0 (0 for random)"}
  end
  local display_name = nil
  if a.name ~= nil and a.name ~= "" then
    display_name = tostring(a.name)
    if #display_name > 200 then
      return {success = false, error = "name must be at most 200 characters"}
    end
  end

  local body = { description = description }
  local has_ref = a.reference_image ~= nil and a.reference_image ~= ""
  if has_ref then
    local img, ierr = shared.read_image(ctx, a.reference_image, "reference_image")
    if img == nil then return {success = false, error = ierr} end
    body.reference_image = img
  end
  -- direction_images: reference mode only (sprites already drawn for other
  -- directions). With 4 directions, only east/north/west may appear (south
  -- is the reference itself).
  if a.direction_images ~= nil and a.direction_images ~= "" then
    if not has_ref then
      return {success = false, error = "direction_images applies to reference mode only (pass reference_image)"}
    end
    local allowed
    if tonumber(a.n_directions) == 4 then
      allowed = { east = true, north = true, west = true }
    end
    local derr
    body.direction_images, derr = shared.parse_direction_map(ctx, a.direction_images, "direction_images", allowed)
    if body.direction_images == nil then return {success = false, error = derr} end
  end
  if tonumber(a.n_directions) ~= nil then body.n_directions = tonumber(a.n_directions) end
  if a.image_size ~= nil and a.image_size ~= "" then
    local w, h = shared.parse_size(a, "image_size", shared.SIZES.char_v3)
    if w == nil then
      return {success = false, error = h or "image_size required (\"WxH\", 32-256 each)"}
    end
    body.image_size = { width = w, height = h }
  end
  if a.view ~= nil and a.view ~= "" then body.view = a.view end
  if a.template_id ~= nil and a.template_id ~= "" then body.template_id = tostring(a.template_id) end
  if display_name ~= nil then body.name = display_name end
  if shared.bool_arg(a, "no_background") then body.no_background = true end
  if a.outline ~= nil and a.outline ~= "" then body.outline = tostring(a.outline) end
  if a.detail ~= nil and a.detail ~= "" then body.detail = tostring(a.detail) end
  if shared.bool_arg(a, "enhance_prompt") then body.enhance_prompt = true end
  if shared.bool_arg(a, "paperdoll_base") then body.paperdoll_base = true end
  if seed ~= nil then body.seed = seed end

  local r = shared.post(ctx, pkg, "/create-character-v3", body, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  if not r.receipt then
    return {success = false, error = "unexpected create character response (expected a job receipt)"}
  end
  return shared.receipt(r.json, {
    note = "submitted — then call 'job get <job id>'; the character lands in your library when it completes",
    model = "create-character-v3"
  })
end
