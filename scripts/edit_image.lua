-- edit image: text-guided edit (POST /v2/edit-image)
-- 202 job receipt: data.job_id, then call 'job get <job id>'.
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  if a.description == nil or a.description == "" then
    return {success = false, error = "description required (1-500 chars)"}
  end
  if #a.description > 500 then
    return {success = false, error = "description must be 1-500 characters"}
  end
  local w, err = shared.int_arg(a, "width")
  if err then return {success = false, error = err} end
  local h, err = shared.int_arg(a, "height")
  if err then return {success = false, error = err} end
  if w == nil or h == nil then
    return {success = false, error = "width and height are required (16-400 each)"}
  end
  err = shared.check_size(w, h, shared.SIZES.edit_canvas)
  if err then return {success = false, error = err} end
  local rw, rh = shared.parse_size(a, "image_size", shared.SIZES.edit_ref)
  if rw == nil then
    return {success = false, error = rh or 'image_size required ("WxH", 16-400 each)'}
  end
  if a.image == nil or a.image == "" then
    return {success = false, error = "image required (filespace path)"}
  end
  local img, ierr = shared.read_image(ctx, a.image, "image")
  if img == nil then return {success = false, error = ierr} end

  local tgs, terr = shared.num_arg(a, "text_guidance_scale")
  if terr then return {success = false, error = terr} end
  if tgs ~= nil and (tgs < 1 or tgs > 10) then
    return {success = false, error = "text_guidance_scale must be 1-10"}
  end
  local seed, serr = shared.int_arg(a, "seed")
  if serr then return {success = false, error = serr} end
  local nb = shared.bool_arg(a, "no_background")

  local body = {
    image = img,
    image_size = { width = rw, height = rh },
    description = tostring(a.description),
    width = w,
    height = h
  }
  if tgs ~= nil then body.text_guidance_scale = tgs end
  if a.color_image ~= nil and a.color_image ~= "" then
    local cimg, cerr = shared.read_image(ctx, a.color_image, "color_image")
    if cimg == nil then return {success = false, error = cerr} end
    body.color_image = cimg
  end
  if seed ~= nil then body.seed = seed end
  if nb then body.no_background = true end
  -- upstream default is true; an explicit false must stay sendable
  if a.no_background == "false" then body.no_background = false end

  local r = shared.post(ctx, pkg, "/edit-image", body, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  if not r.receipt then
    return {success = false, error = "unexpected edit image response (expected a job receipt)"}
  end
  return shared.receipt(r.json, {
    note = "submitted - then call 'job get <job id>'",
    model = "edit_image",
    size = w .. "x" .. h,
    seed = seed or 0
  })
end
