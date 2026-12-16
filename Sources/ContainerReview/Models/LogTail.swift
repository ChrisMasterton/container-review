import Foundation

/// The snapshot reader and live follower share the same limits. Keep the end
/// of a long line so recent output is visible even without a final newline.
struct LogTail {
    let limit: Int
    let byteLimit: Int
    let lineByteLimit: Int

    private var lines: [Data] = []
    private var partialLine = Data()
    private var completeBytes = 0
    private var truncated = false

    init(limit: Int, byteLimit: Int = 1_048_576, lineByteLimit: Int = 65_536) {
        self.limit = limit
        self.byteLimit = byteLimit
        self.lineByteLimit = min(lineByteLimit, byteLimit)
    }

    var text: String {
        var bytes = Data()
        bytes.reserveCapacity(completeBytes + partialLine.count)
        for line in lines { bytes.append(line) }
        bytes.append(partialLine)
        let marker = truncated ? "[Log truncated to fit size limits]\n" : ""
        return marker + String(decoding: bytes, as: UTF8.self)
    }

    mutating func append(_ chunk: Data) {
        guard limit > 0, !chunk.isEmpty else { return }
        var start = chunk.startIndex
        while start < chunk.endIndex {
            let newline = chunk[start...].firstIndex(of: 0x0A)
            let end = newline.map { chunk.index(after: $0) } ?? chunk.endIndex
            let segment = chunk[start..<end]
            let excess = partialLine.count + segment.count - lineByteLimit
            if excess > 0 {
                truncated = true
                partialLine.removeFirst(min(excess, partialLine.count))
            }
            partialLine.append(segment.suffix(lineByteLimit))
            if newline != nil {
                completeBytes += partialLine.count
                lines.append(partialLine)
                partialLine = Data()
            }
            start = end
        }

        let allowedLines = limit - (partialLine.isEmpty ? 0 : 1)
        var drop = 0
        while lines.count - drop > allowedLines || completeBytes + partialLine.count > byteLimit {
            if lines.count - drop <= allowedLines { truncated = true }
            completeBytes -= lines[drop].count
            drop += 1
        }
        if drop > 0 { lines.removeFirst(drop) }
    }
}
