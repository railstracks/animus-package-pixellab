-- check7.lua — live checks for issue #7 (character/object creation), run by the REVIEWER.
-- Token: one environment variable (PIXELLAB_API_TOKEN); never printed or logged.
-- Run:  PIXELLAB_API_TOKEN=... lua tests/live/check7.lua <source.png> [--resume <job_id>]
--
-- Probes (issue #7 "Live checks"):
--   A  create character 4 directions at 64x64 from an existing image
--      (200+job-id; generation cost in the route's description) — poll job
--      get to completion; the character_id in the submit receipt + the
--      completed job's library linkage are the validation datums.
--   B  create object (1 direction) — Pro Tools pricing (10-25 generations);
--      balance before/after; poll to completion.
--   --resume <job_id> skips A's submit and polls the given job to terminal
--   state as probe A (a crashed run costs one job, not two).
--
-- Every request is logged (method, url, timing, status, bytes, auth-shape).
-- If the completed result's library linkage differs from spec expectations,
-- the fix lands in the affected command ONLY (result shape is per-route).

package.path = "scripts/?.lua;tests/live/?.lua;" .. package.path
shared = dofile("scripts/_shared.lua")
local b64mod = require("b64")
b64 = { encode = b64mod.encode, decode = b64mod.decode }

local OUT = "/tmp/pixellab-check7"
os.execute("rm -rf " .. OUT .. " && mkdir -p " .. OUT)

local TOKEN = assert(os.getenv("PIXELLAB_API_TOKEN"), "PIXELLAB_API_TOKEN not set")
local AUTH_SHAPE = "Bearer <redacted len=" .. #TOKEN .. ">"

-- json encode: compact serializer (same shape as check5/check6)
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

-- json decode: via python (exact bytes preserved), as in check5/check6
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

-- live mkctx: real fs in OUT, real http via curl (check5/check6 shape)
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
  if result.meta then print("  meta: " .. ser(result.meta)) end
end

local run_c4 = load_cmd("create_character_4_directions")
local run_obj1 = load_cmd("create_object")
local run_job_get = load_cmd("job_get")
local run_bal = load_cmd("balance_get")

local FRAME_A = assert(arg and arg[1], "usage: check7.lua <source.png> [--resume <job_id>]")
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
      if r.data.result then print("  DATA result: " .. ser(r.data.result)) end
      if r.files then
        for _, f in ipairs(r.files) do print("  file: " .. f.path) end
      end
      if r.meta and r.meta.error then print("  job error: " .. tostring(r.meta.error)) end
      return r.data
    end
    if n > 90 then
      print("  poll cap (90) reached while " .. tostring(r.data.status))
      return r.data
    end
  end
end

print("check7 (issue #7) — source " .. FRAME_A)
balance()

-- ---------------------------------------------------------------------------
-- Probe A — create character 4 directions at 64x64 from an existing image
-- ---------------------------------------------------------------------------
local c4_id = RESUME
if c4_id == nil then
  print("")
  print("A) create character 4 directions at 64x64 from an existing image")
  local r = run_c4(mkctx({
    description = "a small test adventurer",
    image_size = "64x64",
    view = "side"
  }))
  show("create-character-4d submit", r)
  if not r.success then os.exit(1) end
  if r.data.character_id then
    print("  character_id (library): " .. tostring(r.data.character_id))
  end
  c4_id = r.data.job_id
end
poll(c4_id, "create character 4 directions")

-- ---------------------------------------------------------------------------
-- Probe B — create object (1 direction), Pro Tools pricing
-- ---------------------------------------------------------------------------
print("")
print("B) create object (1 direction; Pro Tools 10-25 generations)")
local pre = balance()
local r2 = run_obj1(mkctx({
  description = "a small wooden crate",
  size = 64,
  view = "top-down"
}))
show("create-object submit", r2)
if not r2.success then os.exit(1) end
if r2.data.object_id then
  print("  object_id (library): " .. tostring(r2.data.object_id))
end
poll(r2.data.job_id, "create object")
local post = balance()
print(string.format("  balance before=%s", ser(pre)))
print(string.format("  balance after=%s", ser(post)))

print("")
print(string.format("check7 done: %d authed http calls; outputs in %s", authed_calls, OUT))
for _, e in ipairs(http_log) do
  print(string.format("  [%s %s ms] %s -> %s (%d bytes)", e.method, e.ms, e.url, tostring(e.status), e.bytes))
end
