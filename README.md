# Firelight

[![A single camera watches wood, petrol, gas and cloth ground fires ignite side by side.](docs/media/ground-lines.webp)](https://github.com/mishra-sidhant/Fireli8/releases/download/v0.1.0/Firelight-ground-lines.mp4)

**Render a whole ground line of volumetric fire and smoke in one draw.** Firelight is a standalone Godot 4.7.2 Forward+ gallery and drop-in fire system. Orbit anchored fires, jets, fireballs, ground lines and blasts in wood, petrol, gas and cloth. The optimized renderer skips empty space and reproduced the original fire pixel for pixel in 640 matched captures across two GPUs. [Watch all 20 effects in 1080p](https://github.com/mishra-sidhant/Fireli8/releases/download/v0.1.0/Firelight-originals.mp4) · [See original and optimized frames](docs/media/original-vs-optimized.jpg)

**[Download the drop-in runtime](https://github.com/mishra-sidhant/Fireli8/releases/latest/download/Fireli8-runtime.zip)** · [Download the playable project](https://github.com/mishra-sidhant/Fireli8/releases/download/v0.1.0/Fireli8-v0.1.0-source.zip) · [Integration guide](fire/README.md)

## Same-stage timings

| Playback measurement | Original | v0.1.0 |
| --- | ---: | ---: |
| RTX 5070 Ti, 4K wood ground line median | 2.59 ms | **2.28 ms** |
| RTX 5070 Ti, 4K average of 20 effect medians | 2.34 ms | **2.12 ms** |
| Integrated Radeon, 1080p average of 20 effect medians | 23.41 ms | **22.82 ms** |
| Resident animation and lookup textures for one ground line | 76.50 MiB | **24.25 MiB** |

All twenty effects improved in matched-pose tests on both GPUs. Individual high-percentile times varied in continuous playback. The checkout includes the archived reference shaders and a runner that recreates the comparison with the original animation files. [Method and frame times](benchmarks/RESULTS.md) · [Raw frame signatures](benchmarks/frame-signatures.csv)

## Play the gallery

Open [project.godot](project.godot) in Godot 4.7.2 with Forward+ and Vulkan. Let the editor finish importing and press **F5**. The gallery opens on the wood ground line. Switch fuel to compare the same camera angle.

[![Five fire shapes for each of the four fuels, rendered in the standalone Godot gallery.](benchmarks/gallery.jpg)](benchmarks/gallery.jpg)

| Shape | What to look for |
| --- | --- |
| Anchored fire | A scanned log bed and coals, a petrol pool, a blue gas flame, or a burning textile |
| Fire jet | The folded core and the way the flame breaks up toward its tip |
| Fireball | A travelling volume that rotates, brightens and fades over its flight |
| Ground line | The advancing ignition front and individual tongues along the entire line |
| Fire blast | The initial flash, an expanding billow and the transition to smoke |

Use the two selectors or **[ / ]** for shape and **comma / period** for fuel. **Right-drag** to orbit and use the **wheel** to zoom. **Enter** replays, **G** applies a gust, **Space** pauses, and **H** hides the controls.

## Use in a game

Copy the `fire/` folder to `res://fire/` and instance `res://fire/hearth.tscn` at ground level. Supply your own camera, environment and geometry. The gallery floor and controls belong to the demo. [Hearth API and export settings](fire/README.md)

## Rendering

One volume draw renders the full flame and smoke for each effect, including a whole ground line. The eight original animated volumes are shared across the twenty combinations. Wind, lighting, ignition and extinguishing run in Godot. Coals, timber, cloth, shadows and sparks have their own draws where applicable.

A small, shared distance texture tells each ray how far it can travel through empty space. The baker reads the compressed source blocks, includes both neighbouring animation frames and expands their bounds for trilinear filtering and campfire turbulence. The renderer resumes on the exact original sample index. Occupied samples keep their original density, colour, interpolation, shading and opacity cutoff. A hearth retains only its active animation atlas once a selection settles.

The project includes the original-renderer comparison, timings, memory figures and reproduction commands. [Measurements](benchmarks/RESULTS.md)

On the tested integrated Radeon, dense jets and fireballs cost less to render when the shader checks just the entry and exit of each ray. The gallery selects that variant for these two shapes on adapters reporting the tested device name. It keeps the same sample spacing and shading.

## License and credits

The project code and original assets are available under the MIT license. Third-party volumes and the timber scan retain their CC0 dedication. [MIT license](LICENSE) · [Asset credits](CREDITS.md)
