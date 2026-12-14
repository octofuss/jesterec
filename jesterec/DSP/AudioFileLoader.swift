import AVFoundation

/// Reads any audio file macOS can decode (WAV, MP3, AAC…) into stereo Float32 arrays.
enum AudioFileLoader {
    static func load(_ url: URL) throws -> (channels: [[Float]], sampleRate: Double) {
        let file = try AVAudioFile(forReading: url, commonFormat: .pcmFormatFloat32, interleaved: false)
        let format = file.processingFormat
        let frames = AVAudioFrameCount(file.length)
        guard frames > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else {
            throw JError("That file is empty.")
        }
        try file.read(into: buffer)
        let n = Int(buffer.frameLength)
        let chans = Int(format.channelCount)
        guard let data = buffer.floatChannelData, chans > 0 else { throw JError("Couldn’t read that audio file.") }
        let left = Array(UnsafeBufferPointer(start: data[0], count: n))
        let right = chans > 1 ? Array(UnsafeBufferPointer(start: data[1], count: n)) : left
        return ([left, right], format.sampleRate)
    }
}
