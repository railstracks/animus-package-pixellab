-- object canvas set: POST /objects/{object_id}/canvas (sync, free).
-- Sets the canvas to image_size, adding or removing transparent margin
-- around every rotation, centred on the pivot. Artwork never scaled or
-- cropped: a smaller-than-artwork size is refused (upstream 400); 409 while
-- another canvas change of the same object runs. Object canvases are
-- wider than characters: width and height each 8-400, multiples of 4.
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  if a.object_id == nil or a.object_id == "" then
    return {success = false, error = "object_id required (from object list or a create result)"}
  end
  local w, hh = shared.parse_size(a, "image_size", shared.SIZES.object_canvas)
  if w == nil then
    return {success = false, error = hh or 'image_size required ("WxH", e.g. "64x64")'}
  end
  local r = shared.post(ctx, pkg, "/objects/" .. shared.encode_query_value(a.object_id) .. "/canvas", { image_size = { width = w, height = hh } }, shared.slow_timeout_s(pkg))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  local j = r.json
  return {
    success = true,
    data = j,
    meta = { usage = shared.usage_meta(j), model = "object_canvas_set", object_id = tostring(a.object_id), canvas = tostring(w) .. "x" .. tostring(hh) }
  }
end
