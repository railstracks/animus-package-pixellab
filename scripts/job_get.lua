-- job get: background job status (GET /v2/background-jobs/{job_id})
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

  local r = shared.get(ctx, pkg, "/background-jobs/" .. job)
  if not r.ok then
    return {success = false, error = r.error, http_status = r.http_status}
  end
  local j = r.json
  if type(j) ~= "table" or (j.status == nil and j.id == nil) then
    return {success = false, error = "unexpected job get response"}
  end
  local data = {
    id = j.id,
    status = j.status,
    created_at = j.created_at,
    last_response = j.last_response
  }
  if data.last_response ~= nil and type(data.last_response) ~= "table" then
    data.last_response = nil
  end
  local meta = { usage = shared.usage_meta(j) }
  if data.status == "completed" then
    local img = data.last_response and (data.last_response.image or data.last_response.images)
    if img ~= nil then
      local files, werr = shared.write_images(ctx, img,
        shared.out_base(ctx, "job", nil, nil, nil))
      if files == nil then return {success = false, error = werr} end
      data.files = files
      meta.note = "completed — images written to filespace"
    end
    -- Data-shaped results (no images): e.g. 'skeleton estimate custom'
    -- completes with {rig, kind, frames} — skeleton data, not files. The
    -- files-vs-data decision lives HERE (per issue #6), not inside
    -- shared.job_files, so generation jobs keep writing images exactly as
    -- before.
    if data.files == nil and data.last_response ~= nil and
       (data.last_response.rig ~= nil or data.last_response.frames ~= nil) then
      data.result = {
        rig = data.last_response.rig,
        kind = data.last_response.kind,
        frames = data.last_response.frames
      }
      meta.note = "completed — skeleton data returned in data.result (rig + kind + frames); no files. Feed data.result.rig as 'rig', a frame of data.result.frames as 'first_frame_keypoints', the rest edited as 'keypoints' to 'animate skeleton v3'"
    end
  end
  if data.status == "processing" then
    meta.note = "still running — call 'job get " .. job .. "' again"
  end
  if data.status == "failed" then
    local err_text = nil
    if data.last_response ~= nil and type(data.last_response) == "table" then
      err_text = data.last_response.error or data.last_response.message
        or data.last_response.detail
    end
    if err_text ~= nil then
      meta.error = err_text
      meta.note = "job failed — " .. tostring(err_text)
    end
  end
  return {success = true, data = data, files = data.files, meta = meta}
end
