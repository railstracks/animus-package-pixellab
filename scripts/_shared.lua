-- pixellab / shared helpers (inlined at build time — the sandbox has no require)
--
-- PixelLab API: https://api.pixellab.ai/v2 (FastAPI; OpenAPI at /v2/openapi.json)
-- Auth: single Bearer token (state.api_token, secret).
--
-- Image flow: inputs are filespace paths read via ctx.fs.read + b64.encode;
-- outputs are base64 PNGs decoded and written via ctx.fs.write, returned as a
-- verified `files` array (relative paths — the kernel adds byte counts).

local shared = {}

-- ---------------------------------------------------------------------------
-- State / auth
-- ---------------------------------------------------------------------------

function shared.require_auth(pkg)
  local t = pkg.get_state("api_token")
  if t == nil or t == "" or t == "***" then
    return false
  end
  return true
end

function shared.headers(pkg)
  return {
    ["Authorization"] = "Bearer " .. tostring(pkg.get_state("api_token")),
    ["Content-Type"] = "application/json"
  }
end

-- Normalize a configured base URL. Paths carry their own /v2 segment, so a
-- base ending in a version doubles it (".../v2/v2/..."). Strip one trailing
-- version segment and any trailing slashes; everything else passes through.
function shared.normalize_base(u)
  u = string.gsub(tostring(u), "/+$", "")
  u = string.gsub(u, "/v%d+$", "")
  return u
end

function shared.base_url(pkg)
  local base = pkg.get_state("base_url")
  if base ~= nil and base ~= "" and base ~= "***" then
    return shared.normalize_base(base)
  end
  return "https://api.pixellab.ai"
end

-- ---------------------------------------------------------------------------
-- Argument coercion (typed params arrive typed; string params may be nil)
-- ---------------------------------------------------------------------------

function shared.num_arg(a, k)
  local v = a[k]
  if v == nil or v == "" then return nil end
  local n = tonumber(v)
  if n == nil then return nil, k .. " must be a number, got: " .. tostring(v) end
  return n
end

function shared.int_arg(a, k, default)
  local n, err = shared.num_arg(a, k)
  if err ~= nil then return nil, err end
  if n == nil then return default end
  if math.floor(n) ~= n then return nil, k .. " must be an integer" end
  return math.floor(n)
end

function shared.bool_arg(a, k)
  local v = a[k]
  if v == nil or v == "" or v == false or v == "false" then return false end
  return true
end

-- ---------------------------------------------------------------------------
-- Enums (verbatim from the OpenAPI spec — error messages list the set)
-- ---------------------------------------------------------------------------

shared.VIEWS = { "side", "low top-down", "high top-down" }
shared.DIRECTIONS = {
  "north", "north-east", "east", "south-east",
  "south", "south-west", "west", "north-west"
}
shared.OUTLINES = {
  "single color black outline", "single color outline",
  "selective outline", "lineless"
}
shared.SHADINGS = {
  "flat shading", "basic shading", "medium shading",
  "detailed shading", "highly detailed shading"
}
shared.DETAILS = { "low detail", "medium detail", "highly detailed" }
shared.BACKGROUND_REMOVAL_TASKS = { "remove_simple_background", "remove_complex_background" }

-- #5 animation routes: upstream's own view/direction enums differ per model
shared.VIEWS_PRO = { "none", "low top-down", "high top-down", "side" }
shared.DIRECTIONS_PRO = {
  "none", "south", "east", "west", "north",
  "south-east", "south-west", "north-east", "north-west"
}
shared.DIRECTIONS_PIXMINIMAX = {
  "south", "north", "east", "west",
  "south-east", "south-west", "north-east", "north-west"
}
shared.VIEWS_PIXMINIMAX = { "low top-down", "high top-down", "side" }
shared.VIEWS_ROT8PRO = { "low top-down", "high top-down", "side" }  -- generate-8-rotations-v2 view (no none)

-- #9 image utilities
shared.DITHERING = { "none", "2x2", "4x4", "8x8" }
shared.NORMAL_CONVENTIONS = { "opengl", "directx" }
shared.NORMAL_MODES = { "lite", "pro" }
shared.NORMAL_KINDS = { "character", "object", "topdown", "side", "iso", "ui" }
shared.ENHANCE_ENGINES = { "v3", "pixminimax", "skeleton-v3" }
shared.VIEWS_CHAR = { "low top-down", "high top-down", "side" }  -- enhance character prompt view (no none)
shared.VFX_ARTISTS = { "lite", "pro" }
-- #11 equipment: upstream item-create slots (14 values)
shared.EQUIP_SLOTS = { "head", "hair", "top", "bottoms", "shoes", "shoulders", "back", "arms", "hands", "waist", "tack", "saddle", "barding", "legwear" }
-- #8 editing routes
shared.EDIT_METHODS = { "text", "reference" }
shared.EDIT_METHODS_V2 = { "edit_with_text", "edit_with_reference" }
shared.OUTPUT_METHODS = { "New layer with changes", "Modify current layer, only changes", "Modify current layer" }

