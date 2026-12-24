# Third-party code in this folder

`Sources/SatchelFlux2` is a copy of `Sources/Flux2Core` from
[flux-2-swift-mlx](https://github.com/VincentGourbin/flux-2-swift-mlx) by Vincent Gourbin
(MIT licence, see `LICENSE-flux-2-swift-mlx`), taken at revision `c67e1e811187f50469aa8763d1406c51585b63c5`.

Satchel's changes to that copy are small and are listed in `PATCHES.md`:

- a Bonsai loader (`Loading/BonsaiWeights.swift`, new file) that reads the 2-bit packed weights
- the pipeline can be pointed at a Bonsai model folder instead of the Hugging Face cache
- the final image is decoded with a configurable tile size to keep memory low
- one helper function in the weight loader was made visible to the new loader

The text encoder (`FluxTextEncoders`) is not copied: it is downloaded as a normal Swift package at the same revision.

The Bonsai image model itself (`prism-ml/bonsai-image-ternary-4B-mlx-2bit`, Apache 2.0) is not part of this repository.
Satchel downloads it, only when you ask for it, into your Satchel Data folder.
