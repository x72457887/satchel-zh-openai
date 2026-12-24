# What was changed in the copied code

`Sources/SatchelFlux2` is `Sources/Flux2Core` from flux-2-swift-mlx at revision `c67e1e811187f50469aa8763d1406c51585b63c5`.
Only these changes were made. Everything else is untouched, so a newer upstream version can be compared and merged by hand.

1. `Loading/WeightLoader.swift`: `mapTransformerKeySimple` changed from `private static` to `static`, so the Bonsai loader can reuse the key mapping.
2. `Loading/BonsaiWeights.swift`: **new file.** Builds the transformer with the 100 listed layers quantized (2-bit, group size 128) and places every tensor by name. It stops with a clear message if a name or shape does not fit.
3. `Pipeline/Flux2Pipeline.swift`:
   - new `bonsaiDirectory` initialiser parameter and property
   - new `vaeTiling` property
   - `loadTransformer()` loads through `BonsaiWeights` when `bonsaiDirectory` is set
   - `loadVAE()` reads from the Bonsai folder when it is set
   - the final image is decoded with `decodeWithTiling(_, tiling: vaeTiling)` (two places)

`Sources/satchel-draw/main.swift` is Satchel's own code.
