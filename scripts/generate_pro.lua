-- generate pro: best-quality generation (POST /v2/generate-image-v2) —
-- answers 202 with a job receipt: take data.job_id, then call
-- 'job get <job id>' until completed/failed.
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  if a.description == nil or a.description == "" then
    return {success = false, error = "description required (1-4000 characters)"}
  end
  local desc = tostring(a.description)
  if #desc < 1 or #desc > 4000 then
    return {success = false, error = "description must be 1-4000 characters"}
  end
  local w, h = shared.parse_size(a, "image_size", shared.SIZES.gen_pro)
  if w == nil then
    return {success = false, error = h or "image_size required (16 to the aspect-ratio max: 792 wide / 688 high)"}
  end
  local seed, serr = shared.int_arg(a, "seed")
  if serr then return {success = false, error = serr} end

  local body = {
    description = desc,
    image_size = { width = w, height = h }
  }
  if shared.bool_arg(a, "no_background") then body.no_background = true end
  if seed ~= nil then body.seed = seed end

  -- style_image: filespace path + size ("WxH") + optional usage description;
  -- trait toggles via style_options (color_palette/outline/detail/shading)
  if a.style_image ~= nil and a.style_image ~= "" then
    local simg, simgerr = shared.read_image(ctx, a.style_image, "style_image")
    if simg == nil then return {success = false, error = simgerr} end
    if a.style_image_size == nil or a.style_image_size == "" then
      return {success = false, error = "style_image_size required (\"WxH\") when style_image is given"}
    end
    local sw, sh = shared.parse_size(a, "style_image_size", { min = 1 })
    if sw == nil then
      return {success = false, error = sh or "style_image_size required"}
    end
    body.style_image = { image = simg, size = { width = sw, height = sh } }
    if a.style_usage_description ~= nil and a.style_usage_description ~= "" then
      body.style_image.usage_description = tostring(a.style_usage_description)
    end
    if a.style_options ~= nil and a.style_options ~= "" then
      local ok, sopts = pcall(json.decode_safe, tostring(a.style_options))
      if not ok or type(sopts) ~= "table" then
        return {success = false, error = "style_options must be a JSON object string of booleans (color_palette, outline, detail, shading)"}
      end
      body.style_options = {
        color_palette = sopts.color_palette == true,
        outline = sopts.outline == true,
        detail = sopts.detail == true,
        shading = sopts.shading == true
      }
    end
  end

  -- reference_images: up to 4, comma-separated filespace paths; one size
  -- applies (each carries size + optional usage description)
  if a.reference_images ~= nil and a.reference_images ~= "" then
    local imgs, imerr = shared.read_images(ctx, a.reference_images, "reference_images")
    if imgs == nil then return {success = false, error = imerr} end
    if a.reference_image_size == nil or a.reference_image_size == "" then
      return {success = false, error = "reference_image_size required (\"WxH\") when reference_images are given"}
    end
    local rw, rh = shared.parse_size(a, "reference_image_size", { min = 1 })
    if rw == nil then
      return {success = false, error = rh or "reference_image_size required"}
    end
    if #imgs > 4 then
      return {success = false, error = "reference_images accepts up to 4 paths"}
    end
    local refs = {}
    for i, im in ipairs(imgs) do
      refs[#refs + 1] = { image = im, size = { width = rw, height = rh } }
    end
    body.reference_images = refs
  end

  if a.target_palette ~= nil and a.target_palette ~= "" then
    local ok, pal = pcall(json.decode_safe, tostring(a.target_palette))
    if not ok then pal = nil end
    local p, perr = shared.check_palette(pal)
    if p == nil then return {success = false, error = perr} end
    body.target_palette = p
  end

  local r = shared.post(ctx, pkg, "/generate-image-v2", body, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  if not r.receipt then
    return {success = false, error = "unexpected generate pro response (expected a job receipt)"}
  end
  return shared.receipt(r.json, { note = "submitted — then call 'job get <job id>'", model = "generate-image-v2" })
end
