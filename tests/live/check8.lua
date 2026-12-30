-- check8: live-check harness for #8 (For #8) -- reviewer runs; token via
-- PIXELLAB_API_TOKEN env only, never printed/logged. Syntax-verified only;
-- no implementer-side calls. Probe: one edit pixen (1 generation).
--
-- usage: lua5.4 tests/live/check8.lua <source.png> [--resume <job_id>]
--
-- A: edit pixen on an existing image (1 generation) -- poll to terminal
--    state, write the edited result, print the completed shape verbatim.
--    --resume polls an existing job instead of submitting a new one.
local function load_shared()
  dofile("scripts/_shared.lua")
end
load_shared()
local json = _G.json or {}
if json.encode == nil then
  error("json global required (run under the package harness)")
end
local TOKEN = os.getenv("PIXELLAB_API_TOKEN")
if TOKEN == nil or TOKEN == "" then
  error("PIXELLAB_API_TOKEN env required (never printed)")
end
local src = arg and arg[1] or nil
local resume = nil
for i = 1, #arg do
  if arg[i] == "--resume" then resume = arg[i + 1] end
end
if src == nil and resume == nil then
  error("usage: check8.lua <source.png> [--resume <job_id>]")
end

print("== check8: edit pixen live probe ==")

local function balance_get()
  local out = {}
  local cfg = "curl -s -H 'Authorization: Bearer " .. TOKEN .. "' https://api.pixellab.ai/v2/balance"
  local f = io.popen(cfg, "r")
  out = f:read("*a") or ""
  f:close()
  return out
end

print("A0 balance before: " .. balance_get())

local job_id = resume
if job_id == nil then
  local b64data = {}
  local f = io.open(src, "rb")
  local raw = f:read("*a")
  f:close()
  local b64 = dofile("tests/live/b64.lua")
  local enc = b64.encode(raw)
  local body = json.encode({
    image = { type = "base64", base64 = enc },
    description = "give the knight a red cape"
  })
  local cfg = "curl -s -X POST -H 'Authorization: Bearer " .. TOKEN ..
    "' -H 'Content-Type: application/json' --data '" .. body:gsub("'", "'\\''") ..
    "' https://api.pixellab.ai/v2/edit-image-pixen"
  local p = io.popen(cfg, "r")
  local resp = p:read("*a") or ""
  p:close()
  local parsed = json.decode_safe(resp)
  if type(parsed) ~= "table" or parsed.background_job_id == nil then
    error("submit failed, response: " .. resp:sub(1, 300))
  end
  job_id = parsed.background_job_id
  print("A1 submitted: job " .. job_id)
end

-- poll to terminal state
local status = nil
for i = 1, 60 do
  local cfg = "curl -s -H 'Authorization: Bearer " .. TOKEN ..
    "' https://api.pixellab.ai/v2/background-jobs/" .. job_id
  local p = io.popen(cfg, "r")
  local resp = p:read("*a") or ""
  p:close()
  local parsed = json.decode_safe(resp)
  status = type(parsed) == "table" and parsed.status or "?"
  print("poll " .. i .. ": " .. status)
  if status == "completed" or status == "failed" then
    LAST = resp
    break
  end
  -- sleep 5s without a sleep builtin: busy os.clock spin is wasteful; use popen sleep
  os.execute("sleep 5")
end
if status ~= "completed" then
  error("job did not complete: " .. tostring(status))
end
print("A2 completed response: " .. (LAST or ""):sub(1, 600))
print("A3 balance after: " .. balance_get())
print("check8 done")
