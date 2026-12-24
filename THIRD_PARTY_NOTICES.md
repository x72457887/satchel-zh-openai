# Third-party software

Satchel is released under the MIT licence (see `LICENSE`). It uses and, for the built-in picture maker, ships the open-source software below. The full licence text of everything compiled into the picture helper is bundled inside the app (Satchel.app/Contents/Resources/THIRD_PARTY_LICENSES.txt) and is produced from the exact versions that were built.

| Software | Used for | Licence |
|---|---|---|
| [Ollama](https://github.com/ollama/ollama) | Runs the chat models. Downloaded during setup, not bundled | MIT |
| [MLX](https://github.com/ml-explore/mlx) and [mlx-swift](https://github.com/ml-explore/mlx-swift) | Runs the picture model on the Mac's GPU (bundled in the picture helper) | MIT |
| [flux-2-swift-mlx](https://github.com/VincentGourbin/flux-2-swift-mlx) by Vincent Gourbin | Picture pipeline and text encoder code, copied into `ImageHelper/Sources/SatchelFlux2` with small changes (see `ImageHelper/NOTICE.md`) | MIT |
| [swift-transformers](https://github.com/huggingface/swift-transformers) and its dependencies | Tokenisers for the picture helper | Apache 2.0 and MIT |
| [Bonsai Image 4B](https://huggingface.co/prism-ml/bonsai-image-ternary-4B-mlx-2bit) by Prism ML | The picture model. Downloaded only when you ask, not bundled | Apache 2.0 |
| [Kokoro](https://github.com/hexgrad/kokoro) | Optional natural voice. Downloaded only when you ask | Apache 2.0 |
| [dmgbuild](https://github.com/dmgbuild/dmgbuild) | Used while building the disk image. Not part of the app | MIT |

Language models you download through Ollama have their own licences, which are shown on the Ollama model pages.