-- Read a comma-separated list of frame-image paths into the upstream
-- FrameImage shape (2-16 frames): { image = Base64Image, size = {w, h} }.
-- One size applies to all frames. Returns the array, or nil + error.
function shared.read_frames(ctx, csv, field, sw, sh, min_n, max_n)
  local imgs, err = shared.read_images(ctx, csv, field)
  if imgs == nil then
    return nil, field .. " required (2-16 filespace paths, comma-separated)"
  end
  if #imgs < (min_n or 2) or #imgs > (max_n or 16) then
    return nil, field .. " takes " .. (min_n or 2) .. "-" .. (max_n or 16) ..
           " frames, got " .. #imgs
  end
  local frames = {}
  for i, im in ipairs(imgs) do
    frames[#frames + 1] = { image = im, size = { width = sw, height = sh } }
  end
  return frames
end

local function member(set, v)
  for _, s in ipairs(set) do if s == v then return true end end
  return false
end

-- Returns nil when ok; an error string otherwise.
function shared.check_enum(v, set, field)
  if v == nil or v == "" then return nil end
  if member(set, v) then return nil end
  return field .. " must be one of: " .. table.concat(set, ", ")
end

-- ---------------------------------------------------------------------------
-- Size validation
-- ---------------------------------------------------------------------------

-- spec: {min, max, list?, min_area?, max_area?}
-- Returns nil when ok; an error string otherwise.
function shared.check_size(w, h, spec)
  if spec.list ~= nil then
    if not member(spec.list, w) or not member(spec.list, h) then
      local l = {}
      for _, v in ipairs(spec.list) do l[#l + 1] = tostring(v) end
      return "width/height must each be one of: " .. table.concat(l, "/")
    end
    return nil
  end
  local wmax = spec.wmax or spec.max
  local hmax = spec.hmax or spec.max
  if w < spec.min or h < spec.min or (wmax ~= nil and w > wmax) or (hmax ~= nil and h > hmax) then
    return "width and height must be " .. spec.min .. "-" ..
           tostring(wmax or "n") .. " wide / " .. spec.min .. "-" .. tostring(hmax or "n") .. " high"
  end
  local area = w * h
  if spec.min_area ~= nil and area < spec.min_area then
    return "area too small: " .. w .. "x" .. h .. " = " .. area ..
           " px² (minimum " .. spec.min_area .. " = 32x32)"
  end
  if spec.max_area ~= nil and area > spec.max_area then
    return "area too large: " .. w .. "x" .. h .. " = " .. area ..
           " px² (maximum " .. spec.max_area .. " = 200x200)"
  end
  if spec.step ~= nil and (w % spec.step ~= 0 or h % spec.step ~= 0) then
    return "width and height must each be divisible by " .. spec.step
  end
  if spec.square_below ~= nil and (w < spec.square_below or h < spec.square_below) then
    if w ~= h then
      return "width must equal height when either side is below " ..
             spec.square_below .. " (" .. w .. "x" .. h .. " given)"
    end
  end
  return nil
end

shared.SIZES = {
  pixflux = { min = 16, max = 400, min_area = 1024, max_area = 160000 },
  bitforge = { min = 16, max = 200, max_area = 40000 },
  inpaint = { min = 16, max = 200, max_area = 40000 },
  animate_text = { list = { 64 } },
  animate_skeleton = { list = { 16, 32, 64, 128, 256 } },
  rotate = { list = { 16, 32, 64, 128 } },
  estimate = { min = 16, max = 256 },
  -- #4 still-image routes
  pixen = { min = 16, max = 768, step = 4, square_below = 32, max_area = 262144 },   -- 512x512 area per spec
  gen_pro = { min = 16, wmax = 792, hmax = 688 },                                    -- aspect-ratio max per spec
  pixflux_background = { min = 16, max = 400 },                                      -- same canvas as pixflux
  image_to_pixelart_src = { min = 16, max = 2048 },                                  -- input decode canvas
  output_size = { min = 16, max = 512 },                                             -- OutputSize (output canvas)
  pro_flash = { min = 1 },                                                           -- ProFlashImageSize: positive, native contract checked upstream
  -- #5 animation routes
  anim_pro = { min = 32, max = 256 },                                                -- animate text pro frames + reference image
  anim_edit = { min = 16, max = 256 },                                               -- animation edit output frames
  anim_interp = { min = 16, max = 128 },                                             -- interpolation output frames (keyframes themselves unbounded upstream — cost quirk)
  anim_outfit = { min = 32, max = 256 },                                             -- transfer outfit output frames
  anim_frame_src = { min = 1, max = 256 },                                           -- frame/keyframe input images (FrameImageSize positive, ≤256 per route)
  anim_keyframe_src = { min = 1 },                                                   -- interpolation keyframe size: unbounded upstream (cost tiers 10/15/25 by keyframe size)
  -- #6 skeleton v3 + 8-rotations routes
  rotate8pro = { min = 32, max = 168 },                                              -- generate-8-rotations-v2 canvas (matches reference_to_8_rotations)
  rotate8ref = { min = 1, max = 168 },                                               -- its reference_image true size (reference max 168)
  rotate8concept = { min = 1, max = 1024 },                                          -- its concept_image true size (concept max 1024)
  -- #7 character/object creation routes
  char_v3 = { min = 32, max = 256 },                                                 -- create character (v3) V3OutputImageSize
  char_pro = { min = 32, max = 168 },                                                -- create character pro ProImageSize
  char_4dir = { min = 16, max = 128 },                                               -- 4-directions route-local ImageSize (oblique view max 128 per spec text)
  char_state = { min = 32, max = 256 },                                              -- character state override_frame_size FrameSize
  object1 = { min = 16, max = 256 },                                                 -- 1-direction object size (single square)
  object8 = { min = 24, max = 168 },                                                 -- 8-direction object size (below 24 angles indistinguishable, above 168 rejected)
  -- #9 image utilities
  removebg = { min = 1, max = 400 },                                                 -- remove-background image canvas
  resize = { min = 16, max = 200 },                                                  -- resize reference + target canvas
  canvas_set = { min = 8, max = 256, step = 4 },                                     -- character canvas width+height (each 8-256, %4, non-square allowed)
  object_canvas = { min = 8, max = 400, step = 4 },                                  -- object canvas width+height (each 8-400, %4, non-square allowed)
  -- #8 editing + inpainting routes
  edit_ref = { min = 16, max = 400 },                                                -- edit image reference canvas
  edit_canvas = { min = 16, max = 400 },                                             -- edit image target canvas (width/height)
  edit_pixen_tgt = { min = 16, max = 512, step = 4, min_area = 256, max_area = 65536 }, -- edit pixen target canvas (area 16x16..256x256, sides %4)
  edit_images_out = { min = 32, max = 512 },                                         -- edit images pro output canvas
  edit_ref_member = { min = 1, max = 512 },                                          -- edit images pro ReferenceImage member size
  inpaint_v3_img = { min = 32, max = 512 },                                          -- inpaint v3 images (schema min 1, description 32-512: stricter intersection)
}

-- animate skeleton v3: body a joint's missing depth is taken from.
shared.TEMPLATES = { "mannequin", "bear", "cat", "dog", "horse", "lion" }

-- #7 character/object creation routes
shared.TEMPLATES_EXTENDED = { "mannequin", "bear", "cat", "dog", "horse", "lion", "custom" } -- pro-flash template_id
shared.ANIM_MODES = { "skeleton-v3", "v3", "pixminimax", "pro" }                -- character animate mode
shared.TEMPLATE_ACTIONS = {                                                     -- website template clips
  "walking", "running", "full sprinting", "idle breathing",
  "punch", "high kick", "swoop kick", "two punch combo", "uppercut"
}
shared.ANIM_VIEWS = { "low top-down", "high top-down", "side", "oblique" }      -- 4-directions view (+oblique, max 128)
shared.OBJECT_VIEWS_1 = { "top-down", "sidescroller" }                          -- 1-direction object view
shared.PROPORTION_PRESETS = { "default", "chibi", "cartoon", "stylized",
  "realistic_male", "realistic_female", "heroic" }

-- ---------------------------------------------------------------------------
-- Image IO (filespace paths in/out; binary-safe via b64)
-- ---------------------------------------------------------------------------

-- Read one image file into the API's Base64Image table.
-- Returns image table, or nil + error.
function shared.read_image(ctx, path, field)
  if path == nil or path == "" then
    return nil, field .. " required (filespace path)"
  end
  local data, err = ctx.fs.read(tostring(path))
  if data == nil then
    return nil, field .. " could not be read (" .. tostring(path) .. "): " ..
           tostring(err or "not found")
  end
  return { type = "base64", base64 = b64.encode(data) }
end

-- Read a comma-separated list of image paths into an array of Base64Image.
-- Optional expected_n enforces an exact count (e.g. 3-frame windows).
function shared.read_images(ctx, csv, field, expected_n)
  if csv == nil or csv == "" then return nil end
  local paths = {}
  for p in string.gmatch(tostring(csv), "[^,]+") do
    local trimmed = p:gsub("^%s+", ""):gsub("%s+$", "")
    if trimmed ~= "" then paths[#paths + 1] = trimmed end
  end
  if #paths == 0 then return nil end
  if expected_n ~= nil and #paths ~= expected_n then
    return nil, field .. " must list exactly " .. expected_n ..
           " paths (comma-separated), got " .. #paths
  end
  local out = {}
  for i, p in ipairs(paths) do
    local img, err = shared.read_image(ctx, p, field .. "[" .. i .. "]")
    if img == nil then return nil, err end
    out[#out + 1] = img
  end
  return out
end

-- ---------------------------------------------------------------------------
-- Skeleton keypoints (JSON passthrough with shape validation)
-- ---------------------------------------------------------------------------

-- skeleton_keypoints: array of frames (animate skeleton: EXACTLY 3 — the
-- model is a 3-frame window; bitforge: any count); each frame is an array of
-- points {x, y, label, z_index?} (labels per 'skeleton estimate' output).
function shared.parse_keypoints(s, expected_n)
  if s == nil or s == "" then
    return nil, "skeleton_keypoints required (JSON array of frames, as returned by 'skeleton estimate')"
  end
  local ok, kp = pcall(json.decode_safe, tostring(s))
  if not ok or kp == nil then
    return nil, "skeleton_keypoints is not valid JSON"
  end
  if type(kp) ~= "table" then
    return nil, "skeleton_keypoints must be an array of frames, got " .. type(kp)
  end
  if expected_n ~= nil and #kp ~= expected_n then
    return nil, "skeleton_keypoints must be an array of EXACTLY " .. expected_n ..
                " frames (the model is a 3-frame window), got " .. #kp
  end
  for i, frame in ipairs(kp) do
    if type(frame) ~= "table" then
      return nil, "skeleton_keypoints frame " .. i .. " is not an array of points"
    end
    for j, pt in ipairs(frame) do
      local ok_pt, perr = shared.check_keypoint(pt,
        "skeleton_keypoints frame " .. i .. " point " .. j)
      if ok_pt == nil then return nil, perr end
    end
  end
  return kp
end

-- Validate one keypoint {x, y, label, z_index?, depth?}. Returns true when
-- valid, or nil + error. The one point validator, shared by the frame-array
-- parser (parse_keypoints) and the single-skeleton parser below.
function shared.check_keypoint(pt, where)
  if type(pt) ~= "table" or pt.x == nil or pt.y == nil or pt.label == nil then
    return nil, where .. " needs x, y and label"
  end
  -- PixelLab quirk (live test, Sept 26): their own estimate-skeleton returns
  -- fractional z_index (-3.5, -0.5) while animate-with-skeleton validates it
  -- as a strict integer. Rounding preserves z-order semantics, so coerce.
  if pt.z_index ~= nil and pt.z_index ~= math.floor(pt.z_index) then
    pt.z_index = math.floor(pt.z_index + 0.5)
  end
  return true
end

-- ONE skeleton (array of points), not a frame array: 'animate skeleton v3'
-- first_frame_keypoints and a 'skeleton estimate custom' reference's
-- keypoints. Same point rules as parse_keypoints.
function shared.parse_keypoints_one(s, field)
  field = field or "keypoints"
  if s == nil or s == "" then
    return nil, field .. " required (JSON array of points: x, y, label)"
  end
  local ok, kp = pcall(json.decode_safe, tostring(s))
  if not ok or kp == nil then
    return nil, field .. " is not valid JSON"
  end
  if type(kp) ~= "table" or kp.x ~= nil or kp.label ~= nil then
    return nil, field .. " must be a JSON array of points, got " .. type(kp)
  end
  if #kp == 0 then
    return nil, field .. " must carry at least one point"
  end
  for j, pt in ipairs(kp) do
    local ok_pt, perr = shared.check_keypoint(pt, field .. " point " .. j)
    if ok_pt == nil then return nil, perr end
  end
  return kp
end

-- parse_rig: JSON array of RigJoint {name, parent, side, estimate?} for
-- 'skeleton estimate custom' + 'animate skeleton v3'. Spec rules: 2 to 64
-- joints, parents listed before their children, exactly one root. JSON null
-- decodes to a non-string (sentinel or absent) depending on the host json
-- module, so ANY non-string parent is read as a root and normalized to nil
-- (likewise a non-string estimate) before the body is re-encoded.
function shared.parse_rig(s, field)
  field = field or "rig"
  if s == nil or s == "" then
    return nil, field .. " required (JSON array of joints: name, parent, side)"
  end
  local ok, rig = pcall(json.decode_safe, tostring(s))
  if not ok or rig == nil then
    return nil, field .. " is not valid JSON"
  end
  if type(rig) ~= "table" or rig.name ~= nil then
    return nil, field .. " must be a JSON array of joints, got " .. type(rig)
  end
  local n = #rig
  if n < 2 or n > 64 then
    return nil, field .. " must hold 2-64 joints, got " .. n
  end
  local names, roots = {}, 0
  for i, jn in ipairs(rig) do
    if type(jn) ~= "table" or jn.name == nil or jn.side == nil then
      return nil, field .. " joint " .. i .. " needs name and side"
    end
    if jn.side ~= "near" and jn.side ~= "mid" and jn.side ~= "far" then
      return nil, field .. " joint " .. i .. " side must be near/mid/far"
    end
    if type(jn.name) ~= "string" or #jn.name < 1 or #jn.name > 40 then
      return nil, field .. " joint " .. i .. " name must be 1-40 characters"
    end
    if names[jn.name] then
      return nil, field .. " joint " .. i .. " name must be unique in the rig: '" ..
             tostring(jn.name) .. "'"
    end
    names[jn.name] = true
    if type(jn.parent) ~= "string" then
      roots = roots + 1
      jn.parent = nil          -- normalize null/sentinel parents to a clean root
    else
      if not names[jn.parent] then
        return nil, field .. " joint " .. i .. " parent '" .. jn.parent ..
               "' must be listed before its children"
      end
    end
    if jn.estimate ~= nil and type(jn.estimate) ~= "string" then
      jn.estimate = nil        -- normalize null/sentinel estimates
    end
  end
  if roots ~= 1 then
    return nil, field .. " must have exactly one root joint (parent = null), got " ..
           roots
  end
  return rig
end

-- parse_direction_images: JSON object {direction = filespace path} for
-- 'rotate 8' — sprites already drawn for other directions (not
-- first_frame_direction). Paths are read from the filespace into API image
-- objects; already-API-shaped tables pass through. Returns the API-shaped
-- table, or nil + error.
function shared.parse_direction_images(ctx, s, field)
  field = field or "direction_images"
  if s == nil or s == "" then
    return nil, field .. " required (JSON object: direction = filespace path)"
  end
  local ok, tbl = pcall(json.decode_safe, tostring(s))
  if not ok or tbl == nil or type(tbl) ~= "table" then
    return nil, field .. " is not valid JSON"
  end
  local out, n = {}, 0
  for k, v in pairs(tbl) do
    n = n + 1
    local name = tostring(k)
    local is_dir = false
    for _, d in ipairs(shared.DIRECTIONS) do
      if d == name then is_dir = true break end
    end
    if not is_dir then
      return nil, field .. "." .. name ..
             " is not a direction (the eight compass points)"
    end
    if type(v) == "string" then
      local img, err = shared.read_image(ctx, v, field .. "." .. name)
      if img == nil then return nil, err end
      out[k] = img
    elseif type(v) == "table" and v.base64 ~= nil then
      out[k] = v
    else
      return nil, field .. "." .. name ..
             " must be a filespace path or an API image object"
    end
  end
  if n == 0 then
    return nil, field .. " must carry at least one direction"
  end
  return out
end

-- ---------------------------------------------------------------------------
-- Output files (FLAT filespace: the kernel accepts slugs only — alnum,
-- '.', '_', '-' — no slashes, no subdirectories)
-- ---------------------------------------------------------------------------

-- Sanitize an agent-provided filename: strip any directory components and
-- characters outside [A-Za-z0-9._-]; force the extension `ext` (default png,
-- so existing image commands keep their behavior). Binary exports (zip, gif,
-- aseprite) pass their own extension.
function shared.sanitize_filename(name, ext)
  local e = tostring(ext or "png")
  local pe = e:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%1")  -- literal-safe pattern
  name = tostring(name or "")
  name = name:gsub("\\", "/")
  name = name:match("[^/]*$") or ""        -- last path component only
  name = name:gsub("[^%w%.%-_]", "_")     -- safe charset (matches kernel slug rule)
  name = name:gsub("^%.+", "")            -- no leading dots
  if name:match("^%.*" .. pe .. "$") then name = "" end  -- extension-only input has no stem
  if name == "" then name = "out." .. e end
  if not name:match("%." .. pe .. "$") then name = name .. "." .. e end
  return name
end

-- Resolve the output base path for a command run (flat name).
-- filename given  -> <sanitized filename> (explicit overwrite is fine)
-- filename absent -> <prefix>-<utcstamp>_s<seed><suffix>.<ext> (never collides; ext default png)
function shared.out_base(ctx, prefix, filename, seed, suffix, ext)
  local e = tostring(ext or "png")
  if filename ~= nil and filename ~= "" then
    return shared.sanitize_filename(filename, e)
  end
  -- Kernel os.date is hostile territory (field-tested Sept 26): only two
  -- exact formats allowed, others silently rewritten, the time arg ignored,
  -- and the '!' UTC prefix passes through strftime as a LITERAL '!'. Stock
  -- lua5.4 differs in all of these. So: format, then slug-normalize the
  -- result — whatever os.date returns, the filename stays legal.
  local stamp = os.date("!%Y-%m-%dT%H:%M:%SZ", math.floor(ctx.now / 1000)):gsub("[^%w%.%-]", "")
  return prefix .. "-" .. stamp .. "_s" .. tostring(seed or 0) .. (suffix or "") .. "." .. e
end

-- Write response images (single Base64Image or array) with flat base names.
-- Returns files array {{path=...}, ...} or nil + error.
function shared.write_images(ctx, imgs, base)
  if imgs == nil then return nil, "no image in response" end
  if imgs.base64 ~= nil then imgs = { imgs } end
  local files = {}
  for i, img in ipairs(imgs) do
    if img == nil or img.base64 == nil then
      return nil, "response image " .. i .. " has no base64 payload"
    end
    local data = b64.decode(img.base64)
    if data == nil then
      return nil, "response image " .. i .. " is not valid base64"
    end
    local path
    if #imgs == 1 then
      path = base
    else
      path = base:gsub("%.png$", string.format("_f%d.png", i))
    end
    local ok, err = ctx.fs.write(path, data)
    if ok == nil or ok == false then
      return nil, "could not write " .. path .. ": " .. tostring(err)
    end
    files[#files + 1] = { path = path }
  end
  return files
end

-- ---------------------------------------------------------------------------
-- ---------------------------------------------------------------------------
-- Async jobs (#3): receipts, job ids, submit results, poll outputs
-- ---------------------------------------------------------------------------
--
-- Two submit shapes upstream (per the pinned spec):
--   202            body = receipt (BackgroundJobResponse: usage / id / status /
--                  created_at / last_response)
--   200 + job id   v3-style: background_job_id (string) or background_job_ids
--                  (array, or object keyed by direction)
-- A 200 with a result payload stays a plain result: receipt detection must
-- never swallow one. These keys mark a result payload (any future command
-- whose result rides a different key extends this table — here, not locally).

shared.result_keys = {
  image = true, images = true, keypoints = true, frames = true,
  file = true, audio = true
}

-- true when a transport result is a SUBMIT RECEIPT: a `202`, or a `200` whose
-- body carries a job id and no result payload. The one place that decides.
-- `r` is a shared.get/post/interpret-shaped result ({status, json}).
function shared.receipt_status(r)
  if r == nil or r.status == nil then return false end
  if r.status == 202 then return true end
  if r.status ~= 200 then return false end
  local j = r.json
  if type(j) ~= "table" then return false end
  if shared.job_ids(j) == nil then return false end
  for k in pairs(shared.result_keys) do
    if j[k] ~= nil then return false end   -- a result payload rode along
  end
  return true
end

-- Collect submission job ids from a response body. Returns
-- { ids = {...}, directions = {name = id, ...} } when the body carries job
-- ids, else nil (+ an error string when a job-ids field is present but
-- carried no usable id). Accepts `background_job_id` (string), plain
-- `job_id` (string), or `background_job_ids` — an array, or an object keyed
-- by direction, whose direction names are kept.
function shared.job_ids(j)
  if type(j) ~= "table" then return nil end
  local out = { ids = {}, directions = {} }
  local found = false
  local v = j.background_job_id
  if type(v) == "string" and v ~= "" then
    out.ids[#out.ids + 1] = v
    found = true
  end
  v = j.job_id
  if type(v) == "string" and v ~= "" then
    out.ids[#out.ids + 1] = v
    found = true
  end
  v = j.background_job_ids
  if type(v) == "table" then
    found = true
    if v[1] ~= nil or next(v) == nil then
      -- array shape (an empty table counts as array: unusable either way)
      for _, id in ipairs(v) do
        if type(id) == "string" and id ~= "" then
          out.ids[#out.ids + 1] = id
        end
      end
      -- parallel directions array (animate-character routes: one job per
      -- direction, names ride alongside in `directions`) -> pair by position
      if type(j.directions) == "table" and j.directions[1] ~= nil
         and #j.directions == #out.ids then
        for i, id in ipairs(out.ids) do
          out.directions[tostring(j.directions[i])] = id
        end
      end
    else
      -- object keyed by direction ("south" = "<id>")
      local names = {}
      for name in pairs(v) do names[#names + 1] = tostring(name) end
      table.sort(names)
      for _, name in ipairs(names) do
        local id = v[name]
        if type(id) == "string" and id ~= "" then
          out.ids[#out.ids + 1] = id
          out.directions[name] = id
        end
      end
    end
  end
  if not found then return nil end
  if #out.ids == 0 then
    return nil, "background_job_ids present but carried no usable job id"
  end
  return out
end

-- The standard submit result for a receipt body (status "submitted"): fixed
-- data shape, every scalar field the receipt carried (not its own live
-- status — the poll shows it), plus the command's own meta (usage of the
-- receipt's usage block). Returns the standard success result, or the
-- standard failure when no job id is present.
function shared.receipt(j, meta)
  j = j or {}
  local ids, jerr = shared.job_ids(j)
  if ids == nil then
    return { success = false, error = jerr or "no job id in submission receipt" }
  end
  local first = ids.ids[1]
  local data = {
    status = "submitted",
    job_id = first,
    poll_with = "job get " .. tostring(first)
  }
  if #ids.ids > 1 then
    local names = {}
    if next(ids.directions) ~= nil then
      for name, id in pairs(ids.directions) do
        names[#names + 1] = name .. "=" .. id
      end
    else
      for _, id in ipairs(ids.ids) do names[#names + 1] = id end
    end
    table.sort(names)
    data.job_ids = names
    if next(ids.directions) ~= nil then
      data.directions = ids.directions
    end
  end
  for k, v in pairs(j) do
    if k ~= "background_job_id" and k ~= "background_job_ids"
       and k ~= "usage" and k ~= "status" and type(v) ~= "table" then
      data[k] = v
    end
  end
  return { success = true, data = data, meta = meta }
end

-- Where images sit in a COMPLETED job's result. Called only for
-- status == "completed" with the job's last_response. Upstream does not pin
-- this shape in the spec; generation results are expected under
-- last_response.image / last_response.images (single Base64Image or array).
-- If the live shape differs, the fix lands HERE and only here. Returns a
-- `files` array (shared.write_images), or nil when the result has no images.
function shared.job_files(ctx, result, prefix)
  if type(result) ~= "table" then return nil end
  local imgs = result.image or result.images
  if imgs == nil then return nil end
  return shared.write_images(ctx, imgs,
    shared.out_base(ctx, prefix or "job", nil, nil, nil))
end

-- URL-encode one component (RFC 3986 unreserved set stays verbatim).
function shared.encode_query_value(s)
  return (tostring(s):gsub("[^%w%-_%.~]", function(c)
    return string.format("%%%02X", string.byte(c))
  end))
end

-- Append a URL-encoded, key-sorted query string to a path. Later issues use
-- it for GET filters; deterministic output keeps replay digests stable.
function shared.with_query(path, params)
  if params == nil or next(params) == nil then return path end
  local keys = {}
  for k in pairs(params) do keys[#keys + 1] = tostring(k) end
  table.sort(keys)
  local parts = {}
  for _, k in ipairs(keys) do
    parts[#parts + 1] = shared.encode_query_value(k) .. "=" ..
                        shared.encode_query_value(params[k])
  end
  return path .. "?" .. table.concat(parts, "&")
end

-- Write a byte response (zip, gif, aseprite, audio) to the filespace under
-- the flat name `name`. Returns a `files` element ({path = ...}) or
-- nil + error.
function shared.write_binary(ctx, data, name)
  if data == nil or data == "" then return nil, "no data in response" end
  name = tostring(name or "")
  name = name:gsub("\\", "/")
  name = name:match("[^/]*$") or ""
  name = name:gsub("[^%w%.%-_]", "_")
  name = name:gsub("^%.+", "")
  if name == "" then name = "out.bin" end
  local ok, err = ctx.fs.write(name, data)
  if ok == nil or ok == false then
    return nil, "could not write " .. name .. ": " .. tostring(err)
  end
  return { path = name }
end

-- ---------------------------------------------------------------------------
-- HTTP + error mapping
-- ---------------------------------------------------------------------------

-- POST <base>/v2<path> with a JSON body. Returns {ok=true, json=...} or
-- {ok=false, error=...} with status-mapped, action-friendly messages.
-- Per-call timeout (kernel #118/#119 path: opts.timeout_s, clamped 1-300s server-side).
-- Generation/animation routinely runs 20-90s+ on 200x200 assets; the kernel default
-- is 30s when unset. Read the operator-tunable state field, fall back to 240.
function shared.slow_timeout_s(pkg)
  local v = tonumber(pkg.get_state("timeout_s"))
  if v == nil or v < 1 then return 240 end
  if v > 300 then return 300 end  -- kernel clamp ceiling
  return math.floor(v)
end

function shared.post(ctx, pkg, path, body, timeout_s)
  local opts = {
    headers = shared.headers(pkg),
    body = json.encode(body)
  }
  if timeout_s then opts.timeout_s = timeout_s end
  local r = ctx.http.post(shared.base_url(pkg) .. "/v2" .. path, opts)
  return shared.interpret(r, path)
end

function shared.get(ctx, pkg, path, timeout_s)
  local opts = {
    headers = shared.headers(pkg)
  }
  if timeout_s then opts.timeout_s = timeout_s end
  local r = ctx.http.get(shared.base_url(pkg) .. "/v2" .. path, opts)
  return shared.interpret(r, path)
end

-- DELETE <base>/v2<path>, same contract as shared.get (the script bridge
-- exposes get/post/put/delete/upload — no patch; see AUTHORING.md §6).
function shared.delete(ctx, pkg, path, timeout_s)
  local opts = {
    headers = shared.headers(pkg)
  }
  if timeout_s then opts.timeout_s = timeout_s end
  local r = ctx.http.delete(shared.base_url(pkg) .. "/v2" .. path, opts)
  return shared.interpret(r, path)
end

function shared.interpret(r, path)
  if r == nil then return { ok = false, error = "no response from transport" } end
  if r.error ~= nil and r.error ~= "" then
    return { ok = false, error = "transport error: " .. tostring(r.error), http_status = r.status }
  end
  if shared.receipt_status(r) then
    -- a submit receipt, not a result and not an error (202, or a 200 whose
    -- body carries a job id and no result payload)
    return { ok = true, receipt = true, json = r.json, body = r.body, http_status = r.status }
  end
  if r.status == 200 then
    return { ok = true, json = r.json, body = r.body }
  end
  -- Error mapping (spec: 401/402/422/429/529; job surfaces: 400/404/409)
  local why
  if r.status == 401 then
    why = "authentication failed — check api_token (https://pixellab.ai/account)"
  elseif r.status == 402 then
    why = "insufficient balance — check with 'balance get' and top up at pixellab.ai"
  elseif r.status == 422 then
    why = "request rejected by the API (validation) — see detail"
  elseif r.status == 429 then
    why = "rate limited — wait and retry"
  elseif r.status == 400 then
    why = "cancel not possible — job already completed or failed; 'job get' shows the terminal state"
    local tail = path ~= nil and (path:match("^([^?]+)") or path):match("[^/]+$") or ""
    if tail == "zip" or tail == "spritesheet" or tail == "gif" or tail == "aseprite" then
      why = "export refused — the asset is not completed yet, or a bad parameter combination"
    end
  elseif r.status == 404 then
    why = "not found — wrong id, or the job was cleaned up after completion"
  elseif r.status == 409 then
    why = "job completed while the cancel was being applied — 'job get' shows the result"
    local tail2 = path ~= nil and (path:match("^([^?]+)") or path):match("[^/]+$") or ""
    if tail2 == "zip" or tail2 == "spritesheet" or tail2 == "gif" or tail2 == "aseprite" then
      why = "outfit export refused — nothing worn yet, or the item is not on this asset ('character get' shows equipment)"
    end
  elseif r.status == 423 then
    why = "asset still being generated — export once the job finishes ('job get' shows progress)"

  elseif r.status == 529 then
    why = "PixelLab service overloaded — retry shortly"
  else
    why = "HTTP " .. tostring(r.status)
  end
  local detail = ""
  if r.json ~= nil and type(r.json) == "table" then
    local d = r.json.detail
    if d ~= nil then detail = " — " .. json.encode(d):sub(1, 300) end
  elseif r.body ~= nil and r.body ~= "" then
    detail = " — " .. tostring(r.body):sub(1, 300)
  end
  return { ok = false, error = why .. detail, http_status = r.status, json = r.json }
end

-- Usage block every response carries — surface cost in meta.
function shared.usage_meta(j)
  if j == nil or j.usage == nil then return nil end
  local u = { type = j.usage.type }
  if j.usage.usd ~= nil then u.usd = j.usage.usd end
  if j.usage.generations ~= nil then u.generations = j.usage.generations end
  return u
end

-- Parse a string-typed size parameter ("64x64", "96x64"; case-insensitive x,
-- whitespace tolerated) into two validated integers against a SIZES spec.
-- Integer-typed parameters still arrive as numbers (typed args take
-- precedence); this covers the string form so one schema serves both.
-- Returns w, h or nil + error.
function shared.parse_size(a, field, spec)
  local v = a[field]
  if v == nil or v == "" then return nil end
  if type(v) == "table" then
    local w = tonumber(v.width)
    local h = tonumber(v.height)
    if w == nil or h == nil then
      return nil, field .. " must carry integer width and height (or a \"WxH\" string)"
    end
    local err = shared.check_size(w, h, spec)
    if err then return nil, field .. ": " .. err end
    return w, h
  end
  local s = tostring(v):lower():gsub("%s+", "")
  local wstr, hstr = s:match("^(%d+)x(%d+)$")
  if wstr == nil then
    return nil, field .. " must be \"WxH\" (e.g. \"64x64\") or an object with width/height"
  end
  local w, h = tonumber(wstr), tonumber(hstr)
  local err = shared.check_size(w, h, spec)
  if err then return nil, field .. ": " .. err end
  return w, h
end

-- Validate a parsed TargetPalette table (see parse_size for how it arrives):
-- colors 2-256 hex '#rrggbb'; optional name (string, <=100 chars); optional
-- max_colors 2-64; optional smart (beta boolean, single images only — the
-- caller's description carries the single-image caveat). Returns the table
-- ready to embed in a request body, or nil + error.
function shared.check_palette(t)
  if type(t) ~= "table" then
    return nil, "target_palette must be a JSON object string (shape: {\"colors\": [\"#1a2b3c\", ...], \"name\": optional, \"max_colors\": optional, \"smart\": optional})"
  end
  if t.colors ~= nil then
    if type(t.colors) ~= "table" or #t.colors < 2 or #t.colors > 256 then
      return nil, "target_palette.colors must list 2-256 hex colours"
    end
    for i, c in ipairs(t.colors) do
      if type(c) ~= "string" or c:match("^#[0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F]$") == nil then
        return nil, "target_palette.colors[" .. i .. "] must be a hex colour like '#1a2b3c'"
      end
    end
  end
  if t.name ~= nil then
    if type(t.name) ~= "string" or #t.name < 1 or #t.name > 100 then
      return nil, "target_palette.name must be a string of 1-100 characters"
    end
  end
  if t.max_colors ~= nil then
    local mc = tonumber(t.max_colors)
    if mc == nil or math.floor(mc) ~= mc or mc < 2 or mc > 64 then
      return nil, "target_palette.max_colors must be an integer 2-64"
    end
    t.max_colors = mc
  end
  if t.smart ~= nil and type(t.smart) ~= "boolean" then
    return nil, "target_palette.smart must be a boolean (beta: single images only)"
  end
  if t.colors == nil and t.max_colors == nil then
    return nil, "target_palette needs colors (2-256 hex colours) and/or max_colors (2-64)"
  end
  return t
end

-- ---------------------------------------------------------------------------
-- #7 character/object creation helpers
-- ---------------------------------------------------------------------------

-- Generalized direction-keyed image map (create character's
-- direction_images, 4-directions' directions): JSON object
-- {direction = filespace path} read into API images; already-API-shaped
-- tables pass through. `allowed` limits the keys (4-directions may only
-- carry east/north/west when n_directions = 4 and first_frame_direction is
-- south... upstream's rule; callers pass the set they can accept).
-- Returns the API-shaped table, or nil + error.
function shared.parse_direction_map(ctx, s, field, allowed)
  field = field or "direction_images"
  if s == nil or s == "" then
    return nil, field .. " required (JSON object: direction = filespace path)"
  end
  local ok, tbl = pcall(json.decode_safe, tostring(s))
  if not ok or tbl == nil or type(tbl) ~= "table" then
    return nil, field .. " is not valid JSON"
  end
  local out, n = {}, 0
  for k, v in pairs(tbl) do
    n = n + 1
    local name = tostring(k)
    local is_dir = false
    for _, d in ipairs(shared.DIRECTIONS) do
      if d == name then is_dir = true break end
    end
    if not is_dir then
      return nil, field .. "." .. name ..
             " is not a direction (the eight compass points)"
    end
    if allowed ~= nil and not allowed[name] then
      return nil, field .. "." .. name .. " is not allowed here"
    end
    if type(v) == "string" then
      local img, err = shared.read_image(ctx, v, field .. "." .. name)
      if img == nil then return nil, err end
      out[k] = img
    elseif type(v) == "table" and v.base64 ~= nil then
      out[k] = v
    else
      return nil, field .. "." .. name ..
             " must be a filespace path or an API image object"
    end
  end
  if n == 0 then
    return nil, field .. " must carry at least one direction"
  end
  return out
end

-- CSV of direction names -> array (character animate's `directions`).
-- Returns the array, or nil + error.
function shared.parse_direction_list(s, field)
  field = field or "directions"
  if s == nil or s == "" then
    return nil, field .. " required (comma-separated direction names)"
  end
  local out = {}
  for p in string.gmatch(tostring(s), "[^,]+") do
    local trimmed = p:gsub("^%s+", ""):gsub("%s+$", "")
    if trimmed ~= "" then
      local ok_d = false
      for _, d in ipairs(shared.DIRECTIONS) do
        if d == trimmed then ok_d = true break end
      end
      if not ok_d then
        return nil, field .. "." .. trimmed .. " is not a direction (the eight compass points)"
      end
      out[#out + 1] = trimmed
    end
  end
  if #out == 0 then
    return nil, field .. " must list at least one direction"
  end
  return out
end

-- character animate's direction_prompts: JSON object {direction = prompt}.
-- Values stay strings (upstream prompts, not images). Returns the table,
-- or nil + error.
function shared.parse_direction_prompts(s, field)
  field = field or "direction_prompts"
  if s == nil or s == "" then
    return nil, field .. " required (JSON object: direction = prompt)"
  end
  local ok, tbl = pcall(json.decode_safe, tostring(s))
  if not ok or tbl == nil or type(tbl) ~= "table" then
    return nil, field .. " is not valid JSON"
  end
  local out, n = {}, 0
  for k, v in pairs(tbl) do
    n = n + 1
    local name = tostring(k)
    local ok_d = false
    for _, d in ipairs(shared.DIRECTIONS) do
      if d == name then ok_d = true break end
    end
    if not ok_d then
      return nil, field .. "." .. name .. " is not a direction (the eight compass points)"
    end
    if type(v) ~= "string" or v == "" then
      return nil, field .. "." .. name .. " must be a non-empty prompt string"
    end
    out[name] = v
  end
  if n == 0 then
    return nil, field .. " must carry at least one direction"
  end
  return out
end

-- The one animate-character body builder: 'character animate'
-- (/animate-character) and 'character animation create'
-- (/characters/animations) share one upstream request schema. All params
-- optional at the API level except character_id (checked by the caller).
-- Returns the body table, or nil + error.
function shared.build_animate_body(ctx, a)
  local body = {}
  local err
  err = shared.check_enum(a.mode, shared.ANIM_MODES, "mode")
  if err then return nil, err end
  err = shared.check_enum(a.template_action, shared.TEMPLATE_ACTIONS, "template_action")
  if err then return nil, err end
  if a.action_description ~= nil and a.action_description ~= "" then
    local ad = tostring(a.action_description)
    if #ad > 2000 then return nil, "action_description must be at most 2000 characters" end
    body.action_description = ad
  end
  if a.animation_name ~= nil and a.animation_name ~= "" then
    body.animation_name = tostring(a.animation_name)
  end
  if a.animation_group_id ~= nil and a.animation_group_id ~= "" then
    body.animation_group_id = tostring(a.animation_group_id)
  end
  if a.description ~= nil and a.description ~= "" then
    local d = tostring(a.description)
    if #d > 2000 then return nil, "description must be at most 2000 characters" end
    body.description = d
  end
  if a.mode ~= nil and a.mode ~= "" then body.mode = a.mode end
  if a.template_animation_id ~= nil and a.template_animation_id ~= "" then
    body.template_animation_id = tostring(a.template_animation_id)
  end
  if a.template_action ~= nil and a.template_action ~= "" then
    body.template_action = a.template_action
  end
  if a.motion_adjustments ~= nil and a.motion_adjustments ~= "" then
    local ok, m = pcall(json.decode_safe, tostring(a.motion_adjustments))
    if not ok or type(m) ~= "table" then
      return nil, "motion_adjustments must be a JSON object (arm_swing/stride/posture/leg_extension numbers)"
    end
    body.motion_adjustments = {
      arm_swing = tonumber(m.arm_swing) or 0,
      stride = tonumber(m.stride) or 0,
      posture = tonumber(m.posture) or 0,
      leg_extension = tonumber(m.leg_extension) or 0
    }
  end
  if a.direction_prompts ~= nil and a.direction_prompts ~= "" then
    local dp, derr = shared.parse_direction_prompts(a.direction_prompts, "direction_prompts")
    if dp == nil then return nil, derr end
    body.direction_prompts = dp
  end
  local fc, ferr = shared.int_arg(a, "frame_count")
  if ferr then return nil, ferr end
  if fc ~= nil then
    if fc < 3 or fc > 40 then return nil, "frame_count must be 3-40" end
    body.frame_count = fc
  end
  if a.custom_start_frame ~= nil and a.custom_start_frame ~= "" then
    local img, ierr = shared.read_image(ctx, a.custom_start_frame, "custom_start_frame")
    if img == nil then return nil, ierr end
    body.custom_start_frame = img
  end
  if a.end_frame ~= nil and a.end_frame ~= "" then
    local img, ierr = shared.read_image(ctx, a.end_frame, "end_frame")
    if img == nil then return nil, ierr end
    body.end_frame = img
  end
  if shared.bool_arg(a, "keep_first_frame") then body.keep_first_frame = true end
  if a.subject_description ~= nil and a.subject_description ~= "" then
    local sd = tostring(a.subject_description)
    if #sd > 1000 then return nil, "subject_description must be at most 1000 characters" end
    body.subject_description = sd
  end
  if a.initial_pose ~= nil and a.initial_pose ~= "" then
    local ip = tostring(a.initial_pose)
    if #ip > 300 then return nil, "initial_pose must be at most 300 characters" end
    body.initial_pose = ip
  end
  local tgs, terr = shared.num_arg(a, "text_guidance_scale")
  if terr then return nil, terr end
  if tgs ~= nil then
    if tgs < 1 or tgs > 20 then return nil, "text_guidance_scale must be 1-20" end
    body.text_guidance_scale = tgs
  end
  for _, k in ipairs({ "outline", "shading", "detail" }) do
    if a[k] ~= nil and a[k] ~= "" then body[k] = tostring(a[k]) end
  end
  if a.directions ~= nil and a.directions ~= "" then
    local dirs, derr = shared.parse_direction_list(a.directions, "directions")
    if dirs == nil then return nil, derr end
    body.directions = dirs
  end
  if shared.bool_arg(a, "isometric") then body.isometric = true end
  if a.color_image ~= nil and a.color_image ~= "" then
    local img, ierr = shared.read_image(ctx, a.color_image, "color_image")
    if img == nil then return nil, ierr end
    body.color_image = img
    if shared.bool_arg(a, "force_colors") then body.force_colors = true end
  end
  if a.target_palette ~= nil and a.target_palette ~= "" then
    local ok, pal = pcall(json.decode_safe, tostring(a.target_palette))
    if not ok then pal = nil end
    local p, perr = shared.check_palette(pal)
    if p == nil then return nil, perr end
    body.target_palette = p
  end
  local seed, serr = shared.int_arg(a, "seed")
  if serr then return nil, serr end
  if seed ~= nil then
    if seed < 0 then return nil, "seed must be >= 0 (0 for random)" end
    body.seed = seed
  end
  if shared.bool_arg(a, "enhance_prompt") then body.enhance_prompt = true end
  return body
end

-- Pro-flash style block (shared by create character pro flash + create
-- object pro flash; mirrors #4's create_pro_flash handling): style_image
-- path + style_image_size ("WxH") + optional style_options booleans.
-- Returns body.style_image/body.style_options set in place; nil + error on
-- failure.
function shared.apply_pro_flash_style(ctx, a, body)
  if a.style_image ~= nil and a.style_image ~= "" then
    local simg, simgerr = shared.read_image(ctx, a.style_image, "style_image")
    if simg == nil then return nil, simgerr end
    if a.style_image_size == nil or a.style_image_size == "" then
      return nil, "style_image_size required (\"WxH\") when style_image is given"
    end
    local sw, sh = shared.parse_size(a, "style_image_size", shared.SIZES.pro_flash)
    if sw == nil then
      return nil, sh or "style_image_size required"
    end
    body.style_image = { image = simg, size = { width = sw, height = sh } }
    if a.style_options ~= nil and a.style_options ~= "" then
      local ok, sopts = pcall(json.decode_safe, tostring(a.style_options))
      if not ok or type(sopts) ~= "table" then
        return nil, "style_options must be a JSON object string of booleans (color_palette, outline, detail, shading)"
      end
      body.style_options = {
        color_palette = sopts.color_palette == true,
        outline = sopts.outline == true,
        detail = sopts.detail == true,
        shading = sopts.shading == true
      }
    end
  end
  return true
end

-- Character proportions (4-directions route): JSON preset {type: "preset",
-- name: ...} or custom {type: "custom", head_size/arms_length/...} — the
-- oneOf of CharacterProportionsPreset | CharacterProportions. The `type`
-- discriminator is read tolerantly: a `name` member = preset, numeric
-- sliders = custom. Returns the table, or nil + error.
function shared.parse_proportions(s, field)
  field = field or "proportions"
  if s == nil or s == "" then
    return nil, field .. " required (JSON object: preset {\"name\": ...} or custom {\"head_size\": 0.5, ...})"
  end
  local ok, p = pcall(json.decode_safe, tostring(s))
  if not ok or p == nil or type(p) ~= "table" then
    return nil, field .. " is not valid JSON"
  end
  if p.name ~= nil then
    local ok_n = false
    for _, n in ipairs(shared.PROPORTION_PRESETS) do
      if n == p.name then ok_n = true break end
    end
    if not ok_n then
      return nil, field .. ".name must be one of: " .. table.concat(shared.PROPORTION_PRESETS, ", ")
    end
    return { type = "preset", name = p.name }
  end
  local custom = { type = "custom" }
  local n = 0
  for _, k in ipairs({ "head_size", "arms_length", "legs_length", "shoulder_width", "hip_width" }) do
    if p[k] ~= nil then
      local v = tonumber(p[k])
      if v == nil then return nil, field .. "." .. k .. " must be a number" end
      custom[k] = v
      n = n + 1
    end
  end
  if n == 0 then
    return nil, field .. " needs a preset \"name\" or at least one custom slider"
  end
  return custom
end


-- ---------------------------------------------------------------------------
-- #8 editing helpers
-- ---------------------------------------------------------------------------

-- edit images pro: decode a JSON array of edit-image members
-- [{path, width, height}, ...]; each path is read into a Base64Image,
-- width/height must be integers 1-512 (EditImage). max_n comes from the
-- output-size tier so an oversized batch fails before any HTTP call.
function shared.parse_edit_images(ctx, s, field, max_n)
  if s == nil or s == "" then
    return nil, field .. " required (JSON array of {path, width, height})"
  end
  local ok, tbl = pcall(json.decode_safe, tostring(s))
  if not ok or type(tbl) ~= "table" or tbl[1] == nil then
    return nil, field .. " must be a JSON array of {path, width, height}, at least one entry"
  end
  if max_n ~= nil and #tbl > max_n then
    return nil, field .. " allows at most " .. max_n ..
           " image(s) at this output size (upstream frame grid)"
  end
  local out = {}
  for i, m in ipairs(tbl) do
    if type(m) ~= "table" then
      return nil, field .. "[" .. i .. "] must be an object {path, width, height}"
    end
    if m.path == nil or m.path == "" then
      return nil, field .. "[" .. i .. "].path required (filespace path)"
    end
    local w = tonumber(m.width)
    local h = tonumber(m.height)
    if w == nil or h == nil then
      return nil, field .. "[" .. i .. "] needs numeric width and height (1-512)"
    end
    if math.floor(w) ~= w or math.floor(h) ~= h then
      return nil, field .. "[" .. i .. "] width/height must be integers"
    end
    if w < 1 or h < 1 or w > 512 or h > 512 then
      return nil, field .. "[" .. i .. "] width/height must be 1-512"
    end
    local img, err = shared.read_image(ctx, m.path, field .. "[" .. i .. "].path")
    if img == nil then return nil, err end
    out[#out + 1] = { image = img, width = math.floor(w), height = math.floor(h) }
  end
  return out
end

-- inpaint bounding boxes: {"x": int, "y": int, "width": int, "height": int}
-- JSON object string. x/y >= 0, width/height >= 1 (BoundingBox and
-- ProFlashBoundingBox share the client rule; ProFlash uses exclusiveMinimum
-- which is the same > 0). Returns nil (absent) or the table, or nil + error.
function shared.parse_bounding_box(s, field)
  if s == nil or s == "" then return nil end
  local ok, b = pcall(json.decode_safe, tostring(s))
  if not ok or type(b) ~= "table" then
    return nil, field .. ' must be a JSON object {"x": int, "y": int, "width": int, "height": int}'
  end
  for _, k in ipairs({ "x", "y", "width", "height" }) do
    if b[k] == nil then
      return nil, field .. "." .. k .. " required"
    end
    local n = tonumber(b[k])
    if n == nil or math.floor(n) ~= n then
      return nil, field .. "." .. k .. " must be an integer"
    end
    b[k] = math.floor(n)
  end
  if b.x < 0 or b.y < 0 then
    return nil, field .. ".x/.y must be >= 0"
  end
  if b.width < 1 or b.height < 1 then
    return nil, field .. ".width/.height must be >= 1"
  end
  return b
end
return shared
