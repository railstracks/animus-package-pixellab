-- create character 4 directions: the 4-direction character route
-- (POST /v2/create-character-with-4-directions) — answers 200 with a job
-- receipt; the character lands in the account's library when the job
-- completes. Keeps south/east/north/west; optional per-direction reference
-- images via `directions`. `view` includes oblique (max 128x128 there).
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  if a.description == nil or a.description == "" then
    return {success = false, error = "description required (1-2000 characters)"}
  end
  local description = tostring(a.description)
  if #description < 1 or #description > 2000 then
    return {success = false, error = "description must be 1-2000 characters"}
  end
  local w, h = shared.parse_size(a, "image_size", shared.SIZES.char_4dir)
  if w == nil then
    return {success = false, error = h or "image_size required (\"WxH\", 16-128 each)"}
  end
  if a.view == "oblique" and (w > 128 or h > 128) then
    return {success = false, error = "oblique view is limited to 128x128"}
  end
  local err = shared.check_enum(a.view, shared.ANIM_VIEWS, "view")
  if err then return {success = false, error = err} end
  local tgs, terr = shared.num_arg(a, "text_guidance_scale")
  if terr then return {success = false, error = terr} end
  if tgs ~= nil and (tgs < 1 or tgs > 20) then
    return {success = false, error = "text_guidance_scale must be 1-20"}
  end
  local seed, serr = shared.int_arg(a, "seed")
  if serr then return {success = false, error = serr} end
  if seed ~= nil and seed < 0 then
    return {success = false, error = "seed must be >= 0 (0 for random)"}
  end

  local body = {
    description = description,
    image_size = { width = w, height = h },
    async_mode = true
  }
  if tgs ~= nil then body.text_guidance_scale = tgs end
  if a.outline ~= nil and a.outline ~= "" then body.outline = tostring(a.outline) end
  if a.shading ~= nil and a.shading ~= "" then body.shading = tostring(a.shading) end
  if a.detail ~= nil and a.detail ~= "" then body.detail = tostring(a.detail) end
  if a.view ~= nil and a.view ~= "" then body.view = a.view end
  if shared.bool_arg(a, "isometric") then body.isometric = true end
  if a.color_image ~= nil and a.color_image ~= "" then
    local img, ierr = shared.read_image(ctx, a.color_image, "color_image")
    if img == nil then return {success = false, error = ierr} end
    body.color_image = img
    if shared.bool_arg(a, "force_colors") then body.force_colors = true end
  end
  if a.proportions ~= nil and a.proportions ~= "" then
    local p, perr = shared.parse_proportions(a.proportions, "proportions")
    if p == nil then return {success = false, error = perr} end
    body.proportions = p
  end
  if a.template_id ~= nil and a.template_id ~= "" then body.template_id = tostring(a.template_id) end
  -- directions: optional reference images per direction (south excluded:
  -- it is the route's own first direction; references you already drew)
  if a.directions ~= nil and a.directions ~= "" then
    local derr
    body.directions, derr = shared.parse_direction_map(ctx, a.directions, "directions",
      { east = true, north = true, west = true })
    if body.directions == nil then return {success = false, error = derr} end
  end
  body.output_type = "dict"
  if seed ~= nil then body.seed = seed end

  local r = shared.post(ctx, pkg, "/create-character-with-4-directions", body, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  if not r.receipt then
    return {success = false, error = "unexpected create character 4 directions response (expected a job receipt)"}
  end
  return shared.receipt(r.json, {
    note = "submitted — then call 'job get <job id>'; the character lands in your library when it completes",
    model = "create-character-with-4-directions"
  })
end
