-- generate style: style-reference generation (POST /v2/generate-with-style-v2) —
-- answers 202 with a job receipt: take data.job_id, then call
-- 'job get <job id>' until completed/failed.
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  if a.description == nil or a.description == "" then
    return {success = false, error = "description required (1-2000 characters)"}
  end
  local desc = tostring(a.description)
  if #desc < 1 or #desc > 2000 then
    return {success = false, error = "description must be 1-2000 characters"}
  end
  if a.style_images == nil or a.style_images == "" then
    return {success = false, error = "style_images required (1-4 filespace paths, comma-separated)"}
  end
  local imgs, imerr = shared.read_images(ctx, a.style_images, "style_images")
  if imgs == nil then return {success = false, error = imerr} end
  if #imgs < 1 or #imgs > 4 then
    return {success = false, error = "style_images takes 1-4 paths"}
  end
  -- StyleImage requires width/height (<= 512, "matches model") — one size
  -- applies to all style images
  if a.style_image_size == nil or a.style_image_size == "" then
    return {success = false, error = "style_image_size required (\"WxH\", max 512 each) — the style images' pixel size"}
  end
  local sw, sh = shared.parse_size(a, "style_image_size", { min = 1, max = 512 })
  if sw == nil then
    return {success = false, error = sh or "style_image_size required"}
  end
  local seed, serr = shared.int_arg(a, "seed")
  if serr then return {success = false, error = serr} end

  local body = {
    description = desc
  }
  local styles = {}
  for i, im in ipairs(imgs) do
    styles[#styles + 1] = { image = im, width = sw, height = sh }
  end
  body.style_images = styles
  if a.style_description ~= nil and a.style_description ~= "" then
    local sd = tostring(a.style_description)
    if #sd > 500 then
      return {success = false, error = "style_description must be at most 500 characters"}
    end
    body.style_description = sd
  end
  if shared.bool_arg(a, "no_background") then body.no_background = true end
  if seed ~= nil then body.seed = seed end
  if a.target_palette ~= nil and a.target_palette ~= "" then
    local ok, pal = pcall(json.decode_safe, tostring(a.target_palette))
    if not ok then pal = nil end
    local p, perr = shared.check_palette(pal)
    if p == nil then return {success = false, error = perr} end
    body.target_palette = p
  end
  -- image_size was REMOVED upstream (spec marks the field "REMOVED.") —
  -- not exposed; the style images' dimensions drive the output size.

  local r = shared.post(ctx, pkg, "/generate-with-style-v2", body, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  if not r.receipt then
    return {success = false, error = "unexpected generate style response (expected a job receipt)"}
  end
  return shared.receipt(r.json, { note = "submitted — then call 'job get <job id>'", model = "generate-with-style-v2" })
end
