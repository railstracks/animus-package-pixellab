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
output. Feed the (edited) frames to `animate skeleton`, or drop them
straight into `animate skeleton v3` (same 0-1 x/y scale). For rigs of any
shape (wings, tails, extra legs), see `skeleton estimate custom`.

## skeleton estimate custom — POST /v2/estimate-custom-skeleton (job → 200 + job id)

| param | type | req | notes |
|---|---|---|---|
| `images` | csv paths | ✓ | 1–16 frames, all the same size, up to 256×256 |
| `direction` | enum | ✓ | the eight compass points |
| `view` | enum | | `side` / `low top-down` / `high top-down` |
| `description` | string | | what the sprite is, max 500 characters |
| `action` | string | | what it will be animated doing, max 200 characters |
| `rig` | JSON string | | array of joints `{name, parent, side, estimate?}` (2–64, parents first, exactly one root) to reuse instead of building |
| `reference_image` + `reference_keypoints` | path + JSON string | | with `rig`: the frame it is already placed on + where its joints sit |

Cost: 1 generation per 8 frames started (1–8 = 1, 9–16 = 2). A fully
transparent frame is refused (422) before anything is charged. **The
completed result is skeleton DATA, not files**: `job get` prints it in
`data.result` (`rig`, `kind` — person / four-legged / other — and
`frames`, one skeleton per image, x/y as fractions 0-1). Feed
`data.result.rig` as `rig`, one frame of `data.result.frames` as
`first_frame_keypoints`, the rest (edited) as `keypoints` to
`animate skeleton v3`; a four-legged body animates with
`template_id: "dog"`.

## animate skeleton v3 — POST /v2/animate-with-skeleton-v3 (job → 200 + job id)

| param | type | req | notes |
|---|---|---|---|
| `first_frame` | path | ✓ | the reference frame (up to 256×256) |
| `first_frame_keypoints` | JSON string | ✓ | skeleton of the pose `first_frame` is IN (18 joints, or every joint of your `rig`) |
| `description` | string | ✓ | what the character LOOKS like (noun phrase) |
| `action` | string | ✓ | the motion's short label (`walk`, `attack`) |
| `direction` | enum | ✓ | the eight compass points |
| `view` | enum | | `side` / `low top-down` / `high top-down` |
| `keypoints` | JSON string | | the motion: one skeleton per frame (OR `write_motion_frames` — not both) |
| `write_motion_frames` | integer | | instead of `keypoints`: motion written from `action`, 3–15 frames (1–15 with a rig) |
| `rig` | JSON string | | custom rig (from `skeleton estimate custom`) instead of the 18 humanoid joints |
| `template_id` | enum | | mannequin/bear/cat/dog/horse/lion — the body a joint's missing `depth` is taken from |
| `seed` / `no_background` | integer / boolean | | 0 for random seed |

The v3 engine draws every frame from ONE reference image along one
skeleton per frame; 3–15 frames. With `write_motion_frames` the finished
job also returns the skeletons it drew (`last_response.keypoints`) and the
motion's name (`last_response.motion_label`) — edit and resend them as
`keypoints` to redraw. Cost: by generation time on frame count
(3 frames = 2, 8 = 3, 15 = 4 generations) — prefer one long clip.

## rotate 8 — POST /v2/generate-8-rotations-v3 (job → 200 + job id)

| param | type | req | notes |
|---|---|---|---|
| `first_frame` | path | ✓ | the reference frame (up to 256×256) |
| `first_frame_direction` | enum | | which way `first_frame` faces (default south) |
| `direction_images` | JSON string | | `{direction: path}` — sprites already drawn for other directions (never `first_frame_direction` itself); returned unchanged |
| `view` | enum | | `side` / `low top-down` / `high top-down` |
| `description` | string | | subject description improving rotation consistency (≤2000) |
| `seed` / `no_background` | integer / boolean | | |

Upstream's recommended default ("try v3 first"). The 8 frames return
clockwise from `first_frame_direction` (south, south-east, east,
north-east, north, north-west, west, south-west).

## rotate 8 pro — POST /v2/generate-8-rotations-v2 (job → 202)

| param | type | req | notes |
|---|---|---|---|
| `image_size` | string("WxH") | ✓ | output canvas, 32–168 each |
| `method` | enum | | `rotate_character` (default) / `create_with_style` / `create_from_concept` |
| `reference_image` + `reference_size` | path + "WxH" | | sprite to rotate (rotate_character) or style reference; true size 1–168 each — required with `reference_image` |
| `concept_image` + `concept_size` | path + "WxH" | | concept art (only create_from_concept); true size 1–1024 each |
| `description` | string | | character/item (≤2000); **required for create_with_style** |
| `style_description` | string | | visual style (≤500) |
| `view` | enum | | `side` / `low top-down` / `high top-down` |
| `seed` / `no_background` | integer / boolean | | |
| `target_palette` | JSON string | | beta |

Output: 8 frames clockwise from south (south, south-west, west,
north-west, north, north-east, east, south-east).

## create pixen — POST /v2/create-image-pixen

| param | type | req | notes |
|---|---|---|---|
| `description` | string | ✓ | |
| `image_size` | string("WxH") | ✓ | 16–768 each, divisible by 4, area ≤ 512×512, square when either side is below 32 |
| `outline` / `detail` / `view` / `direction` | enum | | `detail` API default: highly detailed |
| `no_background` | boolean | | transparent background |
| `background_removal_task` | string enum | | `remove_simple_background` / `remove_complex_background` |
| `seed` | integer | | |
| `enhance_prompt` | boolean | | upstream expands the description; `meta.enhanced` + `meta.enhance_usage` report it |
| `filename` | string | | output name (sanitized; overwrites) |

