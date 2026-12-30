-- create pixen: fast still images up to 768px (POST /v2/create-image-pixen)
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  if a.description == nil or a.description == "" then
    return {success = false, error = "description required"}
  end
  if a.image_size == nil or a.image_size == "" then
    return {success = false, error = "image_size required (\"WxH\", e.g. \"64x64\"; min 16, divisible by 4, area max 512x512, square below 32)"}
  end
  local w, h = shared.parse_size(a, "image_size", shared.SIZES.pixen)
  if w == nil then
    return {success = false, error = h or "image_size required (\"WxH\", e.g. \"64x64\"; min 16, divisible by 4, area max 512x512, square below 32)"}
  end
  local err = shared.check_enum(a.outline, shared.OUTLINES, "outline")
  if err then return {success = false, error = err} end
  err = shared.check_enum(a.detail, shared.DETAILS, "detail")
  if err then return {success = false, error = err} end
  err = shared.check_enum(a.view, shared.VIEWS, "view")
  if err then return {success = false, error = err} end
  err = shared.check_enum(a.direction, shared.DIRECTIONS, "direction")
  if err then return {success = false, error = err} end

  local body = {
    description = tostring(a.description),
    image_size = { width = w, height = h }
  }
  if a.outline ~= nil and a.outline ~= "" then body.outline = a.outline end
  if a.detail ~= nil and a.detail ~= "" then body.detail = a.detail end
  if a.view ~= nil and a.view ~= "" then body.view = a.view end
  if a.direction ~= nil and a.direction ~= "" then body.direction = a.direction end
  if shared.bool_arg(a, "no_background") then body.no_background = true end
  if a.background_removal_task ~= nil and a.background_removal_task ~= "" then
    err = shared.check_enum(a.background_removal_task, shared.BACKGROUND_REMOVAL_TASKS, "background_removal_task")
    if err then return {success = false, error = err} end
    body.background_removal_task = tostring(a.background_removal_task)
  end
  local seed, serr = shared.int_arg(a, "seed")
  if serr then return {success = false, error = serr} end
  if seed ~= nil then body.seed = seed end
  if shared.bool_arg(a, "enhance_prompt") then body.enhance_prompt = true end

  local r = shared.post(ctx, pkg, "/create-image-pixen", body, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  local base = shared.out_base(ctx, "pixen", a.filename, seed)
  local files, werr = shared.write_images(ctx, r.json.image, base)
  if files == nil then return {success = false, error = werr} end
  return {
    success = true,
    files = files,
    meta = {
      usage = shared.usage_meta(r.json),
      model = "pixen",
      size = w .. "x" .. h,
      enhanced = r.json.enhanced_prompt ~= nil,
      enhance_usage = r.json.enhance_usage
    }
  }
end
