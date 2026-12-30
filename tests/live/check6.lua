-- check6.lua — live checks for issue #6 (skeleton v3 + 8-rotations), run by the REVIEWER.
-- Token: one environment variable (PIXELLAB_API_TOKEN); never printed or logged.
-- Run:  PIXELLAB_API_TOKEN=... lua tests/live/check6.lua <first_frame.png> [--resume <job_id>]
--
-- Probes (issue #6 "Live checks"):
--   A  skeleton estimate custom on an existing image (200+job-id; 1 generation
--      per 8 frames started = 1 here) — poll job get to completion; print the
--      completed result shape verbatim: the FIRST live look at a DATA result
--      (rig/kind/frames under last_response) — the job-get files-vs-data
--      validation datum.
--   B  animate skeleton v3 at 64x64 with 3 frames (200+job-id; 2 generations:
--      3 frames = 2) — balance before/after; poll to completion; the completed
--      result should carry 3 images — frame-array job_files validation; with
--      write_motion_frames it also returns the drawn skeletons.
--   --resume <job_id> skips A's submit and polls the given job to terminal
--   state as probe A (a crashed run costs one job, not two).
--
-- Every request is logged with: method, url, timing, status, response bytes,
-- auth-shape (Bearer <redacted>). If a completed estimate's data shape differs
-- from spec expectations, the fix is a change to the job-get data branch ONLY.

package.path = "scripts/?.lua;tests/live/?.lua;" .. package.path
shared = dofile("scripts/_shared.lua")
local b64mod = require("b64")
b64 = { encode = b64mod.encode, decode = b64mod.decode }

local OUT = "/tmp/pixellab-check6"
os.execute("rm -rf " .. OUT .. " && mkdir -p " .. OUT)

local TOKEN = assert(os.getenv("PIXELLAB_API_TOKEN"), "PIXELLAB_API_TOKEN not set")
local AUTH_SHAPE = "Bearer <redacted len=" .. #TOKEN .. ">"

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

-- json decode: via python (exact bytes preserved), as in check5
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

-- live mkctx: real fs in OUT, real http via curl (check5's proven shape)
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
  if result.error then print("  error: " .. tostring(result.error)) end
  if result.data then print("  data: " .. ser(result.data)) end
  if result.files then
    for _, f in ipairs(result.files) do print("  file: " .. f.path) end
  end
  if result.meta then print("  meta: " .. ser(result.meta)) end
end

local run_estc = load_cmd("skeleton_estimate_custom")
local run_as3 = load_cmd("animate_skeleton_v3")
local run_job_get = load_cmd("job_get")
local run_bal = load_cmd("balance_get")

local FRAME_A = assert(arg and arg[1], "usage: check6.lua <first_frame.png> [--resume <job_id>]")
local RESUME = nil
for i = 2, #arg do
  if arg[i] == "--resume" then RESUME = arg[i + 1] end
end

local function balance()
  local r = run_bal(mkctx({}))
  assert(r.success, "balance get failed: " .. tostring(r.error))
  print(string.format("  balance: credits=%s subscription=%s",
    tostring(r.data.credits and r.data.credits.usd or r.data.credits),
    tostring(r.data.subscription and r.data.subscription.generations or "?")))
  return r.data
end

-- poll to terminal state; the harness polls by CALLING job get again
local function poll(id, label)
  print("  polling job " .. id .. " (" .. label .. ") — call again each turn, no sleeps")
  local n = 0
  while true do
    local r = run_job_get(mkctx({ job_id = id }))
    if not r.success then
      print("  poll failed: " .. tostring(r.error))
      return nil
    end
    n = n + 1
    if r.data.status == "completed" or r.data.status == "failed" then
      print("  terminal: " .. tostring(r.data.status) .. " after " .. n .. " polls")
      if r.data.result then
        print("  DATA result (verbatim): " .. ser(r.data.result))
      end
      if r.files then
        for _, f in ipairs(r.files) do print("  file: " .. f.path) end
      end
      if r.meta and r.meta.error then print("  job error: " .. tostring(r.meta.error)) end
      return r.data
    end
    if n > 60 then
      print("  poll cap (60) reached while " .. tostring(r.data.status))
      return r.data
    end
  end
end

print("check6 (issue #6) — first_frame " .. FRAME_A)
balance()

-- ---------------------------------------------------------------------------
-- Probe A — skeleton estimate custom (DATA result)
-- ---------------------------------------------------------------------------
local est_id = RESUME
if est_id == nil then
  print("")
  print("A) skeleton estimate custom (1 frame = 1 generation)")
  local r = run_estc(mkctx({
    images = FRAME_A,
    direction = "south",
    description = "test sprite for rig estimation",
  }))
  show("estimate-custom submit", r)
  if not r.success then os.exit(1) end
  est_id = r.data.job_id
end
local est = poll(est_id, "estimate custom")

-- ---------------------------------------------------------------------------
-- Probe B — animate skeleton v3, 3 frames at the frame's own size (2 generations)
-- ---------------------------------------------------------------------------
print("")
print("B) animate skeleton v3 (3 frames = 2 generations; write_motion_frames = 3)")
local pre = balance()
-- first_frame_keypoints: a crude standing humanoid, 18 joints on the 0-1 scale
local KPS = {
  "NOSE", "NECK", "RIGHT SHOULDER", "RIGHT ELBOW", "RIGHT ARM", "LEFT SHOULDER",
  "LEFT ELBOW", "LEFT ARM", "RIGHT HIP", "RIGHT KNEE", "RIGHT LEG", "LEFT HIP",
  "LEFT KNEE", "LEFT LEG", "RIGHT EYE", "LEFT EYE", "RIGHT EAR", "LEFT EAR"
}
local skeleton = {}
for i, label in ipairs(KPS) do
  skeleton[i] = { x = 0.5, y = 0.1 + (i - 1) * 0.045, label = label }
end
local r2 = run_as3(mkctx({
  first_frame = FRAME_A,
  first_frame_keypoints = json.encode(skeleton),
  description = "small test sprite",
  action = "walk",
  direction = "south",
  write_motion_frames = 3,
  seed = 0
}))
show("animate-skeleton-v3 submit", r2)
if not r2.success then os.exit(1) end
local as3 = poll(r2.data.job_id, "animate skeleton v3")
local post = balance()
print(string.format("  balance before=%s", ser(pre)))
print(string.format("  balance after=%s", ser(post)))

print("")
print(string.format("check6 done: %d authed http calls; outputs in %s", authed_calls, OUT))
for _, e in ipairs(http_log) do
  print(string.format("  [%s %s ms] %s %s -> %s (%d bytes)", e.method, e.ms, string.rep("", 0), e.url, tostring(e.status), e.bytes))
end
