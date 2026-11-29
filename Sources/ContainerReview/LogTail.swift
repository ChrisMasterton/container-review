import Foundation

/// Keeps complete lines and any trailing partial line across pipe reads.
struct LogTail {
    let limit: Int
    private var lines: [Data] = []
    private var partialLine = Data()

    init(limit: Int) {
        self.limit = limit
    }

    var isEmpty: Bool { lines.isEmpty && partialLine.isEmpty }

    var text: String {
        var bytes = Data()
        for line in lines { bytes.append(line) }
        bytes.append(partialLine)
        return String(decoding: bytes, as: UTF8.self)
    }

    mutating func append(_ chunk: Data) {
        guard limit > 0 else { return }
        var lineStart = chunk.startIndex
        for newline in chunk.indices where chunk[newline] == 0x0A {
            let next = chunk.index(after: newline)
            partialLine.append(chunk[lineStart..<next])
            lines.append(partialLine)
            partialLine = Data()
            lineStart = next
        }
        partialLine.append(chunk[lineStart...])
        let extraLines = lines.count + (partialLine.isEmpty ? 0 : 1) - limit
        if extraLines > 0 { lines.removeFirst(extraLines) }
    }
}
