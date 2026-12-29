# Endpoint reference

Param mapping from package commands to the PixelLab API (`/v2`, Bearer auth).
Types are the manifest/tool-schema types; the API's JSON types are what the
scripts emit. Sizes are validated client-side — see the constraints column.

## Shared enums

| enum | values |
|---|---|
| views (`view`, `from_view`, `to_view`) | `side`, `low top-down`, `high top-down` |
| directions (`direction`, `from_direction`, `to_direction`) | `north`, `north-east`, `east`, `south-east`, `south`, `south-west`, `west`, `north-west` |
| outline | `single color black outline`, `single color outline`, `selective outline`, `lineless` |
| shading | `flat shading`, `basic shading`, `medium shading`, `detailed shading`, `highly detailed shading` |
| detail | `low detail`, `medium detail`, `highly detailed` |

Shared conventions:

- **Image inputs** are filespace paths (`init_image`, `color_image`, …).
  Array params (`init_images`, `inpainting_images`, `mask_images`) are
  comma-separated paths; counts must match the endpoint's frame window.
- **`init_image_strength`**: integer, API default 300, how strongly the init
  image guides generation.
- **`color_image`**: forced palette — colors are sampled from the image.
- **`seed`**: integer for reproducible outputs (0/absent = random); echoed in
  output filenames.
- **`filename`**: optional output name (sanitized; overwrites existing).

## generate pixflux — POST /v2/create-image-pixflux

| param | type | req | notes |
|---|---|---|---|
| `description` | string | ✓ | what to generate |
| `width` / `height` | integer | ✓ | 16–400 each; area 32×32–400×400 |
| `text_guidance_scale` | string(number) | | default 8 |
| `outline` / `shading` / `detail` | string enum | | weakly guiding |
| `view` / `direction` | string enum | | weakly guiding |
| `isometric` | boolean | | |
| `no_background` | boolean | | transparent background |
| `background_removal_task` | string enum | | `remove_simple_background` (faster) / `remove_complex_background` (complex edges); v2 only, optional — absent means the field is not sent |
| `init_image` | path | | + `init_image_strength` |
| `color_image` | path | | forced palette |
| `seed` / `filename` | integer / string | | |

## generate bitforge — POST /v2/create-image-bitforge

| param | type | req | notes |
|---|---|---|---|
| `description` | string | ✓ | |
| `width` / `height` | integer | ✓ | 16–200 each; area ≤ 200×200 |
| `negative_description` | string | | what to avoid |
| `text_guidance_scale` | string(number) | | default 8 |
| `style_image` | path | | the style reference |
| `style_strength` | integer | | 0–100, default 0 (50 = balanced) |
| `outline` / `shading` / `detail` / `view` / `direction` | enum | | |
| `isometric` / `oblique_projection` / `no_background` | boolean | | |
| `coverage_percentage` | string(number) | | 1–100, share of canvas covered |
| `init_image` | path | | + `init_image_strength` |
| `inpainting_image` + `mask_image` | path | | pair; white = regenerate |
| `color_image` | path | | |
| `skeleton_guidance_scale` | string(number) | | default 1 |
| `skeleton_keypoints` | string (JSON) | | frames of `{x,y,label,z_index?}`; non-16/32/64 sizes degrade quality (API warning) |
| `seed` / `filename` | | | |

## animate skeleton — POST /v2/animate-with-skeleton

