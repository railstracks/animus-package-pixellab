-- resize: AI resize/restyle to a target canvas (POST /v2/resize, sync)
-- Costs 1 generation per call at every supported size.
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  if a.description == nil or a.description == "" then
    return {success = false, error = "description required (1-2000 chars)"}
  end
  if #a.description > 2000 then
    return {success = false, error = "description must be 1-2000 characters"}
  end
  if a.reference_image == nil or a.reference_image == "" then
    return {success = false, error = 'reference_image required (filespace path) + reference_image_size "WxH"'}
  end
  local rw, rh = shared.parse_size(a, "reference_image_size", shared.SIZES.resize)
  if rw == nil then
    return {success = false, error = rh or 'reference_image_size required ("WxH", 16-200 each)'}
  end
  local tw, th = shared.parse_size(a, "target_size", shared.SIZES.resize)
  if tw == nil then
    return {success = false, error = th or 'target_size required ("WxH", 16-200 each)'}
  end
  local rimg, rerr = shared.read_image(ctx, a.reference_image, "reference_image")
  if rimg == nil then return {success = false, error = rerr} end
  local err = shared.check_enum(a.view, shared.VIEWS, "view")
  if err then return {success = false, error = err} end
  err = shared.check_enum(a.direction, shared.DIRECTIONS, "direction")
  if err then return {success = false, error = err} end
  local strength, serr = shared.num_arg(a, "init_image_strength")
  if serr then return {success = false, error = serr} end
  local seed, serr = shared.int_arg(a, "seed")
  if serr then return {success = false, error = serr} end

  local body = {
    description = tostring(a.description),
    reference_image = rimg,
    reference_image_size = { width = rw, height = rh },
    target_size = { width = tw, height = th }
  }
  if a.view ~= nil and a.view ~= "" then body.view = a.view end
  if a.direction ~= nil and a.direction ~= "" then body.direction = a.direction end
  if shared.bool_arg(a, "isometric") then body.isometric = true end
  if shared.bool_arg(a, "oblique_projection") then body.oblique_projection = true end
  if a.no_background == "false" then body.no_background = false end
  if shared.bool_arg(a, "no_background") then body.no_background = true end
  if a.color_image ~= nil and a.color_image ~= "" then
    local cimg, cerr = shared.read_image(ctx, a.color_image, "color_image")
    if cimg == nil then return {success = false, error = cerr} end
    body.color_image = cimg
  end
  if a.init_image ~= nil and a.init_image ~= "" then
    local iimg, ierr = shared.read_image(ctx, a.init_image, "init_image")
    if iimg == nil then return {success = false, error = ierr} end
    body.init_image = iimg
    if strength ~= nil then body.init_image_strength = strength end
  end
  if seed ~= nil then body.seed = seed end

  local r = shared.post(ctx, pkg, "/resize", body, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  local j = r.json
  local base = shared.out_base(ctx, "resize", a.filename, seed)
  local files, werr = shared.write_images(ctx, j.image, base)
  if files == nil then return {success = false, error = werr} end
  return {
    success = true,
    files = files,
    meta = {
      usage = shared.usage_meta(j),
      model = "resize",
      size = tw .. "x" .. th,
      source = rw .. "x" .. rh,
      seed = seed or 0,
      cost = "1 generation"
    }
  }
end
