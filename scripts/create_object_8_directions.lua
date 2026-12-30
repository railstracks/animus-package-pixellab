-- create object 8 directions: 8-direction object creation
-- (POST /v2/create-8-direction-object) — answers 200 with a job receipt;
-- the object lands in the account's library when the job completes.
-- Uses the Pro Tools: 10-25 generations per call. From text, or from a
-- reference_image (generates 8 rotations of that exact image); style via
-- style_image or style_object_id.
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
  local size = nil
  local err
  if a.size ~= nil and a.size ~= "" then
    size, err = shared.int_arg(a, "size")
    if err then return {success = false, error = err} end
    if size ~= nil and (size < 24 or size > 168) then
      return {success = false, error = "size must be 24-168 (square; below 24 the eight angles stop being distinguishable)"}
    end
  end
  err = shared.check_enum(a.view, shared.VIEWS, "view")
  if err then return {success = false, error = err} end
  local has_ref = a.reference_image ~= nil and a.reference_image ~= ""
  local has_style_img = a.style_image ~= nil and a.style_image ~= ""
  local has_style_id = a.style_object_id ~= nil and a.style_object_id ~= ""
  if has_ref and has_style_img then
    return {success = false, error = "pass reference_image OR style_image, not both (rotate an existing object vs. create in a style)"}
  end
  if has_style_id and has_style_img then
    return {success = false, error = "pass style_object_id OR style_image, not both (two style sources)"}
  end

  local body = { description = description }
  if size ~= nil then body.size = size end
  if a.view ~= nil and a.view ~= "" then body.view = a.view end
  if has_ref then
    local img, ierr = shared.read_image(ctx, a.reference_image, "reference_image")
    if img == nil then return {success = false, error = ierr} end
    body.reference_image = img
  end
  if has_style_img then
    local img, ierr = shared.read_image(ctx, a.style_image, "style_image")
    if img == nil then return {success = false, error = ierr} end
    body.style_image = img
  end
  if has_style_id then body.style_object_id = tostring(a.style_object_id) end
  if a.target_palette ~= nil and a.target_palette ~= "" then
    local ok, pal = pcall(json.decode_safe, tostring(a.target_palette))
    if not ok then pal = nil end
    local p, perr = shared.check_palette(pal)
    if p == nil then return {success = false, error = perr} end
    body.target_palette = p
  end

  local r = shared.post(ctx, pkg, "/create-8-direction-object", body, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  if not r.receipt then
    return {success = false, error = "unexpected create object 8 directions response (expected a job receipt)"}
  end
  return shared.receipt(r.json, {
    note = "submitted — then call 'job get <job id>'; the object lands in your library when it completes",
    model = "create-8-direction-object"
  })
end
