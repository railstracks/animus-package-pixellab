-- remove background: transparent-background cutout (POST /v2/remove-background, sync)
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  if a.image == nil or a.image == "" then
    return {success = false, error = "image required (filespace path)"}
  end
  local img, ierr = shared.read_image(ctx, a.image, "image")
  if img == nil then return {success = false, error = ierr} end
  local w, h = shared.parse_size(a, "image_size", shared.SIZES.removebg)
  if w == nil then
    return {success = false, error = h or 'image_size required ("WxH", 1-400 each)'}
  end
  local err = shared.check_enum(a.background_removal_task, shared.BACKGROUND_REMOVAL_TASKS, "background_removal_task")
  if err then return {success = false, error = err} end
  local seed, serr = shared.int_arg(a, "seed")
  if serr then return {success = false, error = serr} end

  local body = { image = img, image_size = { width = w, height = h } }
  if a.background_removal_task ~= nil and a.background_removal_task ~= "" then
    body.background_removal_task = tostring(a.background_removal_task)
  end
  if a.text ~= nil and a.text ~= "" then
    if #a.text > 500 then
      return {success = false, error = "text must be 1-500 characters"}
    end
    body.text = tostring(a.text)
  end
  if seed ~= nil then body.seed = seed end

  local r = shared.post(ctx, pkg, "/remove-background", body, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  local j = r.json
  local base = shared.out_base(ctx, "remove_background", a.filename)
  local files, werr = shared.write_images(ctx, j.image, base)
  if files == nil then return {success = false, error = werr} end
  return {
    success = true,
    files = files,
    meta = {
      usage = shared.usage_meta(j),
      model = "remove_background",
      size = w .. "x" .. h,
      seed = seed or 0
    }
  }
end
