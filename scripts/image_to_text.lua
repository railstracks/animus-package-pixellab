-- image to text: describe an image (POST /v2/image-to-text, sync)
-- Costs a small fraction of a generation (~0.09 for a sprite).
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  if a.image == nil or a.image == "" then
    return {success = false, error = "image required (filespace path)"}
  end
  local img, ierr = shared.read_image(ctx, a.image, "image")
  if img == nil then return {success = false, error = ierr} end
  if a.prompt ~= nil and #a.prompt > 2000 then
    return {success = false, error = "prompt must be 1-2000 characters"}
  end

  local body = { image = img }
  if a.prompt ~= nil and a.prompt ~= "" then body.prompt = tostring(a.prompt) end

  local r = shared.post(ctx, pkg, "/image-to-text", body, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  local j = r.json
  return {
    success = true,
    data = { text = type(j) == "table" and j.text or nil },
    meta = { usage = shared.usage_meta(j), model = "image_to_text" }
  }
end
