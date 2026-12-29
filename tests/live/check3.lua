-- check3.lua — live checks for issue #3 (job plumbing), run by the REVIEWER.
-- Token: one environment variable (PIXELLAB_API_TOKEN); never printed or logged.
-- Run:  PIXELLAB_API_TOKEN=... lua tests/live/check3.lua [64x64 source PNG]
--
-- Probes (issue #3 "Live checks"):
--   A  upload (FREE)     — one upload of a small PNG. Confirms the upload wire
--                          format (field/filename/mime/boundary) against the live
--                          API; the ctx.http.upload kernel lane itself is proven by
--                          calling the upload command on a kernel with #69 (the
--                          harness cannot exercise a kernel seam from the shell).
--   B  create-image-pro-flash 64x64 (202 job; provisional cost 5 generations) —
--                          balance get before/after; poll job get to completion;
--                          print the completed result shape verbatim (the
--                          shared.job_files validation datum).
--   C  animate-with-text-v3 64x64 (200 + background_job_id; spec states no cost)
--                          — balance get before/after; poll to completion; print
--                          the completed result shape.
--
-- Every request is logged with: method, url, timing, status, response bytes,
-- auth-shape (Bearer <redacted>). If a completed job's image shape differs from
-- spec expectations, the fix is a change to shared.job_files ONLY.

package.path = "scripts/?.lua;tests/live/?.lua;" .. package.path
shared = dofile("scripts/_shared.lua")
local b64mod = require("b64")
b64 = { encode = b64mod.encode, decode = b64mod.decode }

local OUT = "/tmp/pixellab-check3"
os.execute("rm -rf " .. OUT .. " && mkdir -p " .. OUT)

local TOKEN = assert(os.getenv("PIXELLAB_API_TOKEN"), "PIXELLAB_API_TOKEN not set")
local AUTH_SHAPE = "Bearer <redacted len=" .. #TOKEN .. ">"

local SUB = assert(arg and arg[1], "usage: check3.lua <source PNG, 64x64-256x256> [--resume <job_id>]")
-- RESUME mode: skip probe A + probe B submit; poll the given already-running
-- job to terminal state as probe B, then run probe C. (A crashed submit
-- costs a job — resume keeps the re-run free of a second charge.)
local RESUME = arg[2] == "--resume" and arg[3] or nil
local SRC = SUB

-- json encode: compact serializer (same shape as live_smoke)
local function is_array(t)
  local n = 0
  for k in pairs(t) do
    if type(k) ~= "number" then return false end
    n = n + 1
  end
  return n == #t
end
local function esc(s)
  return (s:gsub('["\\]', function(c) return "\\" .. c end))
