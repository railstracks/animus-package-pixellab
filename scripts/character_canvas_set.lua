-- character canvas set: POST /characters/{character_id}/canvas (sync, free).
-- Sets the canvas to image_size, adding or removing transparent margin
-- around every rotation, centred on the pivot. Artwork is never scaled or
-- cropped: a smaller-than-artwork size is refused (400). Upstream error 409:
-- another canvas change is still running.
-- image_size: "WxH" (e.g. "64x64"); width and height 8-256, multiples of 4.
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  if a.character_id == nil or a.character_id == "" then
    return {success = false, error = "character_id required (from character list or a create result)"}
  end
  local w, hh = shared.parse_size(a, "image_size", shared.SIZES.canvas_set)
  if w == nil then
    return {success = false, error = hh or 'image_size required ("WxH", e.g. "64x64")'}
  end
  local r = shared.post(ctx, pkg, "/characters/" .. shared.encode_query_value(a.character_id) .. "/canvas", { image_size = { width = w, height = hh } }, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  local j = r.json
  return {
    success = true,
    data = j,
    meta = { usage = shared.usage_meta(j), model = "character_canvas_set", character_id = tostring(a.character_id), canvas = tostring(w) .. "x" .. tostring(h) }
  }
end
