-- rotate 8 pro: 8 rotations via the Pro engine (POST /v2/generate-8-rotations-v2)
-- answers 202 with a job receipt: take data.job_id, then call
-- 'job get <job id>' until completed/failed.
-- method rotate_character: reference_image + its true width/height (max 168).
-- method create_with_style: description. method create_from_concept:
-- concept_image (max 1024). Canvas 32-168 per side.
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  local w, h = shared.parse_size(a, "image_size", shared.SIZES.rotate8pro)
  if w == nil then
    return {success = false, error = h or "image_size required (\"WxH\", 32-168 each)"}
  end
  local method = a.method
  if method == nil or method == "" then
    method = "rotate_character"     -- first enum member = upstream default
  end
  if method ~= "rotate_character" and method ~= "create_with_style" and method ~= "create_from_concept" then
    return {success = false, error = "method must be rotate_character/create_with_style/create_from_concept"}
  end

  local body = { method = method, image_size = { width = w, height = h } }

  if a.reference_image ~= nil and a.reference_image ~= "" then
    local img, ierr = shared.read_image(ctx, a.reference_image, "reference_image")
    if img == nil then return {success = false, error = ierr} end
    local rw, rh = shared.parse_size(a, "reference_size", shared.SIZES.rotate8ref)
    if rw == nil then
      return {success = false, error = rh or "reference_size required with reference_image (\"WxH\", true pixel size, 1-168 each)"}
    end
    body.reference_image = { image = img, width = rw, height = rh }
  end
  if a.concept_image ~= nil and a.concept_image ~= "" then
    if method ~= "create_from_concept" then
      return {success = false, error = "concept_image applies only to method create_from_concept"}
    end
    local img, ierr = shared.read_image(ctx, a.concept_image, "concept_image")
    if img == nil then return {success = false, error = ierr} end
    local cw, ch = shared.parse_size(a, "concept_size", shared.SIZES.rotate8concept)
    if cw == nil then
      return {success = false, error = ch or "concept_size required with concept_image (\"WxH\", true pixel size, 1-1024 each)"}
    end
    body.concept_image = { image = img, width = cw, height = ch }
  end
  if method == "create_with_style" and (a.description == nil or a.description == "") then
    return {success = false, error = "description required for method create_with_style (what to create)"}
  end
  if a.description ~= nil and a.description ~= "" then
    local description = tostring(a.description)
    if #description > 2000 then
      return {success = false, error = "description must be at most 2000 characters"}
    end
    body.description = description
  end
  if a.style_description ~= nil and a.style_description ~= "" then
    local sd = tostring(a.style_description)
    if #sd > 500 then
      return {success = false, error = "style_description must be at most 500 characters"}
    end
    body.style_description = sd
  end
  local err = shared.check_enum(a.view, shared.VIEWS_ROT8PRO, "view")
  if err then return {success = false, error = err} end
  if a.view ~= nil and a.view ~= "" then body.view = a.view end
  local seed, serr = shared.int_arg(a, "seed")
  if serr then return {success = false, error = serr} end
  if seed ~= nil and seed < 0 then
    return {success = false, error = "seed must be >= 0 (0 for random)"}
  end
  if a.target_palette ~= nil and a.target_palette ~= "" then
    local ok, pal = pcall(json.decode_safe, tostring(a.target_palette))
    if not ok then pal = nil end
    local p, perr = shared.check_palette(pal)
    if p == nil then return {success = false, error = perr} end
    body.target_palette = p
  end
  if shared.bool_arg(a, "no_background") then body.no_background = true end
  if seed ~= nil then body.seed = seed end

  local r = shared.post(ctx, pkg, "/generate-8-rotations-v2", body, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  if not r.receipt then
    return {success = false, error = "unexpected rotate 8 pro response (expected a job receipt)"}
  end
  return shared.receipt(r.json, {
    note = "submitted — then call 'job get <job id>'",
    model = "generate-8-rotations-v2"
  })
end