| param | type | req | notes |
|---|---|---|---|
| `width` / `height` | integer | ✓ | each from 16/32/64/128/256 |
| `reference_image` | path | ✓ | character, transparent background |
| `skeleton_keypoints` | string (JSON) | ✓ | **exactly 3 frames** — the model is a 3-frame window; edit `skeleton estimate` output. Fractional `z_index` is rounded to integers (the API's estimate returns fractional, its animate demands int) |
| `guidance_scale` | string(number) | | default 4 — reference/keypoint fidelity |
| `view` / `direction` | enum | | |
| `isometric` / `oblique_projection` | boolean | | |
| `init_images` | paths | | exactly 3 |
| `init_image_strength` | integer | | |
| `inpainting_images` / `mask_images` | paths | | exactly 3 each |
| `color_image` | path | | |
| `seed` / `filename` | | | frames get `_f1.._fN` |

Returns 4 frames for distinct poses (identical input frames can yield
fewer — the package writes however many images arrive). Longer animations:
re-run with the next 3-pose window, feeding prior frames via `init_images`.

## animate text — POST /v2/animate-with-text

| param | type | req | notes |
|---|---|---|---|
| `description` | string | ✓ | the character |
| `action` | string | ✓ | what it does |
| `reference_image` | path | ✓ | |
| `width` / `height` | integer | | fixed 64×64 (only accepted value) |
| `negative_description` | string | | |
| `text_guidance_scale` | string(number) | | default 8 |
| `image_guidance_scale` | string(number) | | default 1.4 |
| `n_frames` | integer | | default 4; model always generates 4 |
| `start_frame_index` | integer | | default 0; window start for longer animations |
| `view` / `direction` | enum | | |
| `init_images` / `inpainting_images` / `mask_images` | paths | | exactly 4 each |
| `init_image_strength` | integer | | |
| `color_image` | path | | |
| `seed` / `filename` | | | output names carry `_a<start_frame_index>` |

## rotate — POST /v2/rotate

| param | type | req | notes |
|---|---|---|---|
| `from_image` | path | ✓ | source |
| `width` / `height` | integer | ✓ | each from 16/32/64/128 |
| `from_view` / `to_view` | enum | | defaults `side`/`side` |
| `from_direction` / `to_direction` | enum | | defaults `south`/`east` |
| `view_change` | string(number) | | degrees of camera tilt |
| `direction_change` | string(number) | | degrees of subject rotation |
| `image_guidance_scale` | string(number) | | default 3 |
| `isometric` / `oblique_projection` | boolean | | |
| `init_image` | path | | + `init_image_strength` |
| `mask_image` | path | | **requires** `init_image` |
| `color_image` | path | | |
| `seed` / `filename` | | | |

## inpaint — POST /v2/inpaint

| param | type | req | notes |
|---|---|---|---|
| `description` | string | ✓ | the change to make |
| `inpainting_image` | path | ✓ | image to edit |
| `mask_image` | path | ✓ | white = regenerate |
| `width` / `height` | integer | ✓ | 16–200 each; area ≤ 200×200 |
| `negative_description` | string | | |
| `text_guidance_scale` | string(number) | | default 3 |
| `outline` / `shading` / `detail` / `view` / `direction` | enum | | |
| `isometric` / `oblique_projection` / `no_background` | boolean | | |
| `init_image` | path | | + `init_image_strength` |
| `color_image` | path | | |
| `seed` / `filename` | | | |

## skeleton estimate — POST /v2/estimate-skeleton

| param | type | req | notes |
|---|---|---|---|
| `image` | path | ✓ | character on transparent background, 16–256/side |

Returns `data.keypoints` — an array of `{x, y, label, z_index}` (18 labels:
NOSE, NECK, shoulders/elbows/arms, hips/knees/legs, eyes, ears). No file
output. Feed the (edited) frames to `animate skeleton`.

## balance get — GET /v2/balance

No parameters. Returns `data.balance_usd` (USD credits) plus the full v2 blocks:
`data.credits` (`{type, usd}`) and `data.subscription` (`{type, plan, status,
generations, total}`). A 200 response without `credits` is an error
("unexpected balance response"), never `balance_usd = nil`.

## job get — GET /v2/background-jobs/{job_id}

| param | type | req | notes |
|---|---|---|---|
| `job_id` | string | ✓ | from a submit result's `data.job_id` |

Returns `data.id` / `data.status` (`processing`, `completed`, `failed`),
`data.created_at` and `data.last_response` (the job's latest payload, passed
through; queue position and wait estimate appear there while processing).
One call per invocation: while `processing`, `meta.note` says still running —
call `job get <id>` again; the agent polls by calling again, the command
never loops or sleeps. On `completed`: images in the result (where upstream
puts them — expected under `last_response.image`/`.images`, shape not pinned
in the spec) are written to the filespace and returned in `files`
(auto names `job-<timestamp>.png`); none when the result carries no images.
On `failed`: the job's error text surfaces in `meta.error` and `meta.note`.

## job cancel — DELETE /v2/background-jobs/{job_id}

| param | type | req | notes |
|---|---|---|---|
| `job_id` | string | ✓ | |

Cancels a still-`processing` job: a queued job is removed and not charged; a
job already running on GPU may still finish and be charged (the spec's own
boundary). Concurrency slot frees immediately; a resubmit starts at the back
of the queue. Returns `data.job_status` (`{job_id, status, message}`) with
the spec-required fields. Already-terminal jobs answer 400/404/409 — mapped
errors ("cancel not possible — job already completed or failed", "not found
— wrong id or cleaned up", "job completed while the cancel was being applied
— job get shows the result").

## upload — POST /v2/uploads (or POST /v2/uploads/{ticket})

| param | type | req | notes |
|---|---|---|---|
| `image` | path | ✓ | filespace path; PNG, JPEG or any image Pillow reads |
| `filename` | string | | part filename (sanitized); default the image's name |
| `ticket` | string | | MCP `get_upload_url` ticket (15-min validity) — routes to `/uploads/{ticket}`, authorised by the ticket |

Free: no generation runs, nothing charged. Sends multipart/form-data via the
kernel's `ctx.http.upload` lane (bytes read from the package files area
kernel-side, never entering Lua — outside the 1 MB `ctx.fs.read` cap; the
lane's own cap is 64 MiB). Returns `data.ref` — pass it wherever a tool takes
an image URL — plus `upload_id`, `width`, `height`, `n_frames` (animations
kept intact) and `expires_in_days`; upstream hides uploads after that many
days and deletes them a day later.

## Error mapping

Every command maps HTTP errors to actionable text: 401 → token hint,
402 → balance/top-up, 422 → API validation detail, 429 → retry later,
529 → service overloaded. Transport and non-200 responses include
`http_status` in the result.
