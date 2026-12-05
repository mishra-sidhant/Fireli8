# Firelight measurements

The reference is the archived renderer that produced the original **Before** fires. Both builds run the same standalone gallery, with identical camera paths, fuel geometry, lighting, shadow settings, exposure, glow and simulation times. All eight native animation resources match their archived SHA-256 hashes. The comparison covers anchored fires, jets, fireballs, ground lines and blasts for wood, petrol, gas and cloth. [Original volume hashes](original-volumes.sha256)

## RTX 5070 Ti frame times

Godot 4.7.2, Vulkan Forward+, VSync off. Each shot received 75 warm-up frames followed by 360 measured frames at a simulation step of 1/60 second. We ran each renderer three times at each resolution, alternating run order. For each effect we took the median of the three measured percentiles, then averaged the twenty effects with equal weight. Wall time includes simulation and rendering. GPU time is Godot's viewport timer. These figures describe continuous playback after loading. [All runs and percentiles](frame-times.csv)

| Resolution | Wall median, original → optimized | Wall p95 | GPU median | GPU p95 |
| --- | ---: | ---: | ---: | ---: |
| 1920 × 1080 | 0.671 → 0.621 ms | 0.961 → 0.899 ms | 0.639 → 0.589 ms | 0.928 → 0.866 ms |
| 3840 × 2160 | 2.344 → 2.119 ms | 2.901 → 2.642 ms | 2.304 → 2.080 ms | 2.861 → 2.606 ms |

All twenty 4K median frame times improved. In the regular 1080p run, the cloth fireball measured 0.562 → 0.563 ms. In a separate 1,800-frame 1080p run it measured 0.561 → 0.544 ms and all four fireball median frame times improved. Individual p95 and p99 results vary. For example, the 4K petrol fireball wall p95 went from 2.533 to 2.571 ms.

### Ground lines

| Fuel | 1080p median frame | 4K median frame | 4K median GPU |
| --- | ---: | ---: | ---: |
| Wood | 0.734 → 0.660 ms | 2.591 → 2.283 ms | 2.555 → 2.245 ms |
| Petrol | 0.703 → 0.638 ms | 2.542 → 2.246 ms | 2.511 → 2.213 ms |
| Gas | 0.616 → 0.571 ms | 2.184 → 2.000 ms | 2.147 → 1.963 ms |
| Cloth | 0.706 → 0.663 ms | 2.331 → 2.147 ms | 2.293 → 2.109 ms |

## Isolating the renderer on two GPUs

The runner held the animation and camera at a fixed pose and alternated the literal archived shader with the shipping shader in the same process. It reversed their order at the next pose. Each shader drew nine times per pose. We discarded the first four draws after the switch, recorded the middle of the remaining five, then took the median paired saving across poses. The RTX used 24 poses per effect and the Radeon used 12. Positive values mean the optimized shader completed sooner. [Per-effect paired GPU and wall results](paired-shaders.csv)

| GPU and resolution | Effects with lower paired GPU and wall time | GPU saving across effects, min / mean / max | Mean wall saving |
| --- | ---: | ---: | ---: |
| RTX 5070 Ti, 1080p | 20 / 20 | 0.005 / 0.052 / 0.156 ms | 0.051 ms |
| RTX 5070 Ti, 4K | 20 / 20 | 0.030 / 0.223 / 0.672 ms | 0.225 ms |
| AMD Radeon(TM) Graphics, 1080p | 20 / 20 | 0.108 / 0.627 / 3.782 ms | 0.628 ms |

The first prototype checked empty space throughout all shapes. That added GPU work to each of the eight dense jet and fireball combinations on the Radeon. The shipping variant on this adapter checks the front and back of those rays, then uses the original march between them. The other twelve Radeon cases and the RTX use interior skipping. Both paths resume at original sample indices. The CSV also includes the two Radeon development trials under `literal-igpu` and `trim-radeon`.

