-- create pro flash: one native pixel-art image, Pro Flash engine
-- (POST /v2/create-image-pro-flash) — answers 202 with a job receipt:
-- take data.job_id, then call 'job get <job id>' until completed/failed.
-- Five image generation units provisionally; run 'pro flash cost' first
-- when the size is unusual (this command does not call the pre-flight —
-- one HTTP call per invocation).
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
  local w, h = shared.parse_size(a, "image_size", shared.SIZES.pro_flash)
  if w == nil then
    return {success = false, error = h or "image_size required (native dimensions, checked against the canvas contract upstream)"}
  end

  local body = {
    description = desc,
    image_size = { width = w, height = h }
  }
  if shared.bool_arg(a, "no_background") then body.no_background = true end
  if a.project_id ~= nil and a.project_id ~= "" then
    body.project_id = tostring(a.project_id)
  end
  local seed, serr = shared.int_arg(a, "seed")
  if serr then return {success = false, error = serr} end
  if seed ~= nil then body.seed = seed end

  -- style_image: filespace path + required size ("WxH"), optional trait
  -- toggles via style_options (color_palette/outline/detail/shading)
  if a.style_image ~= nil and a.style_image ~= "" then
    local simg, simgerr = shared.read_image(ctx, a.style_image, "style_image")
    if simg == nil then return {success = false, error = simgerr} end
    if a.style_image_size == nil or a.style_image_size == "" then
      return {success = false, error = "style_image_size required (\"WxH\") when style_image is given"}
    end
    local sw, sh = shared.parse_size(a, "style_image_size", shared.SIZES.pro_flash)
    if sw == nil then
      return {success = false, error = sh or "style_image_size required"}
    end
    body.style_image = { image = simg, size = { width = sw, height = sh } }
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

  if a.target_palette ~= nil and a.target_palette ~= "" then
    local ok, pal = pcall(json.decode_safe, tostring(a.target_palette))
    if not ok then pal = nil end
    local p, perr = shared.check_palette(pal)
    if p == nil then return {success = false, error = perr} end
    body.target_palette = p
  end

  local r = shared.post(ctx, pkg, "/create-image-pro-flash", body, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  if not r.receipt then
    return {success = false, error = "unexpected create pro flash response (expected a job receipt)"}
  end
  return shared.receipt(r.json, {
    note = "submitted — then call 'job get <job id>'",
    model = "pro_flash",
    estimated_generations = type(r.json) == "table" and r.json.estimated_generations or nil,
    pricing_provisional = type(r.json) == "table" and r.json.pricing_provisional or nil
  })
end
