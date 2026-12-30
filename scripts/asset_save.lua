-- asset save: write an image back into a library asset (POST /v2/save-to-asset)
-- SYNC: free, nothing generated; the response carries the save receipt.
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  if a.target == nil or a.target == "" then
    return {success = false, error = 'target required: character:<id>:<direction>, object:<id>[:<direction>][:<group>], gallery:<id>, gallery:new, tileset:<id>, or equipment:<char>:<item>:<direction>[:<group>]'}
  end
  if #a.target > 200 then
    return {success = false, error = "target must be 1-200 characters"}
  end
  local has_image = a.image ~= nil and a.image ~= ""
  local has_frames = a.frames ~= nil and a.frames ~= ""
  if has_image == has_frames then
    return {success = false, error = "give exactly one of image (one PNG or an animated GIF) and frames (JSON array of PNG paths)"}
  end
  local body = { target = tostring(a.target) }
  if has_image then
    local img, ierr = shared.read_image(ctx, a.image, "image")
    if img == nil then return {success = false, error = ierr} end
    -- animated GIFs carry their own format; PNG is the default
    local lower = tostring(a.image):lower()
    if lower:sub(-4) == ".gif" then img.format = "gif" end
    body.image = img
  else
    local ok, paths = pcall(json.decode_safe, tostring(a.frames))
    if not ok or type(paths) ~= "table" or paths[1] == nil then
      return {success = false, error = 'frames must be a JSON array of filespace paths, e.g. ["walk_f1.png","walk_f2.png"]'}
    end
    local out = {}
    for i, p in ipairs(paths) do
      local img, err = shared.read_image(ctx, p, "frames[" .. i .. "]")
      if img == nil then return {success = false, error = err} end
      out[#out + 1] = img
    end
    body.frames = out
  end
  if a.description ~= nil and a.description ~= "" then
    if a.target ~= "gallery:new" then
      return {success = false, error = 'description is only valid with target "gallery:new"'}
    end
    if #a.description > 500 then
      return {success = false, error = "description must be 1-500 characters"}
    end
    body.description = tostring(a.description)
  end
  if a.name ~= nil and a.name ~= "" then
    if a.target ~= "gallery:new" then
      return {success = false, error = 'name is only valid with target "gallery:new"'}
    end
    if #a.name > 120 then
      return {success = false, error = "name must be 1-120 characters"}
    end
    body.name = tostring(a.name)
  end

  local r = shared.post(ctx, pkg, "/save-to-asset", body, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  local j = r.json
  return {
    success = true,
    data = {
      action = type(j) == "table" and j.action or nil,
      target = type(j) == "table" and j.target or body.target,
      kind = type(j) == "table" and j.kind or nil,
      width = type(j) == "table" and j.width or nil,
      height = type(j) == "table" and j.height or nil,
      frame_count = type(j) == "table" and j.frame_count or nil,
      changed_pixels = type(j) == "table" and j.changed_pixels or nil,
      previous_frames = type(j) == "table" and j.previous_frames or nil,
      note = type(j) == "table" and j.note or nil,
      usage = shared.usage_meta(j)
    }
  }
end