Sync: returns `files` (auto names `pixen-<stamp>.png`). Upstream's stated
route when you want speed and sizes up to 768px.

## create pro flash — POST /v2/create-image-pro-flash (job → 202)

| param | type | req | notes |
|---|---|---|---|
| `description` | string | ✓ | 1–2000 characters |
| `image_size` | string("WxH") | ✓ | native dimensions; checked against the canvas contract upstream |
| `no_background` | boolean | | |
| `style_image` + `style_image_size` | path + "WxH" | | left-box style reference (ProFlashReferenceImage: image + size) |
| `style_options` | JSON string | | trait toggles: `color_palette` / `outline` / `detail` / `shading` |
| `target_palette` | JSON string | | beta — `{colors: [2–256 hex], name?, max_colors? 2–64, smart?}`; validated before the call |
| `seed` | integer | | recorded seed; the same seed does not promise the same image |
| `project_id` | string | | uuid; attaches the result to a Pro Flash project |

Cost: five image generation units **provisionally** — run `pro flash cost`
first when the size is unusual (this command never calls the pre-flight
itself: one HTTP call per invocation). Standard submit receipt; poll with
`job get`.

## generate pro — POST /v2/generate-image-v2 (job → 202)

| param | type | req | notes |
|---|---|---|---|
| `description` | string | ✓ | 1–4000 characters |
| `image_size` | string("WxH") | ✓ | 16 to the aspect-ratio max: 792 wide / 688 high |
| `seed` / `no_background` | integer / boolean | | |
| `reference_images` + `reference_image_size` | csv paths + "WxH" | | up to 4, subject guidance; each ref carries image + size |
| `style_image` + `style_image_size` | path + "WxH" | | pixel size and style reference; optional `style_usage_description` (≤500) |
| `style_options` | JSON string | | trait toggles as on `create pro flash` |
| `target_palette` | JSON string | | beta, same shape as above (`smart` single-images-only) |

Upstream's stated best-quality route.

## generate style — POST /v2/generate-with-style-v2 (job → 202)

| param | type | req | notes |
|---|---|---|---|
| `description` | string | ✓ | what to generate; 1–2000 characters |
| `style_images` | csv paths | ✓ | 1–4 style reference images |
| `style_image_size` | string("WxH") | ✓ | ≤512 each ("matches model") — StyleImage requires width/height |
| `style_description` | string | | description of the style to match (≤500) |
| `seed` / `no_background` | integer / boolean | | |
| `target_palette` | JSON string | | beta, same shape |

`image_size` was **REMOVED** upstream and is not exposed: the style images'
dimensions drive the output size.

## generate background — POST /v2/create-image-pixflux-background (job → 202)

| param | type | req | notes |
|---|---|---|---|
| `description` | string | ✓ | |
| `image_size` | string("WxH") | ✓ | 16–400 each |
| `negative_description` | string | | (deprecated upstream) |
| `text_guidance_scale` | string(number) | | 1–20 |
| `outline` / `shading` / `detail` / `view` / `direction` | enum | | weakly guiding |
| `isometric` / `no_background` | boolean | | |
| `background_removal_task` | string enum | | |
| `init_image` | path | | + `init_image_strength` (1–999) |
| `color_image` | path | | forced palette |
| `seed` | integer | | |

Same canvas family as `generate pixflux`.

## pro flash capabilities — GET /v2/pro-flash/capabilities

No parameters. Free read; returns upstream's capability document
passthrough (`data`), pair with `pro flash cost` before unusual sizes.

## pro flash cost — GET /v2/pro-flash/cost

| param | type | req | notes |
|---|---|---|---|
| `operation` | string enum | ✓ | `create` / `edit` / `inpaint` / `character` / `object` |
| `width` / `height` | integer | ✓ | |
| `n_directions` | integer | | for character/object rotations |