end
local function ser(t)
  if type(t) == "table" then
    if is_array(t) then
      local p = {} for _, v in ipairs(t) do p[#p + 1] = ser(v) end
      return "[" .. table.concat(p, ",") .. "]"
    end
    local ks = {} for k in pairs(t) do ks[#ks + 1] = k end table.sort(ks)
    local p = {} for _, k in ipairs(ks) do p[#p + 1] = '"' .. tostring(k) .. '":' .. ser(t[k]) end
    return "{" .. table.concat(p, ",") .. "}"
  elseif type(t) == "string" then
    return '"' .. esc(t) .. '"'
  elseif type(t) == "boolean" then
    return tostring(t)
  else
    return string.format("%.17g", t)
  end
end

-- json decode: via python (exact bytes preserved)
local function pydecode(s)
  local f = io.open(OUT .. "/_resp.json", "wb")
  f:write(s)
  f:close()
  local h = io.popen("python3 tests/live/json2lua.py < " .. OUT .. "/_resp.json 2>/dev/null")
  local out = h:read("*a")
  h:close()
  if not out or out == "" then return nil end
  local chunk = load("return " .. out)
  if not chunk then return nil end
  return chunk()
end

json = { encode = ser, decode_safe = pydecode }

local http_log = {}
local authed_calls = 0

local function log_request(method, url, t0, status, nbytes)
  http_log[#http_log + 1] = {
    method = method, url = url, ms = math.floor((os.clock() - t0) * 1000),
    status = status, bytes = nbytes
  }
end

local function curl(method, url, headers, body_file)
  local t0 = os.clock()
  local hh = {}
  for k, v in pairs(headers or {}) do hh[#hh + 1] = string.format("-H '%s: %s'", k, v) end
  local cmd = string.format(
    "curl -sS --max-time 240 -X %s '%s' %s %s -o %s/_body.bin -w '%%{http_code}'",
    method, url, table.concat(hh, " "),
    body_file and ("--data-binary @" .. body_file) or "", OUT)
  local h = io.popen(cmd .. " 2>" .. OUT .. "/_curlerr", "r")
  local status = tonumber(h:read("*a"))
  h:close()
  local bodytxt = ""
  local bf = io.open(OUT .. "/_body.bin", "rb")
  if bf then bodytxt = bf:read("*a") bf:close() end
  log_request(method, url, t0, status, #bodytxt)
  return { status = status, body = bodytxt, json = (#bodytxt > 0 and pydecode(bodytxt)) or nil }
end

-- multipart upload via curl -F, matching the kernel lane's part composition
local function curl_multipart(url, headers, filepath, field, filename, mime)
  local t0 = os.clock()
  local hh = {}
  for k, v in pairs(headers or {}) do hh[#hh + 1] = string.format("-H '%s: %s'", k, v) end
  local cmd = string.format(
    "curl -sS --max-time 120 -X POST '%s' %s -F '%s=@%s;type=%s;filename=%s' -o %s/_body.bin -w '%%{http_code}'",
    url, table.concat(hh, " "), field, filepath, mime, filename, OUT)
  local h = io.popen(cmd .. " 2>" .. OUT .. "/_curlerr", "r")
  local status = tonumber(h:read("*a"))
  h:close()
  local bodytxt = ""
  local bf = io.open(OUT .. "/_body.bin", "rb")
  if bf then bodytxt = bf:read("*a") bf:close() end
  log_request("POST(multipart)", url, t0, status, #bodytxt)
  return { status = status, body = bodytxt, json = (#bodytxt > 0 and pydecode(bodytxt)) or nil }
end

-- live mkctx: real fs in OUT, real http via curl
local function mkctx(args)
  return {
    now = os.time() * 1000,
    package = {
      name = "pixellab",
      get_state = function(k)
        if k == "api_token" then return TOKEN end
        return nil
      end
    },
    args = args,
    http = {
      post = function(url, opts)
        authed_calls = authed_calls + 1
        local f = io.open(OUT .. "/_req.json", "wb")
        f:write(opts.body) f:close()
        return curl("POST", url, opts.headers, OUT .. "/_req.json")
      end,
      get = function(url, opts)
        authed_calls = authed_calls + 1
        return curl("GET", url, opts.headers, nil)
      end,
      delete = function(url, opts)
        authed_calls = authed_calls + 1
        return curl("DELETE", url, opts.headers, nil)
      end,
      upload = function(url, opts)
        authed_calls = authed_calls + 1
        -- the kernel lane, emulated: one file part (name/field/filename/mime)
        local p = opts.files[1]
        return curl_multipart(url, opts.headers, p.name, p.field or "file",
          p.filename or p.name, p.mime or "application/octet-stream")
      end
    },
    fs = {
      read = function(p)
        local f = io.open(p, "rb")
        if not f then return nil, "not found" end
        local d = f:read("*a") f:close()
        return d
      end,
      write = function(p, d)
        local f = io.open(OUT .. "/" .. p, "wb")
        if not f then return nil, "open failed" end
        f:write(d) f:close()
        return p
      end
    }
  }
end

local function load_cmd(name)
  local chunk = assert(loadfile("scripts/" .. name .. ".lua"))
  chunk()
  return run
end

local function show(label, result)
  print("=== " .. label .. " ===")
  print("  success: " .. tostring(result.success))
  if result.error then print("  error: " .. result.error) end
  if result.data then print("  data: " .. ser(result.data)) end
  if result.files then
    for _, f in ipairs(result.files) do print("  file: " .. f.path) end
  end
  if result.meta then print("  meta: " .. ser(result.meta)) end
end

-- ===========================================================================
-- Probe driver
-- ===========================================================================

local run_balance = load_cmd("balance_get")
local run_job_get = load_cmd("job_get")
local run_upload = load_cmd("upload")

local function balance()
  local r = run_balance(mkctx({}))
  assert(r.success, "balance get failed: " .. tostring(r.error))
  return r.data.credits.usd, r.data.subscription and r.data.subscription.generations or nil
end

print("PIXELLAB LIVE CHECKS — check3.lua (issue #3)")
print("auth shape: " .. AUTH_SHAPE)
print("")

-- ------------------------------------------------------------------ A: upload
if RESUME then
  print("--- Probe A: SKIPPED (resume — upload already landed in the crashed run) ---")
else
print("--- Probe A: upload (FREE) ---")
do
  local r = run_upload(mkctx({ image = SRC }))
  show("A upload", r)
  assert(r.success, "probe A failed: " .. tostring(r.error))
  print("  -> ref: " .. tostring(r.data.ref))
  print("  -> expires_in_days: " .. tostring(r.data.expires_in_days))
end
end
print("")

-- --------------------------------------------------------- B: 202 job (pro-flash)
print("--- Probe B: create-image-pro-flash 64x64 (202 job; provisional 5 generations) ---")
local usd0, gen0 = balance()
print(string.format("  balance before: usd=%s generations=%s", tostring(usd0), tostring(gen0)))

local job_id
if RESUME then
  job_id = RESUME
  print("  RESUME: submit skipped, polling already-running job " .. RESUME)
else
local pro_flash_body = {
  description = "a tiny red apple sprite, side view",
  image_size = { width = 64, height = 64 }
}
local submit_body = json.encode(pro_flash_body)
local f = io.open(OUT .. "/_proflash.json", "wb")
f:write(submit_body) f:close()
local t0 = os.clock()
local sub = curl("POST", shared.base_url({ get_state = function() return end }) .. "/v2/create-image-pro-flash",
  { ["Authorization"] = "Bearer " .. TOKEN, ["Content-Type"] = "application/json" },
  OUT .. "/_proflash.json")
print(string.format("  submit: status=%d ms=%d body=%s", sub.status,
  math.floor((os.clock() - t0) * 1000), sub.body and sub.body:sub(1, 400) or "<empty>"))
assert(sub.status == 202, "expected 202 job receipt, got " .. tostring(sub.status))
local job_id = sub.json and (sub.json.background_job_id or sub.json.id)
assert(job_id, "no job id in receipt: " .. ser(sub.json or {}))
print("  receipt id: " .. tostring(job_id) .. " status: " .. tostring(sub.json.status))
end

local outcome_b
for i = 1, 40 do
  os.execute("sleep 3")
  local r = run_job_get(mkctx({ job_id = job_id }))
  if not r.success then
    print("  poll error: " .. tostring(r.error))
    break
  end
  print(string.format("  poll %d: status=%s%s", i, r.data.status,
    r.data.last_response and (" queue=" .. tostring(r.data.last_response.queue_position or "-")) or ""))
  if r.data.status == "completed" or r.data.status == "failed" then
    outcome_b = r
    break
  end
end
assert(outcome_b, "job did not reach terminal state within 40 polls")
show("B job result", outcome_b)
local usd1, gen1 = balance()
print(string.format("  balance after: usd=%s generations=%s (delta usd=%s gen=%s)",
  tostring(usd1), tostring(gen1), tostring(usd1 and usd0 and (usd1 - usd0)), tostring(gen1 and gen0 and (gen0 - gen1))))
print("")

-- ----------------------------------------------- C: 200+job-id job (animate v3)
print("--- Probe C: animate-with-text-v3 64x64 (200 + background_job_id; spec states no cost) ---")
local usd2, gen2 = balance()
print(string.format("  balance before: usd=%s generations=%s", tostring(usd2), tostring(gen2)))
do
  local ff = io.open(SRC, "rb")
  local frame_bytes = ff:read("*a") ff:close()
  local v3body = {
    first_frame = { type = "base64", base64 = b64mod.encode(frame_bytes), format = "png" },
    action = "idle bounce"
  }
  local f2 = io.open(OUT .. "/_v3.json", "wb")
  f2:write(json.encode(v3body)) f2:close()
  local t1 = os.clock()
  local sub = curl("POST", shared.base_url({ get_state = function() return end }) .. "/v2/animate-with-text-v3",
    { ["Authorization"] = "Bearer " .. TOKEN, ["Content-Type"] = "application/json" },
    OUT .. "/_v3.json")
  print(string.format("  submit: status=%d ms=%d body=%s", sub.status,
    math.floor((os.clock() - t1) * 1000), sub.body and sub.body:sub(1, 400) or "<empty>"))
  local jid = sub.json and (sub.json.background_job_id or sub.json.id)
  assert(sub.status == 200 and jid, "expected 200 with background_job_id, got " .. tostring(sub.status))
  print("  receipt job id: " .. tostring(jid))
  local outcome_c
  for i = 1, 60 do
    os.execute("sleep 3")
    local r = run_job_get(mkctx({ job_id = jid }))
    if not r.success then
      print("  poll error: " .. tostring(r.error))
      break
    end
    print(string.format("  poll %d: status=%s", i, r.data.status))
    if r.data.status == "completed" or r.data.status == "failed" then
      outcome_c = r
      break
    end
  end
  assert(outcome_c, "v3 job did not reach terminal state within 60 polls")
  show("C job result", outcome_c)
end
local usd3, gen3 = balance()
print(string.format("  balance after: usd=%s generations=%s (delta usd=%s gen=%s)",
  tostring(usd3), tostring(gen3), tostring(usd3 and usd2 and (usd3 - usd2)), tostring(gen3 and gen2 and (gen2 - gen3))))
print("")

-- ------------------------------------------------------------------- log tail
print("--- request log ---")
for _, e in ipairs(http_log) do
  print(string.format("  %-16s %s  %dms  status=%s bytes=%d", e.method, e.url, e.ms,
    tostring(e.status), e.bytes))
end
print("")
print("check3: DONE — paste this transcript into PR #<n> description (amounts included; token never printed).")
