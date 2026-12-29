-- image to pixelart: convert an image to pixel art (POST /v2/image-to-pixelart)
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  local img, ierr = shared.read_image(ctx, a.image, "image")
  if img == nil then return {success = false, error = ierr} end
  if a.image_size == nil or a.image_size == "" then
    return {success = false, error = "image_size required (\"WxH\" of the pixel-art canvas; 16-2048 each)"}
  end
  if a.output_size == nil or a.output_size == "" then
    return {success = false, error = "output_size required (\"WxH\" of the returned image; 16-512 each)"}
  end
  local sw, sh = shared.parse_size(a, "image_size", shared.SIZES.image_to_pixelart_src)
  if sw == nil then
    return {success = false, error = sh or "image_size required"}
  end
  local ow, oh = shared.parse_size(a, "output_size", shared.SIZES.output_size)
  if ow == nil then
    return {success = false, error = oh or "output_size required"}
  end
  local tgs, terr = shared.num_arg(a, "text_guidance_scale")
  if terr then return {success = false, error = terr} end
  if tgs ~= nil and (tgs < 1 or tgs > 20) then
    return {success = false, error = "text_guidance_scale must be 1-20"}
  end
  local seed, serr = shared.int_arg(a, "seed")
  if serr then return {success = false, error = serr} end

  local body = {
    image = img,
    image_size = { width = sw, height = sh },
    output_size = { width = ow, height = oh }
  }
  if tgs ~= nil then body.text_guidance_scale = tgs end
  if shared.bool_arg(a, "fixer") then body.fixer = true end
  if seed ~= nil then body.seed = seed end

  local r = shared.post(ctx, pkg, "/image-to-pixelart", body, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  local base = shared.out_base(ctx, "pixelart", a.filename, seed)
  local files, werr = shared.write_images(ctx, r.json.image, base)
  if files == nil then return {success = false, error = werr} end
  return {
    success = true,
    files = files,
    meta = {
      usage = shared.usage_meta(r.json),
      size = sw .. "x" .. sh,
      output = ow .. "x" .. oh
    }
  }
end
