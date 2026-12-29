-- generate background: tileable background generation
-- (POST /v2/create-image-pixflux-background) — answers 202 with a job
-- receipt: take data.job_id, then call 'job get <job id>' until
-- completed/failed.
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  if a.description == nil or a.description == "" then
    return {success = false, error = "description required"}
  end
  local w, h = shared.parse_size(a, "image_size", shared.SIZES.pixflux_background)
  if w == nil then
    return {success = false, error = h or "image_size required (16-400 each)"}
  end
  local tgs, terr = shared.num_arg(a, "text_guidance_scale")
  if terr then return {success = false, error = terr} end
  if tgs ~= nil and (tgs < 1 or tgs > 20) then
    return {success = false, error = "text_guidance_scale must be 1-20"}
  end
  local strength, serr2 = shared.int_arg(a, "init_image_strength")
  if serr2 then return {success = false, error = serr2} end
  if strength ~= nil and (strength < 1 or strength > 999) then
    return {success = false, error = "init_image_strength must be 1-999"}
  end
  local seed, serr = shared.int_arg(a, "seed")
  if serr then return {success = false, error = serr} end

  local body = {
    description = tostring(a.description),
    image_size = { width = w, height = h }
  }
  if a.negative_description ~= nil and a.negative_description ~= "" then
    body.negative_description = tostring(a.negative_description)
  end
  if tgs ~= nil then body.text_guidance_scale = tgs end
  local err = shared.check_enum(a.outline, shared.OUTLINES, "outline")
  if err then return {success = false, error = err} end
  err = shared.check_enum(a.shading, shared.SHADINGS, "shading")
  if err then return {success = false, error = err} end
  err = shared.check_enum(a.detail, shared.DETAILS, "detail")
  if err then return {success = false, error = err} end
  err = shared.check_enum(a.view, shared.VIEWS, "view")
  if err then return {success = false, error = err} end
  err = shared.check_enum(a.direction, shared.DIRECTIONS, "direction")
  if err then return {success = false, error = err} end
  if a.outline ~= nil and a.outline ~= "" then body.outline = a.outline end
  if a.shading ~= nil and a.shading ~= "" then body.shading = a.shading end
  if a.detail ~= nil and a.detail ~= "" then body.detail = a.detail end
  if a.view ~= nil and a.view ~= "" then body.view = a.view end
  if a.direction ~= nil and a.direction ~= "" then body.direction = a.direction end
  if shared.bool_arg(a, "isometric") then body.isometric = true end
  if shared.bool_arg(a, "no_background") then body.no_background = true end
  if a.background_removal_task ~= nil and a.background_removal_task ~= "" then
    err = shared.check_enum(a.background_removal_task, shared.BACKGROUND_REMOVAL_TASKS, "background_removal_task")
    if err then return {success = false, error = err} end
    body.background_removal_task = tostring(a.background_removal_task)
  end
  if a.init_image ~= nil and a.init_image ~= "" then
    local img, ierr = shared.read_image(ctx, a.init_image, "init_image")
    if img == nil then return {success = false, error = ierr} end
    body.init_image = img
    if strength ~= nil then body.init_image_strength = strength end
  end
  if a.color_image ~= nil and a.color_image ~= "" then
    local img, ierr = shared.read_image(ctx, a.color_image, "color_image")
    if img == nil then return {success = false, error = ierr} end
    body.color_image = img
  end
  if seed ~= nil then body.seed = seed end

  local r = shared.post(ctx, pkg, "/create-image-pixflux-background", body, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  if not r.receipt then
    return {success = false, error = "unexpected generate background response (expected a job receipt)"}
  end
  return shared.receipt(r.json, { note = "submitted — then call 'job get <job id>'", model = "pixflux-background" })
end
