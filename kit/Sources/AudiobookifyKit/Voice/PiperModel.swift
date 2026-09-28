import Foundation
import OnnxRuntimeBindings

/// One Piper voice model, run with onnxruntime exactly as piper/voice.py runs it.
final class PiperModel {
    private let env: ORTEnv
    private let session: ORTSession
    private let config: VoiceConfig

    init(modelURL: URL, config: VoiceConfig, threads: Int) throws {
        self.config = config
        env = try ORTEnv(loggingLevel: .warning)
        let options = try ORTSessionOptions()
        try options.setIntraOpNumThreads(Int32(threads))
        session = try ORTSession(env: env, modelPath: modelURL.path, sessionOptions: options)
    }

    /// Raw samples for one sentence's ids, before normalising.
    func samples(ids: [Int], lengthScale: Float) throws -> [Float] {
        var input = ids.map(Int64.init)
        var lengths = [Int64(ids.count)]
        var scales: [Float] = [config.noiseScale, lengthScale, config.noiseW]

        let inputs: [String: ORTValue] = [
            "input": try tensor(&input, .int64, shape: [1, ids.count]),
            "input_lengths": try tensor(&lengths, .int64, shape: [1]),
            "scales": try tensor(&scales, .float, shape: [3]),
        ]
        let outputs = try session.run(withInputs: inputs, outputNames: ["output"], runOptions: nil)
        guard let output = outputs["output"] else { return [] }
        let data = try output.tensorData() as Data
        return data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
    }

    private func tensor<T>(_ values: inout [T], _ type: ORTTensorElementDataType,
                           shape: [Int]) throws -> ORTValue {
        let data = values.withUnsafeMutableBytes { NSMutableData(bytes: $0.baseAddress!, length: $0.count) }
        return try ORTValue(tensorData: data, elementType: type, shape: shape.map { NSNumber(value: $0) })
    }
}
