// BonsaiWeights.swift — added by Satchel (not part of the upstream package).
//
// Reads the Bonsai "ternary" transformer: 100 linear layers stored in MLX's 2-bit packed format (weight / scales /
// biases, group size 128) and everything else in bf16, all under the standard diffusers FLUX.2 key names.
// The model is built with those 100 layers already quantized, then every tensor is placed by name.
// Nothing is guessed: a name that does not fit, a shape that does not fit, or a parameter left without a value
// stops the load with a message, because a half-loaded model would only produce noise.

import Foundation
import MLX
import MLXNN

public enum BonsaiWeights {

    struct QuantizationInfo: Decodable {
        let bits: Int
        let group_size: Int
        let quantized_modules: [String]
    }

    public enum LoadError: Error, CustomStringConvertible {
        case notFound(String)
        case unsupported(String)
        case mismatch(String)

        public var description: String {
            switch self {
            case .notFound(let text), .unsupported(let text), .mismatch(let text): return text
            }
        }
    }

    /// The model's own name for a checkpoint name, e.g. "transformer_blocks.0.attn.to_q" -> "transformerBlocks.0.attn.toQ".
    static func modelName(forCheckpointName name: String) -> String {
        Flux2WeightLoader.mapTransformerKeySimple(name)
    }

    /// Model paths of the layers that are stored packed.
    static func quantizedModelPaths(_ info: QuantizationInfo) -> Set<String> {
        Set(info.quantized_modules.map { modelName(forCheckpointName: $0 + ".weight").replacingOccurrences(of: ".weight", with: "", options: .backwards, range: nil) })
    }

    public static func load(into model: Flux2Transformer2DModel, directory: URL) throws {
        let fm = FileManager.default
        let configURL = directory.appendingPathComponent("quantization_config.json")
        let weightsURL = directory.appendingPathComponent("diffusion_pytorch_model.safetensors")
        guard fm.fileExists(atPath: configURL.path), fm.fileExists(atPath: weightsURL.path) else {
            throw LoadError.notFound("The Bonsai picture model is incomplete: transformer files are missing in \(directory.path). Download it again from Satchel's settings.")
        }
        let info = try JSONDecoder().decode(QuantizationInfo.self, from: Data(contentsOf: configURL))
        guard info.bits == 2, info.group_size == 128 else {
            throw LoadError.unsupported("This picture model is stored with \(info.bits)-bit weights in groups of \(info.group_size); Satchel only reads the 2-bit, group-128 version.")
        }
        let packed = quantizedModelPaths(info)

        // 1. The 100 packed layers become quantized layers (their random starting values are never computed).
        quantize(model: model, groupSize: info.group_size, bits: info.bits, filter: { path, module in
            packed.contains(path) && module is Linear
        })

        // 2. Place every stored tensor by name.
        let stored = try Flux2WeightLoader.loadWeights(from: weightsURL)
        var updates: [String: MLXArray] = [:]
        var unknown: [String] = []
        let known = Dictionary(uniqueKeysWithValues: model.parameters().flattened().map { ($0.0, $0.1) })
        for (key, value) in stored {
            let name = modelName(forCheckpointName: key)
            if known[name] != nil { updates[name] = value } else { unknown.append(key) }
        }
        if !unknown.isEmpty {
            throw LoadError.mismatch("The picture model has \(unknown.count) tensors Satchel does not recognise, for example \(unknown.sorted().prefix(3).joined(separator: ", ")). It may be a different version.")
        }
        let missing = known.keys.filter { updates[$0] == nil }
        if !missing.isEmpty {
            throw LoadError.mismatch("The picture model is missing \(missing.count) values, for example \(missing.sorted().prefix(3).joined(separator: ", ")).")
        }
        _ = try model.update(parameters: ModuleParameters.unflattened(updates), verify: .shapeMismatch)
    }
}
