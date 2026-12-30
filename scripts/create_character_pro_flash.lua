-- create character pro flash: fast character creation
-- (POST /v2/create-character-pro-flash) — answers 202 with a job receipt;
-- the character lands in the account's library when the job completes.
-- Run 'pro flash cost' first to price the call. From text (image_size
-- defaults to 64x64) or from an existing south-facing image
-- (first_frame XOR source_image_id).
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
  local has_src = a.source_image_id ~= nil and a.source_image_id ~= ""
  local has_frame = a.first_frame ~= nil and a.first_frame ~= ""
  if has_src and has_frame then
    return {success = false, error = "pass source_image_id OR first_frame, not both (mutually exclusive)"}
  end

  local body = { description = description }
  if has_src then
    body.source_image_id = tostring(a.source_image_id)
  end
  if has_frame then
    local img, ierr = shared.read_image(ctx, a.first_frame, "first_frame")
    if img == nil then return {success = false, error = ierr} end
    body.first_frame = img
  end
  if a.name ~= nil and a.name ~= "" then
    local name = tostring(a.name)
    if #name > 200 then
      return {success = false, error = "name must be at most 200 characters"}
    end
    body.name = name
  end
  local err = shared.check_enum(a.view, shared.VIEWS, "view")
  if err then return {success = false, error = err} end
  if a.view ~= nil and a.view ~= "" then body.view = a.view end
  if a.first_frame_direction ~= nil and a.first_frame_direction ~= "" then
    if a.first_frame_direction ~= "south" then
      return {success = false, error = "first_frame_direction is fixed to south on this route"}
    end
    body.first_frame_direction = "south"
  end
  local seed, serr = shared.int_arg(a, "seed")
  if serr then return {success = false, error = serr} end
  if seed ~= nil then
    if seed < 0 then return {success = false, error = "seed must be >= 0 (0 for random)"} end
    body.seed = seed
  end
  if a.image_size ~= nil and a.image_size ~= "" then
    local w, h = shared.parse_size(a, "image_size", shared.SIZES.pro_flash)
    if w == nil then
      return {success = false, error = h or "image_size must be \"WxH\" (defaults to 64x64 for text creation)"}
    end
    body.image_size = { width = w, height = h }
  end
  local style_ok, style_err = shared.apply_pro_flash_style(ctx, a, body)
  if style_ok == nil then
    return {success = false, error = style_err or "style_image invalid"}
  end
  if a.target_palette ~= nil and a.target_palette ~= "" then
    local ok, pal = pcall(json.decode_safe, tostring(a.target_palette))
    if not ok then pal = nil end
    local p, perr = shared.check_palette(pal)
    if p == nil then return {success = false, error = perr} end
    body.target_palette = p
  end
  if a.n_directions ~= nil and a.n_directions ~= "" and tonumber(a.n_directions) ~= 8 then
    return {success = false, error = "n_directions is fixed to 8 on this route"}
  end
  if a.template_id ~= nil and a.template_id ~= "" then
    local ok_t = false
    for _, t in ipairs(shared.TEMPLATES_EXTENDED) do
      if t == a.template_id then ok_t = true break end
    end
    if not ok_t then
      return {success = false, error = "template_id must be one of: " .. table.concat(shared.TEMPLATES_EXTENDED, ", ")}
    end
    body.template_id = a.template_id
  end
  if shared.bool_arg(a, "paperdoll_base") then body.paperdoll_base = true end

  local r = shared.post(ctx, pkg, "/create-character-pro-flash", body, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  if not r.receipt then
    return {success = false, error = "unexpected create character pro flash response (expected a job receipt)"}
  end
  return shared.receipt(r.json, {
    note = "submitted — then call 'job get <job id>'; the character lands in your library when it completes",
    model = "create-character-pro-flash"
  })
end
