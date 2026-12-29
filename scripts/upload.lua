-- upload: store an image for 3 days and return the reference tools accept
-- (POST /v2/uploads, or POST /v2/uploads/{ticket} with a ticket)
--
-- Routing: spec paths are relative to the server base, and the pinned spec's
-- server base already carries the version (servers: https://api.pixellab.ai/v2),
-- so /uploads resolves to https://api.pixellab.ai/v2/uploads — the same
-- composition shared.post uses for every route (base_url + "/v2" + path).
-- This script bypasses shared.post not for routing but because the call is
-- multipart/form-data: it drives ctx.http.upload directly (kernel composes
-- the body and reads the file bytes; they never enter Lua).
-- Auth: the Bearer header rides the call; upstream authorises the ticket
-- route by the ticket itself ("Same upload, authorised by the URL instead of
-- a bearer token") and ignores the header there.
function run(ctx)
  local pkg = ctx.package
  if not shared.require_auth(pkg) then
    return {success = false, error = "api_token not configured (get one at https://pixellab.ai/account)"}
  end
  local a = ctx.args
  if a.image == nil or a.image == "" then
    return {success = false, error = "image required (filespace path)"}
  end
  if a.filename ~= nil and a.filename ~= "" and type(a.filename) ~= "string" then
    return {success = false, error = "filename must be a string"}
  end
  if a.ticket ~= nil and a.ticket ~= "" and type(a.ticket) ~= "string" then
    return {success = false, error = "ticket must be a string (the upload ticket id, 15-minute validity)"}
  end

  -- The part's name must be a files-area slug: the script-side path is
  -- already flat/validated by the kernel on arrival, so passthrough is safe.
  local ticket = a.ticket
  if ticket ~= nil and ticket ~= "" then
    ticket = tostring(ticket):gsub("[^%w%-_]", "")
    if ticket == "" then
      return {success = false, error = "ticket contained no usable characters"}
    end
  end

  local fname = tostring(a.image)
  local ext = fname:lower():match("%.([%w]+)$") or "png"
  if ext == "jpg" then ext = "jpeg" end
  local known = { png = "image/png", jpeg = "image/jpeg", gif = "image/gif",
                  webp = "image/webp", bmp = "image/bmp" }
  local mime = known[ext] or "application/octet-stream"
  if known[ext] == nil then
    return {success = false,
            error = "file type ." .. ext .. " not accepted — PNG, JPEG or any image Pillow reads (png/jpg/jpeg/gif/webp/bmp)"}
  end
  local fine = shared.sanitize_filename(a.filename, ext)

  local path = "/v2" .. (ticket ~= nil and "/uploads/" .. ticket or "/uploads")
  local url = shared.base_url(pkg) .. path
  local r = ctx.http.upload(url, {
    files = {
      {
        name = tostring(a.image),   -- package files-area slug (kernel reads it)
        field = "file",
        filename = fine,
        mime = mime
      }
    },
    headers = { ["Authorization"] = "Bearer " .. tostring(pkg.get_state("api_token")) },
    timeout_s = 60
  })
  if r == nil or r.error ~= nil and r.error ~= "" then
    return {success = false,
            error = "transport error: " .. tostring(r and r.error or "no response")}
  end
  if r.status ~= 200 then
    local why = "HTTP " .. tostring(r.status)
    if r.status == 401 then
      why = "authentication failed — check api_token"
    elseif r.status == 422 then
      why = "upload rejected (validation) — see detail"
    end
    local detail = ""
    if r.json ~= nil and r.json.detail ~= nil then
      detail = " — " .. json.encode(r.json.detail):sub(1, 300)
    end
    return {success = false, error = why .. detail, http_status = r.status}
  end
  local j = r.json
  -- UploadedImage requires: ref, upload_id, width, height, expires_in_days.
  -- A bare ref string with no shape is accepted as a passthrough (the ref is
  -- what tools consume — upstream's minimal response shape is unpinned).
  local data
  if type(j) == "table" and (j.ref ~= nil or j.upload_id ~= nil) then
    data = {
      ref = j.ref,
      upload_id = j.upload_id,
      width = j.width,
      height = j.height,
      n_frames = j.n_frames,
      expires_in_days = j.expires_in_days
    }
  elseif type(j) == "string" then
    data = { ref = j }
  else
    return {success = false, error = "unexpected upload response"}
  end
  data.used_on = "pass this ref wherever a tool takes an image URL — upstream deletes uploads after 3 days"
  return {
    success = true,
    data = data,
    meta = {
      file = fine,
      mime = mime
    }
  }
end
