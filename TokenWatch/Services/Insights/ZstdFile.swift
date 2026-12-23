//
//  ZstdFile.swift
//  TokenWatch
//

import Foundation
import libzstd

/// Reads a `.zst` file from start to end. Codex compresses its session files after a while, and macOS
/// itself cannot open that format.
nonisolated final class ZstdFile {
    private let descriptor: Int32
    private let stream: OpaquePointer
    private let input: UnsafeMutableRawPointer
    private let inputCapacity = ZSTD_DStreamInSize()
    private var unread: ZSTD_inBuffer

    init?(descriptor: Int32) {
        guard let stream = ZSTD_createDStream() else { return nil }
        self.descriptor = descriptor
        self.stream = stream
        input = .allocate(byteCount: inputCapacity, alignment: 1)
        unread = ZSTD_inBuffer(src: input, size: 0, pos: 0)
    }

    deinit {
        ZSTD_freeDStream(stream)
        input.deallocate()
    }

    /// Like `read(2)`: the number of bytes, 0 at the end. A damaged file ends where the damage starts.
    func read(into buffer: UnsafeMutableRawPointer, capacity: Int) -> Int {
        var output = ZSTD_outBuffer(dst: buffer, size: capacity, pos: 0)
        while output.pos == 0 {
            if unread.pos == unread.size {
                let count = Darwin.read(descriptor, input, inputCapacity)
                guard count > 0 else { return 0 }
                unread = ZSTD_inBuffer(src: input, size: count, pos: 0)
            }
            guard ZSTD_isError(ZSTD_decompressStream(stream, &output, &unread)) == 0 else { return 0 }
        }
        return output.pos
    }
}