In separate 1080p Radeon playback runs, each shot received 75 warm-up and 240 measured frames. The mean of the twenty GPU medians was 22.606 → 22.000 ms, and the mean wall median was 23.412 → 22.820 ms. Wall intervals varied between process launches on this dual-adapter Windows machine. The alternating test above measures both renderers against the same presentation conditions. [Complete Radeon runs](frame-times.csv)

## Texture residency

The original hearth retained the campfire field even when another effect was active. The optimized hearth binds its selected field and shares a 1.75 MiB distance map across instances. This table measures the animation fields still held after a selector change. The engine can temporarily hold both fields while an asynchronous selection completes. Engine texture totals include other textures, render targets and the new lookup. They exclude buffers and other GPU allocations. [Per-effect residency and renderer totals](texture-memory.csv)

| 1080p scenario | Original field payload | Optimized field payload | Reduction in engine-reported texture memory |
| --- | ---: | ---: | ---: |
| Ground line, any fuel | 76.50 MiB | 22.50 MiB | 52.25 MiB |
| Blast, highest field payload | 111.86 MiB | 57.86 MiB | 52.25 MiB |

## Fidelity

Fable 5.2 at Max reviewed the plan for skipping empty regions. It called out the faint soot in the campfire's signed field, texture filtering at cell edges, interpolation between differently cropped blast frames, and the displacement applied to wood flames by wind and turbulence. The baker derives the campfire neutral from its actual representation, 24/255, and includes every potentially contributing filtered texel in either animation frame.

Across the two GPUs, **640 paired framebuffers matched byte for byte**. The RTX contributed 160 regular 1080p captures, 160 linear-tonemapped 1080p captures with glow disabled, and 160 regular 4K captures. The Radeon contributed 160 captures at 1280 × 720, including its specialized jet and fireball shader. Each set covers all twenty effects across eight states, including the original viewing angle, orbit, a close or inside-volume camera, gusts and a fading fire. Each pair compares the two builds on the same GPU. Signatures cover the complete GPU-readback image before PNG or video encoding. [Framebuffer signatures](frame-signatures.csv)

A separate instrumented shader sampled the space the optimized path proposed to skip. It checked raw density from both channels before shading, or the signed campfire value against its original neutral tolerance. It also evaluated samples beyond the original opacity early-out. All **1,072** effect/frame cases passed on each GPU, at 640 × 360 on the RTX and 480 × 270 on the Radeon. The sweep visits each source-frame pair, cycles partial interpolation fractions, changes view angle and wind, and includes a visible positive control for each effect.

## Reproduce

From the standalone project directory, create a second project with the archived renderer. Both projects use the same eight supplied animation fields. Use an unused directory for the comparison project and a Godot 4.7.2 build with a graphics device.

```powershell
python tools/baseline.py ../Firelight-reference
godot --headless --path ../Firelight-reference --import
godot --headless --path . --import
godot --path ../Firelight-reference --resolution 1920x1080 --disable-vsync --script res://tools/review.gd -- --mode=hash > before.log
godot --path . --resolution 1920x1080 --disable-vsync --script res://tools/review.gd -- --mode=hash > optimized.log
python tools/compare_frames.py before.log optimized.log
godot --path . --resolution 640x360 --disable-vsync --script res://tools/review.gd -- --mode=audit
godot --path . --resolution 1920x1080 --disable-vsync --script res://tools/review.gd -- --mode=timing --4k
godot --path ../Firelight-reference --resolution 1920x1080 --disable-vsync --script res://tools/review.gd -- --mode=timing --4k
godot --path . --resolution 1920x1080 --disable-vsync --script res://tools/review.gd -- --mode=memory
godot --path . --resolution 1920x1080 --disable-vsync --script res://tools/review.gd -- --mode=paired-original
```

Use `--linear` on both hash commands for the glow-disabled comparison, or `--4k` to force a 3840 × 2160 internal viewport. The runner prints the actual GPU and render resolution. `--case=0-3,1-3,2-3,3-3` selects the four ground lines in any test mode.
