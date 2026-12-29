-- pro flash cost: current Pro Flash pricing (GET /v2/pro-flash/cost)
-- Query parameters: operation (create|edit|inpaint|character|object),
-- width, height, optional n_directions. Answers 422 without the required
-- ones — validated client-side first (a mistake caught client-side costs
-- nothing). Free read on the kernel default timeout.
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  local OPERATIONS = { "create", "edit", "inpaint", "character", "object" }
  if a.operation == nil or a.operation == "" then
    return {success = false, error = "operation required (create | edit | inpaint | character | object)"}
  end
  local err = shared.check_enum(a.operation, OPERATIONS, "operation")
  if err then return {success = false, error = err} end
  if a.width == nil or a.width == "" then
    return {success = false, error = "width required"}
  end
  if a.height == nil or a.height == "" then
    return {success = false, error = "height required"}
  end
  local w, werr = shared.int_arg(a, "width")
  if werr then return {success = false, error = werr} end
  if w == nil or w < 1 then return {success = false, error = "width must be a positive integer"} end
  local h, herr = shared.int_arg(a, "height")
  if herr then return {success = false, error = herr} end
  if h == nil or h < 1 then return {success = false, error = "height must be a positive integer"} end
  local nd, nderr = shared.int_arg(a, "n_directions")
  if nderr then return {success = false, error = nderr} end
  if nd ~= nil and nd < 1 then return {success = false, error = "n_directions must be a positive integer"} end

  local params = { operation = tostring(a.operation), width = tostring(w), height = tostring(h) }
  if nd ~= nil then params.n_directions = tostring(nd) end
  local r = shared.get(ctx, pkg, shared.with_query("/pro-flash/cost", params))
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  if type(r.json) ~= "table" then
    return {success = false, error = "unexpected cost response"}
  end
  return { success = true, data = r.json, meta = { usage = shared.usage_meta(r.json) } }
end