Free read. Answers 422 without the required ones — validated client-side
first. Separate provisional first-image and V3 rotation components;
finishing an already-paid preview only charges the rotations component;
a one-direction object finalization is free (spec's own boundary).

## image to pixelart — POST /v2/image-to-pixelart

| param | type | req | notes |
|---|---|---|---|
| `image` | path | ✓ | source image (filespace) |
| `image_size` | string("WxH") | ✓ | pixel-art canvas: 16–2048 each |
| `output_size` | string("WxH") | ✓ | returned image: 16–512 each |
| `text_guidance_scale` | string(number) | | 1–20; how closely to follow pixel art style |
| `fixer` | boolean | | stays closer to the source's colors/details |
| `seed` | integer | | |
| `filename` | string | | |

`init_image_strength` is accepted by upstream but documented as no longer
having any effect — not exposed. Sync: returns `files`.

## image to pixelart pro — POST /v2/image-to-pixelart-pro (job → 202)

| param | type | req | notes |
|---|---|---|---|
| `image` | path | ✓ | |
| `description` | string | | optional extra style instructions (1–2000) |
| `target_palette` | JSON string | | beta, same shape |
| `seed` | integer | | |

## image to pixelart pro flash — POST /v2/image-to-pixelart-pro-flash (job → 202)

| param | type | req | notes |
|---|---|---|---|
| `image` | path | ✓ | |
| `description` | string | | optional extra style instructions (1–2000) |
| `target_palette` | JSON string | | beta, same shape |
| `seed` | integer | | |
| `project_id` | string | | uuid; Pro Flash project |

Costs **6 generations per image** (pinned spec). All six job-mode commands
of this section end their result with the standard submit receipt
(`data.status = "submitted"`, `data.job_id`, `data.poll_with`) — then call
`job get <job id>`.

## animate text v3 — POST /v2/animate-with-text-v3 (job → 200 + job id)

| param | type | req | notes |
|---|---|---|---|
| `first_frame` | path | ✓ | frame to animate (PNG/JPEG, up to 256×256) |
| `action` | string | ✓ | 1–1000 characters |
| `last_frame` | path | | optional end pose guiding the endpoint |
| `frame_count` | integer | | 4–16, **must be even** (default 8) |
| `seed` / `no_background` | integer / boolean | | |
| `drift_threshold` | string(number) | | ≥ 0; color de-flicker sensitivity |
| `enhance_prompt` | boolean | | auto-expands the action before generating |
| `write_out_short_action` | boolean | | short actions (≤8 words, no last_frame) written out in full sentences first |

Upstream's recommended default. Output frames come back at the first
frame's size; budget: width × height × frames ≤ 524,288.

## animate text pro — POST /v2/animate-with-text-v2 (job → 202)

| param | type | req | notes |
|---|---|---|---|
| `reference_image` + `reference_image_size` | path + "WxH" | ✓ | the character/object to animate; 32–256 each |
| `action` | string | ✓ | 1–500 characters |
| `image_size` | string("WxH") | ✓ | each output frame; 32–256 each |
| `seed` / `no_background` | integer / boolean | | |
| `view` | enum | | `none` / `low top-down` / `high top-down` / `side` |
| `direction` | enum | | `none` + the eight directions |
| `target_palette` | JSON string | | beta, shared by all frames |

## animate pixminimax — POST /v2/animate-pixminimax (job → 200 + job id)

| param | type | req | notes |
|---|---|---|---|
| `first_frame` | path | ✓ | PNG, up to 256×256 |
| `description` | string | ✓ | the motion (describe movement); 1–2000 characters |
| `last_frame` | path | | optional end pose, same size as first_frame |
| `frame_count` | integer | | multiple of 4, 4–40 (default 8) |
| `seed` / `no_background` | integer / boolean | | `no_background` cuts an opaque input out of its first frame |
| `drift_threshold` | string(number) | | ≥ 0 |
| `enhance_prompt` | boolean | | +0.05 generations; the caption comes back in the job result |
| `direction` | enum | | eight directions (`south` = towards the camera) — **no `none`** |
| `view` | enum | | `low top-down` / `high top-down` / `side` (no `none`) |
| `subject_description` / `initial_pose` | string | | caption fields the model reads; 1–1000 characters |

Priced by generation **time**: 64×64 at 4/8/16/40 frames = 1/1/2/6
generations (spec's own examples).

## animation edit — POST /v2/edit-animation-v2 (job → 202)

| param | type | req | notes |
|---|---|---|---|
| `description` | string | ✓ | the edit to apply; 1–2000 characters |
| `frames` | csv paths | ✓ | 2–16 frames |
| `frame_size` | string("WxH") | ✓ | input frames' size (up to 256) |
| `image_size` | string("WxH") | ✓ | output frames; 16–256 each |
| `seed` / `no_background` | integer / boolean | | |
| `target_palette` | JSON string | | beta |

## animation interpolate — POST /v2/interpolation-v2 (job → 202)

| param | type | req | notes |
|---|---|---|---|
| `start_image` / `end_image` | path | ✓ | the two keyframes |
| `keyframe_size` | string("WxH") | ✓ | both keyframes' size — **not bounded by `image_size`** |
| `action` | string | ✓ | the transition; 1–500 characters |
| `image_size` | string("WxH") | ✓ | output frames; 16–128 each |
| `seed` / `no_background` | integer / boolean | | |
| `target_palette` | JSON string | | beta |

**Cost quirk** (spec's own words): the keyframes decide the cost, not
`image_size` — 10 generations up to 128px, 15 for 129–170, 25 for 171+.
`image_size` is bounded 16–128 while a keyframe's size is not, so a
256×256 pair reports `image_size` 128×128 and still costs 25. Charged at
completion: a failed job costs nothing. The receipt's `meta.cost_warning`
carries this.

## transfer outfit — POST /v2/transfer-outfit-v2 (job → 202)

| param | type | req | notes |
|---|---|---|---|
| `reference_image` + `reference_image_size` | path + "WxH" | ✓ | the outfit/appearance source; up to 256 each |
| `frames` | csv paths | ✓ | 2–16 frames |
| `frame_size` | string("WxH") | ✓ | input frames' size (up to 256) |
| `image_size` | string("WxH") | ✓ | output frames; 32–256 each |
| `additional_instructions` | string | | free-text guidance, e.g. view/direction hints (≤2000) |
| `seed` / `no_background` | integer / boolean | | |
| `target_palette` | JSON string | | beta |

All six commands of this section end their result with the standard
submit receipt (`data.status = "submitted"`, `data.job_id`,
`data.poll_with`) — then call `job get <job id>`.

## create character — POST /v2/create-character-v3 (job → 200 + job id)

Upstream's recommended entry point: from a south-facing `reference_image`
(reference mode — generates the other directions) or from scratch off the
`description` (which doubles as display name).

| param | type | req | notes |
|---|---|---|---|
| `description` | string | ✓ | prompt + display name, 1–2000 characters |
| `reference_image` | path | | south-facing reference (reference mode) |
| `direction_images` | JSON string | | reference mode only: `{direction: path}`; with `n_directions` 4, east/north/west only |
| `n_directions` | integer | | 4 or 8 (reference mode) |
| `image_size` | string("WxH") | | 32–256 each |
| `view` | enum | | `side` / `low top-down` / `high top-down` |
| `template_id` | string | | body type for skeleton reconstruction |
| `name` | string | | display name |
| `seed` / `no_background` | integer / boolean | | |
| `outline` / `detail` | string | | from-scratch hints (soft guidance) |
| `enhance_prompt` | boolean | | auto-expand the description |
| `paperdoll_base` | boolean | | bare base for the equipment system |

Result `data` carries `character_id` alongside the job id; the character
lands in your library when the job completes (read it back with 0.4.0's
`character list`). Cost: ceil(w·h·8 / 65536) generations from a reference;
1 + ceil(s·s·8 / 65536) (s = max side) from scratch.

## create character pro — POST /v2/create-character-pro (job → 200 + job id)

| param | type | req | notes |
|---|---|---|---|
| `description` | string | ✓ | 1–2000 characters |
| `image_size` | string("WxH") | ✓ | 32–168 each |
| `method` | enum | | `create_with_style` (default) / `create_from_concept` / `rotate_character` |
| `reference_image` | path | | max 168×168 (style ref or rotate source) |
| `concept_image` | path | | max 1024×1024, create_from_concept only |
| `style_character_id` | string | | your existing character as style reference |
| `style_description` | string | | ≤2000 |
| `view` | enum | | `side` / `low top-down` / `high top-down` |
| `template_id` / `seed` / `no_background` / `target_palette` / `paperdoll_base` | | | |

Cost: dynamic — typically 10–25 generations by output size.

## create character pro flash — POST /v2/create-character-pro-flash (job → 202)

Run `pro flash cost` first. From text (`image_size` defaults 64×64) or from
an existing south-facing image: `first_frame` (filespace path) XOR
`source_image_id` (owned library id). Params: `name` (≤200), `view`,
`seed`, `image_size`, `style_image` + `style_image_size` (+`style_options`
trait toggles), `target_palette`, `n_directions` (fixed 8), `template_id`
(mannequin/bear/cat/dog/horse/lion/**custom**), `paperdoll_base`.

## create character 4 directions — POST /v2/create-character-with-4-directions (job → 200 + job id)

| param | type | req | notes |
|---|---|---|---|
| `description` | string | ✓ | 1–2000 characters |
| `image_size` | string("WxH") | ✓ | 16–128 each (canvas runs ~40% larger for animation room) |
| `view` | enum | | adds `oblique` (max 128×128) to the three views |
| `text_guidance_scale` | string(number) | | 1–20 |
| `outline` / `shading` / `detail` | string | | soft hints |
| `isometric` | boolean | | |
| `color_image` + `force_colors` | path + boolean | | palette reference |
| `proportions` | JSON string | | preset `{"name": "chibi"}` (default/chibi/cartoon/stylized/realistic_male/realistic_female/heroic) or custom `{"head_size": 0.5, ...}` |
| `template_id` | string | | mannequin or the quadrupeds |
| `directions` | JSON string | | per-direction references you already drew (east/north/west only) |
| `seed` | integer | | |

`async_mode: true` and `output_type: "dict"` are sent by the command
(always true for this route).

## character state create — POST /v2/create-character-state (job → 200 + job id)

| param | type | req | notes |
|---|---|---|---|
| `character_id` | string | ✓ | the source character |
| `edit_description` | string | | what the state changes, ≤2000 |
| `state_name` | string | | ≤100 |
| `override_frame_size` | string("WxH") | | 32–256, room for big additions (wings, weapons) |
| `use_color_palette_from_reference` | boolean | | snap edits to the source palette |
| `no_background` / `paperdoll_base` / `seed` / `target_palette` | | | |

## character animate — POST /v2/animate-character (job → one id per direction)

| param | type | req | notes |
|---|---|---|---|
| `character_id` | string | ✓ | from your library |
| `action_description` | string | | the motion (≤2000) |
| `animation_name` / `animation_group_id` | string | | name; or extend an existing group |
| `description` | string | | override the stored description |
| `mode` | enum | | `skeleton-v3` / `v3` / `pixminimax` / `pro` |
| `template_animation_id` + `motion_adjustments` | string + JSON | | skeleton-v3 template clip + sliders `{arm_swing, stride, posture, leg_extension}` |
| `template_action` | enum | | walking/running/full sprinting/idle breathing/punch/high kick/swoop kick/two punch combo/uppercut |
| `direction_prompts` | JSON string | | v3/pixminimax: `{direction: prompt}` |
| `frame_count` | integer | | 3–40 |
| `custom_start_frame` / `end_frame` | path | | v3/pixminimax poses |
| `keep_first_frame` | boolean | | reference frame becomes frame 0 |
| `subject_description` / `initial_pose` | string | | pixminimax only (≤1000 / ≤300) |
| `directions` | csv | | which directions to animate |
| `isometric` / `color_image` + `force_colors` / `target_palette` / `seed` / `enhance_prompt` | | | |

Result: `data.job_ids` (one per direction), `data.directions` (name → id
map), `data.animation_group_id`; `data.poll_with` names the first job.
Cost: 2–4 generations per direction by clip length (3 frames = 2, 4–14 =
3, 15 = 4) — poll every direction.

## character animation create — POST /v2/characters/animations (job → one id per direction)

The same request schema and result shape as `character animate`; this is
the route upstream's section text names for adding motion.

## create object — POST /v2/create-1-direction-object (job → 200 + job id)

| param | type | req | notes |
|---|---|---|---|
| `description` | string | ✓ | 1–2000 characters |
| `size` | integer | | square, 16–256 |
| `view` | enum | | `top-down` / `sidescroller` |
| `style_images` | csv paths | | style references (max 256×256 each) |
| `item_descriptions` | JSON string | | per-object descriptions for multi-object sheets |
| `target_palette` | JSON string | | |

Uses the Pro Tools: 10–25 generations per call by result size. Result
`data` carries `object_id`.

## create object 8 directions — POST /v2/create-8-direction-object (job → 200 + job id)

| param | type | req | notes |
|---|---|---|---|
| `description` | string | ✓ | 1–2000 characters |
| `size` | integer | | square, 24–168 (below 24 the angles blur) |
| `view` | enum | | `side` / `low top-down` / `high top-down` |
| `reference_image` | path | | rotates this exact image |
| `style_image` / `style_object_id` | path / string | | one style source (image XOR object id) |
| `target_palette` | JSON string | | |

Uses the Pro Tools: 10–25 generations per call.

## create object pro flash — POST /v2/create-object-pro-flash (job → 202)

Run `pro flash cost` first. Same shape as `create character pro flash`:
`first_frame` XOR `source_image_id`, `name`, `view`, `seed`, `image_size`,
`style_image` + `style_image_size` (+`style_options`), `target_palette`,
and `n_directions` 1 or 8 (default 8; reuse makes one-direction
finalization free — only rotations charge).

## unzoom — POST /v2/unzoom (sync)
Detect and undo an upscale on a pixel art image. `quantize` (-1 to 256, 0
= off) controls the result's palette handling. meta carries
`original_size`, `unzoomed_size` and `zoom_factor_detected`.

## correct pixelart — POST /v2/correct-pixelart (sync)
Clean up pixel art (stray / orphan / misplaced pixels). `images` is a
comma-separated path list, all the same size; `strength` 0-1 (default
0.1) bounds how far the model may move from your art.

## reduce colors — POST /v2/reduce-colors (sync)
Quantize to fewer colors or to a palette image's colors. `dithering`
none / 2x2 / 4x4 / 8x8 with `dithering_strength` 0-10 (default 5). data
carries `palette` and `n_colors`.

## remove background — POST /v2/remove-background (sync)
Cut the subject onto a transparent background. `image_size` is required
(1-400 each). Optional `background_removal_task` (simple/complex) and a
`text` hint (1-500 chars) naming the foreground object.

## resize — POST /v2/resize (sync; 1 generation flat)
AI-resize: the subject is redrawn at `target_size` (16-200 each), never
rescaled; `reference_image` + `reference_image_size` (16-200) required.
Camera `view`, `direction`, `isometric`, `oblique_projection` (beta),
`no_background`, `color_image`, `init_image` (+`init_image_strength`,
upstream default 150) all optional.

## normal map — POST /v2/normal-map (job → 202)
Normal maps from art, 15-60s upstream. `mode` lite (0.1 generation,
recommended) or pro (0.5); `convention` opengl/directx; `kind`
character/object/topdown/side/iso/ui; `frames` 1-32 for strips. Sliders
`strength` 0-2, `outline_rounding` 0-3, `part_shapes` 0-2,
`surface_detail` 0-2, `detail_softness` 0.6-3. A strip comes back as a
strip (written with _f<n> suffixes by job get).

## image to text — POST /v2/image-to-text (sync)
Describe an image or answer a question about it (a small fraction of a
generation, ~0.09 for a sprite). Optional `prompt` (1-2000 chars).
data.text carries the answer.

## enhance animation prompt — POST /v2/enhance-animation-v3-prompt (sync, free)
Rewrite an action (1-500 chars) into an upstream-tuned animation prompt.
`engine` v3 / pixminimax / skeleton-v3; `last_frame`, `frame_count`
1-40, `direction` optional (accepted-but-unused by pixminimax upstream).
data.prompt carries enhanced_prompt.

## enhance character prompt — POST /v2/enhance-character-v3-prompt (sync, free)
Rewrite a character description into an upstream-tuned prompt.
`image_size` 32-256 each; `view` low top-down / high top-down / side;
`outline` / `detail` soft hints. data.prompt carries enhanced_prompt.

## enhance pixen prompt — POST /v2/enhance-pixen-prompt (sync, free)
Rewrite an image description into an upstream-tuned pixen prompt.
`image_size` 16-768 %4; pixen `outline` / `detail` enums; `view`,
`direction`, `no_background` optional. data.prompt carries enhanced_prompt.

## vfx create — POST /v2/vfx (job → 202)
Create a visual effect from a plain-words description (1-8000 chars;
30-90s upstream). Quoted at submit (`data.quoted_generations`), charged
on delivery: the quote, or more only past a 25% overrun, never more than
2x. Optional `sprite` (+`sprite_frames` 1-32, `sprite_fps` 1-60),
`artist` lite/pro, `name`, `game_pack`; `effect_id` + `conversation`
change a saved effect at change-pricing.

## vfx list — GET /v2/vfx/effects (sync, free)
Cursor pagination: `limit` 1-100, `cursor_updated_at` + `cursor_id` from
the previous page (sent exactly as given).

## vfx delete — DELETE /v2/vfx/effects/{effect_id} (sync)
Delete a saved effect.
## edit image — POST /v2/edit-image (job → 202)
Text-guided edit of an existing image onto an explicitly sized target canvas
(width/height 16-400). The reference image (`image` + `image_size`, 16-400)
is the art to edit. Free tier caps the target canvas at 200x200. Optional
`text_guidance_scale` 1-10 (upstream default 8), `color_image` style
guidance, `seed`; `no_background` defaults to true upstream — pass
`no_background = "false"` to keep the background. Answers 202 with a job
receipt: take `data.job_id`, then call `job get <job id>`.

## edit pixen — POST /v2/edit-image-pixen (job → 202)
The fast edit (1 generation): pose, composition and pixel style are
preserved, only what `description` (1-2000 chars) asks for changes. Source
must be at most 256 per side and multiples of 4 (pad with transparent
pixels, never rescale). Target canvas `width`/`height` optional (defaults
to the source size): multiples of 4, at most 512 per side, area 16x16 to
256x256 — the model re-renders at the target size rather than rescaling.
Answers 202 with a job receipt: take `data.job_id`, then call `job get <job id>`.

## edit pro flash — POST /v2/edit-image-pro-flash (job → 202)
One-image edit at a supported native size — query `pro flash capabilities`
for exact shapes; the source canvas never grows or resizes. `method` text
(default, needs `description`) or reference (needs `reference_image`, which
must fit the source canvas). Optional `use_color_palette_correction`,
`no_background`, `seed`, `project_id`. Answers 202 with a job receipt: take
`data.job_id`, then call `job get <job id>`.

## edit images pro — POST /v2/edit-images-v2 (job → 202)
Upstream's recommended default for edits: 1-16 images in one call, edited
consistently by text or reference. `edit_images` is a JSON array of
`{"path","width","height"}` (member canvases 1-512); output `image_size`
32-512 per side. The upstream frame grid bounds the batch and is enforced
here: output side 32-64 → up to 16 images, 65-80 → 9, 81-128 → 4, 129-512 →
1; one less with a reference image. `method` edit_with_text (default, needs
`description`) or edit_with_reference (needs `reference_image` +
`reference_image_size`, 1-512). Answers 202 with a job receipt: take
`data.job_id`, then call `job get <job id>`.

## asset save — POST /v2/save-to-asset (sync, free)
Write an edited image back into your library: `target` is
`character:<id>:<direction>`, `object:<id>[:<direction>][:<group>]`,
`gallery:<id>`, `gallery:new`, `tileset:<id>`, or
`equipment:<char>:<item>:<direction>[:<group>]`. Give `image` (one PNG, or
an animated GIF for an animation; detected by `.gif` extension and sent
with `format: "gif"`) XOR `frames` (JSON array of PNG paths, in order, same
size). `description`/`name` are only valid with `gallery:new`. The image
must match what it replaces: same canvas size, same frame count — pad or
crop with transparent pixels, never rescale. `data` carries the save
receipt (`action`, `kind`, `width`, `height`, `frame_count`,
`changed_pixels`, `previous_frames`, `note`).

## inpaint pro — POST /v2/inpaint-v3 (job → 202)
Mask-area inpainting: white mask pixels are regenerated from the
description, black pixels preserved. `inpainting_image` + `mask_image` are
filespace paths with their `_size` params ("WxH", 32-512); the mask must
match the inpainting image's dimensions (enforced here). Deprecated
`context_image` (+size) and `bounding_box` are exposed per the issue
table. `crop_to_mask` defaults to true upstream (send `crop_to_mask =
"false"` to keep it). Reach for Edit (`edit pixen`, or `edit images pro`)
unless you need to control the region yourself. Answers 202 with a job
receipt: take `data.job_id`, then call `job get <job id>`.

## inpaint pro flash — POST /v2/inpaint-image-pro-flash (job → 202)
Replace only pure-white mask pixels, preserving unmasked RGBA exactly, at
supported native dimensions (query `pro flash capabilities`); mask must be
pure black/white and match the source dimensions, empty masks rejected
upstream. `output_method` picks layer semantics (default "Modify current
layer"); `background_removal_task` defaults to remove_simple;
`crop_to_mask` is const true (only-crop mode — a `"false"` is rejected
here). A `context_image` requires its `bounding_box`. Answers 202 with a
job receipt: take `data.job_id`, then call `job get <job id>`.

## character list — GET /v2/characters (sync, free)
Paginated library read. `limit` 1-100 (package default 50) and `offset`
(default 0). Returns the page's rows in `data.rows`, `data.count` = the whole
character count (not the page's), and writes the page's response JSON to a
file named in `data.file` (`characters-<stamp>.json`).

## character get — GET /v2/characters/{character_id} (sync, free)
One character's full detail: name, state name, prompt, size, directions,
animation count, template and metadata. All management commands and exports
take the id from here or from `character list`.

## character rename — PATCH /v2/characters/{character_id} (declared-request, free)
Renames the character — the name is shared by every state in the group.
First half of the rename pair (issue #10 split proposal): a declared template
cannot carry optional arguments, so the three upstream body fields are split
into `character rename` (`name`) and `character state rename`
(`state_name` + `prompt`, both required). The kernel performs the PATCH
(AUTHORING.md section 6); values must not contain double quotes or
backslashes.

## character state rename — PATCH /v2/characters/{character_id} (declared-request, free)
Second half of the rename pair: renames this state and sets its prompt in one
call — both are sent together; pass the current prompt (from `character get`)
to keep it unchanged.

## character tags set — PATCH /v2/characters/{character_id}/tags (declared-request, free)
Replaces ALL tags on the character with the provided list (upstream
semantics, max 20). The list arrives as `tags_json` — a ready-made JSON array
string like `["wizard","magic"]` — because a declared template cannot carry a
Lua array and strings insert unescaped.

## character delete — DELETE /v2/characters/{character_id} (sync, free)
Deletes ONE state of a character (the given id) with its rotations,
animations and files. **Irreversible.** Other states in the same group are
untouched; the group is removed only when its last state goes. The result
lists what went (`files_deleted`, `animations_deleted`) and surfaces any
upstream `error` field.

## character duplicate — POST /v2/characters/{character_id}/duplicate (sync, free)
Copies this character state into a new state of the same character:
rotations, tags and project links; animations are NOT copied. The copy is
named after the source ('Idle (copy)', 'Idle (copy 2)', ...).

## character ungroup — POST /v2/characters/{character_id}/ungroup (sync, free)
Splits this state off into a character of its own: the new character takes
the old name with the next copy number; the state keeps its own name,
rotations and animations. Upstream 400 when there is nothing to split off.

## character canvas set — POST /v2/characters/{character_id}/canvas (sync, free)
Sets the canvas to `image_size` ("WxH"), adding or removing transparent
margin around every rotation, centred on the pivot. Artwork is never scaled
or cropped: width and height each 8-256, multiples of 4, non-square allowed;
a size smaller than the artwork is refused (upstream 400); 409 while another
canvas change of the same character is still running.

## character export zip — GET /v2/characters/{character_id}/zip (sync, free)
Downloads the character with all animations as a ZIP (rotations, animation
frames, metadata). Optional `states`: comma-separated state ids within the
character's group. Binary: written to the filespace and returned in `files`
(default `character-<id>-<stamp>.zip`). Upstream 423 while generation is
still running.

## character export spritesheet — GET /v2/characters/{character_id}/spritesheet (sync, free)
A small ZIP holding the uniform-grid sheet PNG plus its layout JSON (row 0
rotations, then one row per animation direction). Optional `outfit`:
`worn` = the character wearing its outfit, or an item's `item_id`. Binary in
`files`. Upstream 409 when outfit=worn with nothing worn.

## character export gif — GET /v2/characters/{character_id}/gif (sync, free)
Without parameters: the rotations as a GIF turning through every direction
(200 ms each). With `animation_group_id` (+ optional `direction`): that
animation direction as a looping GIF. Optional `outfit` as above. Pixels
kept exact. Binary in `files`.

## character export aseprite — GET /v2/characters/{character_id}/aseprite (sync, free)
One `.aseprite` file: a single layer with every image as a frame, a
`rotations` tag over the rotation set, one tag per animation direction.
Covers this state only. Binary in `files`.

## object list — GET /v2/objects (sync, free)
Paginated library read. `limit` 1-100 (package default 50) and `offset`
(default 0). Returns the page's rows in `data.rows`, `data.count` = the whole
object count (not the page's), and writes the page's response JSON to a
file named in `data.file` (`objects-<stamp>.json`).

## object get — GET /v2/objects/{object_id} (sync, free)
One object's full detail: name, state name, prompt, size, directions,
rotation URLs and metadata. All management commands and exports take the id
from here or from `object list`.

## object rename — PATCH /v2/objects/{object_id} (declared-request, free)
Renames the object — the name is shared by every state in the group. First half
of the object rename pair (issue #14): a declared template cannot carry
optional arguments, and objects have no prompt field, so this is a clean
split — `object rename` carries `name`, `object state rename` carries
`state_name`, each exactly one required field. The kernel performs the
PATCH (AUTHORING.md section 6).

## object state rename — PATCH /v2/objects/{object_id} (declared-request, free)
Second half of the object rename pair: renames this state only. Single-field
command — no redundancy (objects have no prompt to carry along).

## object tags set — PATCH /v2/objects/{object_id}/tags (declared-request, free)
Replaces ALL tags on the object with the provided list (upstream semantics,
max 20). The list arrives as `tags_json` — a ready-made JSON array string like
`["chest","wooden"]` — because a declared template cannot carry a Lua array and
strings insert unescaped.

## object delete — DELETE /v2/objects/{object_id} (sync, free)
Permanently deletes the object: its record, every rotation image in storage
and its animations. **Destructive and irreversible.** The result surfaces
any upstream `error` field.

## object duplicate — POST /v2/objects/{object_id}/duplicate (sync, free)
Copies this object state into a new state of the same object: rotations,
tags and project links; animations are NOT copied. The copy is named after
the source (name (copy), name (copy 2), ...).

## object ungroup — POST /v2/objects/{object_id}/ungroup (sync, free)
Splits this state off into an object of its own: the new object takes the
old name with the next copy number; the state keeps its own name, rotations
and animations. Upstream 400 when there is nothing to split off.

## object canvas set — POST /v2/objects/{object_id}/canvas (sync, free)
Sets the canvas to `image_size` ("WxH"), adding or removing transparent
margin around every rotation, centred on the pivot. Artwork is never scaled
or cropped: width and height each 8-400 (wider than characters), multiples
of 4, non-square allowed; a size smaller than the artwork is refused
(upstream 400); 409 while another canvas change of the same object runs.

## object animation delete — DELETE /v2/objects/{object_id}/animations (sync, free)
Deletes object animations by `animation_type` (matches the display name OR
the legacy animation name) or by `animation_group_id`, optionally narrowed
to one `direction`. At least one identifier is required (client-side guard);
when `animation_type` is ambiguous upstream answers 409 — pass the
animation_group_id instead.

## object animation rename — PATCH /v2/objects/{object_id}/animations/{animation_group_id} (declared-request, free)
Renames one animation — every direction of it — addressed by its
animation_group_id from `object get`. `display_name` is required upstream.

## object animation mirror — POST /v2/objects/{object_id}/animations/{animation_group_id}/mirror (sync, free)
Creates the missing opposite direction of an animation by flipping
`source_direction` horizontally (the website's Mirror); the new direction
joins the same animation group. Upstream enum: east, west, south-east,
south-west, north-east, north-west — north and south have no horizontal
mirror. Free: nothing is generated. Upstream 400 when the target direction
exists already or is not on this asset.

## object export zip — GET /v2/objects/{object_id}/zip (sync, free)
Every completed state of the object as one ZIP (the website's export):
rotation and animation frame PNGs plus a top-level metadata.json. Binary:
written to the filespace and returned in `files`
(default `object-<id>-<stamp>.zip`).

## object export spritesheet — GET /v2/objects/{object_id}/spritesheet (sync, free)
A small ZIP holding the uniform-grid sheet PNG plus its layout JSON (row 0
rotations, then one row per animation direction). Binary in `files`.
Upstream 400 while the object has no rotation images yet.

## object export gif — GET /v2/objects/{object_id}/gif (sync, free)
Without parameters: the rotations as a GIF turning through every direction
(200 ms each). With `animation_group_id` (+ optional `direction`): that
animation direction as a looping GIF. Pixels kept exact. Binary in `files`.
No outfit parameter on objects — equipment is characters-only.

## object export aseprite — GET /v2/objects/{object_id}/aseprite (sync, free)
One `.aseprite` file: a single layer with every image as a frame, a
`rotations` tag over the rotation set, one tag per animation direction.
Covers this state only. Binary in `files`.

## character animation delete — DELETE /v2/characters/{character_id}/animations (sync, free)
Deletes character animations: with no filter passed, EVERY animation of the
character is deleted at once and nothing upstream undoes a delete. Upstream
prefers `character animation delete group` when you only want all directions
of one animation. Optional filters narrow the wipe: `animation_type` (display
name), `animation_group_id`, `direction`.
200 answers {usage, success, deleted_count, label, error}.

## character animation delete group — DELETE /v2/characters/{character_id}/animations/{animation_group_id} (sync, free)
Every direction of one animation group (the upstream-preferred, narrower
alternative to a full wipe). Nothing upstream undoes a delete.
200 answers {usage, animation_group_id, deleted_directions, label}.

## character animation rename — PATCH /v2/characters/{character_id}/animations/{animation_group_id} (declared-request, free)
Renames an animation — every direction of it — addressed by its
animation_group_id from `character get`. `display_name` is required upstream
(max 120 chars). 200 answers {usage, animation_group_id, display_name,
directions_renamed}.

## character animation delete direction — DELETE /v2/characters/{character_id}/animations/{animation_group_id}/directions/{direction} (sync, free)
One direction of one animation group. Nothing upstream undoes a delete.
200 answers {usage, animation_group_id, deleted_directions, label}.

## character animation mirror — POST /v2/characters/{character_id}/animations/{animation_group_id}/mirror (sync, free)
Creates a mirrored copy of one animation direction as a new direction
joining the same group; nothing is generated. `source_direction` must be
horizontal-mirrorable: east, west, south-east, south-west, north-east,
north-west — north and south have no horizontal mirror.
200 answers {usage, animation_group_id, source_direction, target_direction,
frames_created}.

## character equipment get — GET /v2/characters/{character_id}/equipment (sync, free)
The character's equipment: worn items, their slots, names.

## character equipment export — GET /v2/characters/{character_id}/equipment/export (sync, free)
The character's equipment as one ZIP. Binary: written to the filespace and
returned in `files` (default `character-<id>-equipment-<stamp>.zip`).

## equipment item create — POST /v2/characters/{character_id}/equipment/items (job: 200 + job id)
Creates one item drawn after `description` — this one piece and nothing
else — and optional `reference_image`, in the character's palette when it
has one (`use_palette` default true). Tier 1+; cost charged when the item is
on the character. `estimate=true` only returns the cost.
Answers the standard receipt: then call `job get <job id>`.

## equipment item rename — PATCH /v2/characters/{character_id}/equipment/items/{item_id} (declared-request, free)
Renames an item; an empty name removes it so the description shows instead.

## equipment item delete — DELETE /v2/characters/{character_id}/equipment/items/{item_id} (sync, free)
Permanently deletes an item — nothing upstream undoes a delete.

## equipment item recolour — POST /v2/characters/{character_id}/equipment/items/{item_id}/recolour (sync, free)
Recolours an item: `colour` is a colour name (black, white, red, blue,
steel, gold, auburn ...) or #rrggbb (max 32 chars).

## equipment item wear — POST /v2/characters/{character_id}/equipment/items/{item_id}/wear (sync, free)
`worn=true` wears the item in its slot; `worn=false` takes it off. One
command carrying the spec's boolean switch, not two commands.

## equipment wear on animation — POST /v2/characters/{character_id}/equipment/animations/{animation_group_id} (job: 200 + job id)
Puts worn items onto an animation. Costs far more than the item did and
copies what is wrong with it, so look at each item alone first (character
spritesheet with `outfit=<item id>`). Defaults to every worn item;
`item_ids` and `directions` narrow it; `estimate=true` only returns the
cost. Answers the standard receipt: then call `job get <job id>`.

## equipment fit hair — POST /v2/characters/{character_id}/equipment/fit-hair (job: 200 + job id)
Refits the character's hair item(s) onto the current animations. Tier 1+;
`estimate=true` only returns the cost. Answers the standard receipt: then
call `job get <job id>`.

## equipment take apart — POST /v2/characters/{character_id}/equipment/take-apart (job: 200 + job id)
Splits a clothed character back into a paperdoll base plus separate items.
`from_character_id` is the clothed character this paperdoll base was made
from. Tier 1+; `estimate=true` only returns the cost. Answers the standard
receipt: then call `job get <job id>`.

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
Data-shaped results ride `data.result` instead: e.g. `skeleton estimate
custom` completes with `{rig, kind, frames}` — skeleton data, not files
(the files-vs-data decision lives in `job get`, not in the shared decoder).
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
