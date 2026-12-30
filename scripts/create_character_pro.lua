-- create character pro: Pro-engine character creation
-- (POST /v2/create-character-pro) — answers 200 with a job receipt; the
-- character lands in the account's library when the job completes.
-- Cost: dynamic — typically 10-25 generations depending on output size.
-- method create_with_style: text-driven; create_from_concept: concept_image;
-- rotate_character: reference_image. style_character_id borrows the style
-- of one of your existing characters.
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  local w, h = shared.parse_size(a, "image_size", shared.SIZES.char_pro)
  if w == nil then
    return {success = false, error = h or "image_size required (\"WxH\", 32-168 each)"}
  end
  if a.description == nil or a.description == "" then
    return {success = false, error = "description required (1-2000 characters)"}
  end
  local description = tostring(a.description)
  if #description < 1 or #description > 2000 then
    return {success = false, error = "description must be 1-2000 characters"}
  end
  local method = a.method
  if method == nil or method == "" then
    method = "create_with_style"     -- first enum member
  end
  if method ~= "create_with_style" and method ~= "create_from_concept" and method ~= "rotate_character" then
    return {success = false, error = "method must be create_with_style/create_from_concept/rotate_character"}
  end
  if a.concept_image ~= nil and a.concept_image ~= "" and method ~= "create_from_concept" then
    return {success = false, error = "concept_image applies only to method create_from_concept"}
  end

  local body = {
    description = description,
    image_size = { width = w, height = h },
    method = method
  }
  if a.concept_image ~= nil and a.concept_image ~= "" then
    local img, ierr = shared.read_image(ctx, a.concept_image, "concept_image")
    if img == nil then return {success = false, error = ierr} end
    body.concept_image = img
  end
  if a.reference_image ~= nil and a.reference_image ~= "" then
    local img, ierr = shared.read_image(ctx, a.reference_image, "reference_image")
    if img == nil then return {success = false, error = ierr} end
    body.reference_image = img
  end
  if a.style_character_id ~= nil and a.style_character_id ~= "" then
    body.style_character_id = tostring(a.style_character_id)
  end
  if a.style_description ~= nil and a.style_description ~= "" then
    local sd = tostring(a.style_description)
    if #sd > 2000 then
      return {success = false, error = "style_description must be at most 2000 characters"}
    end
    body.style_description = sd
  end
  local err = shared.check_enum(a.view, shared.VIEWS, "view")
  if err then return {success = false, error = err} end
  if a.view ~= nil and a.view ~= "" then body.view = a.view end
  if a.template_id ~= nil and a.template_id ~= "" then body.template_id = tostring(a.template_id) end
  if a.target_palette ~= nil and a.target_palette ~= "" then
    local ok, pal = pcall(json.decode_safe, tostring(a.target_palette))
    if not ok then pal = nil end
    local p, perr = shared.check_palette(pal)
    if p == nil then return {success = false, error = perr} end
    body.target_palette = p
  end
  if shared.bool_arg(a, "no_background") then body.no_background = true end
  if shared.bool_arg(a, "paperdoll_base") then body.paperdoll_base = true end
  local seed, serr = shared.int_arg(a, "seed")
  if serr then return {success = false, error = serr} end
  if seed ~= nil then
    if seed < 0 then return {success = false, error = "seed must be >= 0 (0 for random)"} end
    body.seed = seed
  end

  local r = shared.post(ctx, pkg, "/create-character-pro", body, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  if not r.receipt then
    return {success = false, error = "unexpected create character pro response (expected a job receipt)"}
  end
  return shared.receipt(r.json, {
    note = "submitted — then call 'job get <job id>'; the character lands in your library when it completes",
    model = "create-character-pro"
  })
end
