-- check9: live-check harness for #9 (For #9) -- reviewer runs; token via
-- PIXELLAB_API_TOKEN env only, never printed/logged. Syntax-verified only.
-- usage: lua5.4 tests/live/check9.lua <source.png>
-- Free/unpriced: unzoom, remove background, one enhancer, vfx list.
-- Priced tiny: image to text (~0.09). Priced: normal map lite (0.1 gen).
-- Balance before/after records any difference; --only NAME runs one probe.
local b64 = dofile("tests/live/b64.lua")
local TOKEN = os.getenv("PIXELLAB_API_TOKEN")
if TOKEN == nil or TOKEN == "" then
  error("PIXELLAB_API_TOKEN env required (never printed)")
end
local src = arg and arg[1] or nil
if src == nil then error("usage: check9.lua <source.png> [--only NAME]") end
local only = nil
for i = 1, #arg do if arg[i] == "--only" then only = arg[i + 1] end end

local H = "curl -s -H 'Authorization: Bearer " .. TOKEN .. "'"
local JSON = "-H 'Content-Type: application/json'"

local function sh(c)
  local p = io.popen(c, "r")
  local out = p:read("*a") or ""
  p:close()
  return out
end

local function balance()
  return sh(H .. " https://api.pixellab.ai/v2/balance")
end

local function b64file(path, as_gif)
  local f = io.open(path, "rb")
  if not f then error("cannot read " .. path) end
  local raw = f:read("*a")
  f:close()
  return { type = "base64", base64 = b64.encode(raw), format = as_gif and "gif" or nil }
end

print("balance before: " .. balance())

local function run_probe(name, path, body, want_job)
  if only ~= nil and only ~= name then return nil end
  print("== " .. name .. " ==")
  local cfg = "curl -s -X POST " .. H .. " " .. JSON .. " --data '" ..
    sh("printf %s '" .. json.encode(body):gsub("'", "'\\''") .. "'") .. "' https://api.pixellab.ai/v2" .. path
  local resp = sh(cfg)
  print((resp):sub(1, 400))
  if want_job then
    local parsed = json.decode_safe(resp)
    if type(parsed) == "table" and parsed.background_job_id ~= nil then
      print(name .. " job: " .. parsed.background_job_id .. " (poll with job get)")
    end
  end
  return resp
end

local img = b64file(src)
run_probe("unzoom", "/unzoom", { image = img })
run_probe("remove-background", "/remove-background",
  { image = img, image_size = { width = 64, height = 64 } })
run_probe("image-to-text", "/image-to-text", { image = img })
run_probe("enhance-character-prompt", "/enhance-character-v3-prompt",
  { description = "a red apple sprite", image_size = { width = 64, height = 64 } })
run_probe("normal-map", "/normal-map", { image = img, mode = "lite" }, true)
print("vfx list: " .. sh(H .. " https://api.pixellab.ai/v2/vfx/effects?limit=5"):sub(1, 400))
print("balance after: " .. balance())
print("check9 done")
