# Firelight for Godot 4.7.2 Forward+

Place this folder at `res://fire/` and open the project once to import the textures and timber mesh. Instance `hearth.tscn` in any 3D scene with a camera. Its origin is at ground level and its wind vector uses local XZ. The hearth supplies its own local light. Set **Initial Form** and **Initial Fuel** in the Inspector to load your starting effect directly.

```gdscript
const FireTypes = preload("res://fire/study.gd")

func _ready() -> void:
    $Hearth.select_effect(FireTypes.Form.LINE, FireTypes.Fuel.WOOD)
    $Hearth.wind = Vector2(0.08, -0.025)
```

Choose `ANCHORED`, `STREAM`, `BALL`, `LINE` or `BLAST` and `WOOD`, `PETROL`, `GAS` or `CLOTH`. Selecting the same effect replays it. Set `target_strength` between 0 and 1 to fade or rekindle the fire, or set `gust = 1.0` for a brief gust. The hearth advances itself each frame. For a deterministic replay, call `set_process(false)` on the hearth and then `advance(delta)` yourself.

The first use of a field through the two-argument method loads it synchronously. For interactive switching, request the next Texture3D with Godot's threaded resource loader and pass it as the third argument to `select_effect` when it is ready. The standalone gallery includes a working example.

The default ray budget is 48. The original density, motion, temporal blending and temperature curves are preserved at this setting. The shared empty-space lookup occupies 1.75 MiB. Each hearth retains its active animation field, and hearths using the same field can share the texture resource.

Use **Export all resources in the project** or explicitly include the eight animation `.res` files in `res://fire/art/` when exporting selected scenes. The hearth resolves their paths at runtime.

JangaFX supplied the CC0 campfire, simple fire and gasoline explosion sequences. Rob Tuytel's CC0 timber scan supplies the wood surface. [Volume notices](art/VDB-GALLERY-LICENSE.txt) · [Campfire notice](art/VDB-LICENSE.txt) · [Poly Haven timber](https://polyhaven.com/a/dead_tree_trunk)
