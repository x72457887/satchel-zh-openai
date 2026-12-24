// satchel-draw — makes one picture (or several, one after another) with the Bonsai image model.
//
// Satchel starts this program and talks to it through its standard input and output:
//   in : one JSON request per line  {"id":"1","prompt":"...","width":768,"height":768,"steps":4,"seed":42,"out":"/path/pic.png"}
//   out: one JSON line per event    {"event":"loading","text":"..."}  {"event":"step","step":2,"total":4}
//                                   {"event":"done","id":"1","path":"..."}  {"event":"error","id":"1","text":"..."}
// Arguments: --model <Bonsai folder>  --mode low|high  [--once]
//   low  : for 8 GB Macs. The text encoder is freed before the picture is made, everything is unloaded afterwards,
//          and the picture is decoded in one go unless the request asks for "tiling":"careful" (small overlapping tiles,
//          which use less memory).
//   high : for 16 GB and more. Everything stays loaded between pictures.

import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import SatchelFlux2

nonisolated(unsafe) var outputLock = NSLock()

func emit(_ object: [String: Any]) {
    guard let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]),
          var line = String(data: data, encoding: .utf8) else { return }
    line += "\n"
    outputLock.lock()
    FileHandle.standardOutput.write(Data(line.utf8))
    outputLock.unlock()
}

func fail(_ text: String, id: String = "") -> Never {
    emit(["event": "error", "id": id, "text": text])
    exit(1)
}

struct Options: Sendable {
    var modelPath = ""
    var mode = "low"
    var once = false
}

func readOptions() -> Options {
    var options = Options()
    let args = CommandLine.arguments
    var index = 1
    while index < args.count {
        switch args[index] {
        case "--model": index += 1; if index < args.count { options.modelPath = args[index] }
        case "--mode": index += 1; if index < args.count { options.mode = args[index] }
        case "--once": options.once = true
        default: break
        }
        index += 1
    }
    return options
}

let options = readOptions()
let modelPath = options.modelPath
let mode = options.mode
let once = options.once
guard !modelPath.isEmpty else { fail("No model folder was given.") }
let modelURL = URL(fileURLWithPath: modelPath)

struct Request {
    let id: String
    let prompt: String
    let width: Int
    let height: Int
    let steps: Int
    let seed: UInt64?
    let out: String
    /// "off": the whole picture is decoded in one go (no seams). "careful": decoded in overlapping tiles, which needs less memory but can leave faint seams.
    let tiling: String
}

func parse(_ line: String) -> Request? {
    guard let data = line.data(using: .utf8),
          let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
          let prompt = object["prompt"] as? String, let out = object["out"] as? String else { return nil }
    func number(_ key: String, _ fallback: Int) -> Int {
        if let value = object[key] as? Int { return value }
        if let value = object[key] as? Double { return Int(value) }
        return fallback
    }
    let limit = mode == "low" ? 768 : 1024
    // sizes must be multiples of 16 for the model
    func snap(_ value: Int) -> Int { max(256, min(limit, (value / 16) * 16)) }
    let seed: UInt64? = (object["seed"] as? NSNumber).map { $0.uint64Value }
    return Request(id: (object["id"] as? String) ?? "", prompt: prompt,
                   width: snap(number("width", limit)), height: snap(number("height", limit)),
                   steps: max(1, min(8, number("steps", 4))), seed: seed, out: out,
                   tiling: (object["tiling"] as? String) == "careful" ? "careful" : "off")
}

func writePNG(_ image: CGImage, to path: String) throws {
    let url = URL(fileURLWithPath: path)
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        throw NSError(domain: "satchel-draw", code: 1, userInfo: [NSLocalizedDescriptionKey: "Could not create the picture file."])
    }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else {
        throw NSError(domain: "satchel-draw", code: 2, userInfo: [NSLocalizedDescriptionKey: "Could not save the picture file."])
    }
}

let pipeline = Flux2Pipeline(
    model: .klein4B,
    quantization: Flux2QuantizationConfig(textEncoder: .mlx4bit, transformer: .bf16),
    memoryOptimization: nil,
    vaeVariant: .standard,
    kleinEncoderPath: modelURL.appendingPathComponent("text_encoder-mlx-4bit"),
    bonsaiDirectory: modelURL
)
pipeline.keepTextEncoderLoaded = (mode == "high")
pipeline.vaeTiling = VAETilingConfig.disabled

emit(["event": "ready"])

func run(_ request: Request) async {
    emit(["event": "loading", "id": request.id, "text": "Starting the picture model…"])
    // Tiles of 48 (384 px) overlapping by 16 (128 px): bigger than before, so the joins are much less visible.
    pipeline.vaeTiling = request.tiling == "careful"
        ? VAETilingConfig(tileSize: 48, tileOverlap: 16, minTileThreshold: 64)
        : VAETilingConfig.disabled
    do {
        let image = try await pipeline.generateTextToImage(
            prompt: request.prompt,
            height: request.height,
            width: request.width,
            steps: request.steps,
            guidance: 1.0,
            seed: request.seed,
            onProgress: { step, total in emit(["event": "step", "id": request.id, "step": step, "total": total]) }
        )
        try writePNG(image, to: request.out)
        emit(["event": "done", "id": request.id, "path": request.out])
    } catch {
        emit(["event": "error", "id": request.id, "text": "\(error)"])
    }
    if mode == "low" { await pipeline.clearAll() }
}

while let line = readLine() {
    let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed.isEmpty { continue }
    if trimmed == "quit" { break }
    guard let request = parse(trimmed) else {
        emit(["event": "error", "id": "", "text": "The request was not understood."])
        continue
    }
    await run(request)
    if once { break }
}
await pipeline.clearAll()
