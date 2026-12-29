-- job cancel: cancel a background job (DELETE /v2/background-jobs/{job_id})
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  local job = a.job_id
  if job == nil or job == "" then
    return {success = false, error = "job_id required (from a submit result's data.job_id)"}
  end
  if type(job) ~= "string" then job = tostring(job) end

  local r = shared.delete(ctx, pkg, "/background-jobs/" .. job)
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  local j = r.json
  -- Spec-required fields: id, status, message (status described as `failed`
  -- after a cancel; 409-race and already-terminal responses are error codes,
  -- already mapped). Strict on required-field presence, honest passthrough
  -- otherwise.
  if type(j) ~= "table" or j.id == nil then
    return {success = false, error = "unexpected job cancel response"}
  end
  return {
    success = true,
    data = {
      job_id = j.id,
      status = j.status,
      message = j.message
    },
    meta = { usage = shared.usage_meta(j) }
  }
end
