-- create object: one-direction object creation
-- (POST /v2/create-1-direction-object) — answers 200 with a job receipt;
-- the object lands in the account's library when the job completes.
-- Uses the Pro Tools: 10-25 generations per call depending on result size.
-- view is 'top-down' or 'sidescroller'; style via style_images.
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
  if a.size ~= nil and a.size ~= "" then
    size, err = shared.int_arg(a, "size")
    if err then return {success = false, error = err} end
    if size ~= nil and (size < 16 or size > 256) then
      return {success = false, error = "size must be 16-256 (square)"}
    end
  end
  local err = shared.check_enum(a.view, shared.OBJECT_VIEWS_1, "view")
  if err then return {success = false, error = err} end

  local body = { description = description }
  if size ~= nil then body.size = size end
  if a.view ~= nil and a.view ~= "" then body.view = a.view end
  if a.style_images ~= nil and a.style_images ~= "" then
    local imgs, ierr = shared.read_images(ctx, a.style_images, "style_images")
    if imgs == nil or #imgs == 0 then
      return {success = false, error = "style_images could not be read (comma-separated filespace paths)"}
    end
    body.style_images = imgs
  end
  if a.item_descriptions ~= nil and a.item_descriptions ~= "" then
    local ok, arr = pcall(json.decode_safe, tostring(a.item_descriptions))
    if not ok or type(arr) ~= "table" or #arr == 0 then
      return {success = false, error = "item_descriptions must be a JSON array of strings (per-object descriptions)"}
    end
    body.item_descriptions = arr
  end
  if a.target_palette ~= nil and a.target_palette ~= "" then
    local ok, pal = pcall(json.decode_safe, tostring(a.target_palette))
    if not ok then pal = nil end
    local p, perr = shared.check_palette(pal)
    if p == nil then return {success = false, error = perr} end
    body.target_palette = p
  end

  local r = shared.post(ctx, pkg, "/create-1-direction-object", body, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  if not r.receipt then
    return {success = false, error = "unexpected create object response (expected a job receipt)"}
  end
  return shared.receipt(r.json, {
    note = "submitted — then call 'job get <job id>'; the object lands in your library when it completes",
    model = "create-1-direction-object"
  })
end
