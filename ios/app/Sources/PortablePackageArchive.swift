//
//  PortablePackageArchive.swift
//  3ds2apple
//
//  Strict, streaming ZIP32 reader for 0.7.0 portable packages (.32a).
//
//  The save-data ZipArchiveReader is intentionally lenient (it skips macOS
//  junk and reads whole entries into memory). A portable package is untrusted
//  input that can carry a multi-hundred-MB GamePack and a multi-GB ROM, so it
//  gets its own reader:
//
//  - ZIP32 only: no ZIP64, no multi-disk, no encryption, no data descriptors
//    are required (central sizes are authoritative), stored (0) and raw
//    deflate (8) only;
//  - every entry name must be a safe relative ASCII path; duplicates (exact or
//    case-insensitive), directory entries, symlinks/special files, unknown
//    extra fields with ZIP64 markers and backslash/NUL/control characters are
//    rejected;
//  - entry payloads are streamed to disk while CRC-32 and SHA-256 are computed
//    incrementally, so memory stays bounded (a 256 KiB window) no matter how
//    large the ROM or GamePack is;
//  - per-entry and total size limits, a zip-bomb ratio guard and a free-space
//    check run before anything is written to the staging folder.
//

import Compression
import CryptoKit
import Foundation

/// Incremental CRC-32 (IEEE 802.3, polynomial 0xEDB88320).
struct PortableCRC32 {
    private static let table: [UInt32] = (0..<256).map { index in
        var value = UInt32(index)
        for _ in 0..<8 {
            value = (value & 1) != 0 ? (0xEDB8_8320 ^ (value >> 1)) : (value >> 1)
        }
        return value
    }

    private var crc: UInt32 = 0xFFFF_FFFF

    mutating func update(_ data: Data) {
        data.withUnsafeBytes { raw in
            update(raw)
        }
    }

    mutating func update(_ buffer: UnsafeRawBufferPointer) {
        for byte in buffer {
            crc = Self.table[Int((crc ^ UInt32(byte)) & 0xFF)] ^ (crc >> 8)
        }
    }

    mutating func finalize() -> UInt32 {
        crc ^ 0xFFFF_FFFF
    }
}

/// One central-directory entry of a portable archive.
struct PortableArchiveEntry: Hashable {
    let name: String
    let nameBytes: Data
    let method: UInt16
    let crc32: UInt32
    let compressedSize: UInt64
    let uncompressedSize: UInt64
    let localOffset: UInt64
    let externalAttributes: UInt32
}

/// Result of streaming one entry out of a portable archive.
struct PortableExtractedEntry {
    let name: String
    let bytes: UInt64
    let sha256: String
}

/// Strict ZIP32 reader for .32a packages. All methods are synchronous and must
/// be called from the importer's background queue (one reader at a time).
final class PortableArchiveReader {
    let url: URL
    let fileSize: UInt64
    let entries: [PortableArchiveEntry]
    private let handle: FileHandle
    private let centralDirectoryOffset: UInt64
    private let centralDirectorySize: UInt64

    /// Parses and validates the archive structure (central directory, entry
    /// names, flags, methods, limits). No payload is extracted yet.
    init(url: URL) throws {
        self.url = url
        let fileManager = FileManager.default
        var isDir: ObjCBool = false
        guard fileManager.fileExists(atPath: url.path, isDirectory: &isDir), !isDir.boolValue else {
            throw GameImportError.invalidArchive("the package is not a regular file")
        }
        let values: URLResourceValues
        do {
            values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        } catch {
            throw GameImportError.invalidArchive("the package could not be read")
        }
        guard values.isRegularFile == true, values.isSymbolicLink != true else {
            throw GameImportError.invalidArchive("the package is not a regular file")
        }
        let size = UInt64(max(values.fileSize ?? 0, 0))
        guard size >= 22 else {
            throw GameImportError.invalidArchive("the file is too small to be a ZIP archive")
        }
        guard size <= PortablePackageConstants.maxArchiveBytes else {
            throw GameImportError.unsafeArchive("the archive exceeds the ZIP32 size limit")
        }
        self.fileSize = size
        let handle: FileHandle
        do {
            handle = try FileHandle(forReadingFrom: url)
        } catch {
            throw GameImportError.invalidArchive("the package could not be opened")
        }
        self.handle = handle

        // End of central directory: at the end of the file, optionally followed
        // by a comment of at most 65535 bytes.
        let tailSize = Int(min(size, UInt64(22 + 0xFFFF)))
        let tailStart = size - UInt64(tailSize)
        let tail: Data
        do {
            tail = try Self.readBytes(handle: handle, offset: tailStart, count: tailSize, fileSize: size)
        } catch {
            throw GameImportError.invalidArchive("the archive could not be read")
        }
        guard let eocd = Self.findEndOfCentralDirectory(in: tail) else {
            throw GameImportError.invalidArchive("the file is not a ZIP archive")
        }
        let eocdAbsolute = tailStart + UInt64(eocd)
        // ZIP64 EOCD locator sits immediately before the classic EOCD.
        if eocd >= 20, Self.u32(tail, eocd - 20) == 0x0706_4B50 {
            throw GameImportError.invalidArchive("ZIP64 archives are not supported")
        }
        let diskNumber = Self.u16(tail, eocd + 4)
        let cdDisk = Self.u16(tail, eocd + 6)
        let entriesOnDisk = Self.u16(tail, eocd + 8)
        let entriesTotal = Self.u16(tail, eocd + 10)
        let cdSize = UInt64(Self.u32(tail, eocd + 12))
        let cdOffset = UInt64(Self.u32(tail, eocd + 16))
        guard diskNumber == 0, cdDisk == 0 else {
            throw GameImportError.invalidArchive("multi-disk ZIP archives are not supported")
        }
        guard entriesOnDisk == entriesTotal else {
            throw GameImportError.invalidArchive("multi-disk ZIP archives are not supported")
        }
        guard entriesTotal != 0xFFFF, cdSize != 0xFFFF_FFFF, cdOffset != 0xFFFF_FFFF else {
            throw GameImportError.invalidArchive("ZIP64 archives are not supported")
        }
        guard entriesTotal > 0 else {
            throw GameImportError.invalidArchive("the archive is empty")
        }
        guard Int(entriesTotal) <= PortablePackageConstants.maxEntries else {
            throw GameImportError.unsafeArchive("the archive has too many entries")
        }
        guard cdSize <= 32 * 1024 * 1024, cdOffset <= eocdAbsolute,
              cdSize <= eocdAbsolute - cdOffset else {
            throw GameImportError.invalidArchive("the ZIP central directory is damaged")
        }
        self.centralDirectoryOffset = cdOffset
        self.centralDirectorySize = cdSize
        let central: Data
        do {
            central = try Self.readBytes(handle: handle, offset: cdOffset, count: Int(cdSize), fileSize: size)
        } catch {
            throw GameImportError.invalidArchive("the ZIP central directory could not be read")
        }

        var parsed: [PortableArchiveEntry] = []
        var position = 0
        var namesExact: Set<String> = []
        var namesLowered: Set<String> = []
        var declaredTotal: UInt64 = 0
        for _ in 0..<Int(entriesTotal) {
            guard position + 46 <= central.count, Self.u32(central, position) == 0x0201_4B50 else {
                throw GameImportError.invalidArchive("the ZIP central directory is damaged")
            }
            let flags = Self.u16(central, position + 8)
            let method = Self.u16(central, position + 10)
            let crc = Self.u32(central, position + 16)
            let compressed = UInt64(Self.u32(central, position + 20))
            let uncompressed = UInt64(Self.u32(central, position + 24))
            let nameLength = Int(Self.u16(central, position + 28))
            let extraLength = Int(Self.u16(central, position + 30))
            let commentLength = Int(Self.u16(central, position + 32))
            let diskStart = Self.u16(central, position + 34)
            let externalAttributes = Self.u32(central, position + 38)
            let localOffset = UInt64(Self.u32(central, position + 42))
            let recordLength = 46 + nameLength + extraLength + commentLength
            guard nameLength > 0, position + recordLength <= central.count else {
                throw GameImportError.invalidArchive("the ZIP central directory is damaged")
            }
            if flags & 0x0001 != 0 || flags & 0x0040 != 0 || flags & 0x2000 != 0 {
                throw GameImportError.invalidArchive("encrypted ZIP archives are not supported")
            }
            if flags & 0x0020 != 0 {
                throw GameImportError.invalidArchive("patched ZIP entries are not supported")
            }
            guard diskStart == 0 else {
                throw GameImportError.invalidArchive("multi-disk ZIP archives are not supported")
            }
            guard compressed != 0xFFFF_FFFF, uncompressed != 0xFFFF_FFFF, localOffset != 0xFFFF_FFFF else {
                throw GameImportError.invalidArchive("ZIP64 archives are not supported")
            }
            guard method == 0 || method == 8 else {
                throw GameImportError.invalidArchive("the archive uses a compression method this app cannot read")
            }
            let nameData = central.subdata(in: (central.startIndex + position + 46)
                                           ..< (central.startIndex + position + 46 + nameLength))
            guard let name = String(data: nameData, encoding: .utf8) else {
                throw GameImportError.unsafeArchive("the archive contains an entry with an invalid name")
            }
            guard PortablePackageRules.isSafeArchiveEntryName(name) else {
                throw GameImportError.unsafeArchive("the archive contains an unsafe entry name")
            }
            if name == "__MACOSX" || name.hasPrefix("__MACOSX/") {
                throw GameImportError.unsafeArchive("the archive contains macOS metadata entries")
            }
            // Reject ZIP64 extra fields even when the 32-bit sentinels are unused.
            let extraStart = position + 46 + nameLength
            if Self.extraContainsZIP64(central, offset: extraStart, length: extraLength) {
                throw GameImportError.invalidArchive("ZIP64 archives are not supported")
            }
            // Symlinks and special files: the upper 16 bits are the Unix mode.
            let mode = (externalAttributes >> 16) & 0xFFFF
            if mode != 0 {
                let fileType = mode & 0xF000
                if fileType == 0xA000 {
                    throw GameImportError.unsafeArchive("the archive contains a symbolic link entry")
                }
                if fileType != 0 && fileType != 0x8000 {
                    throw GameImportError.unsafeArchive("the archive contains a non-regular file entry")
                }
            }
            guard !Self.compressedSizeIsZeroWithUncompressed(compressed: compressed, uncompressed: uncompressed, method: method) else {
                // Stored entries must have equal sizes; a zero compressed size
                // with a non-empty payload is damaged too.
                throw GameImportError.invalidArchive("the ZIP entry header is damaged")
            }
            guard namesExact.insert(name).inserted, namesLowered.insert(name.lowercased()).inserted else {
                throw GameImportError.unsafeArchive("the archive contains duplicate entry names")
            }
            guard uncompressed <= PortablePackageConstants.maxTotalUncompressedBytes - declaredTotal else {
                throw GameImportError.unsafeArchive("the archive expands beyond the ZIP32 size limit")
            }
            declaredTotal += uncompressed
            // Zip-bomb ratio guard: real ROMs/packs/CIA data barely expand.
            if method == 8, uncompressed >= PortablePackageConstants.bombRatioMinimumUncompressed {
                let compressedFloor = max(compressed, 1)
                if uncompressed / compressedFloor > PortablePackageConstants.bombRatioThreshold {
                    throw GameImportError.unsafeArchive("the archive has a suspicious compression ratio")
                }
            }
            parsed.append(PortableArchiveEntry(
                name: name,
                nameBytes: nameData,
                method: method,
                crc32: crc,
                compressedSize: compressed,
                uncompressedSize: uncompressed,
                localOffset: localOffset,
                externalAttributes: externalAttributes
            ))
            position += recordLength
        }
        guard position <= central.count else {
            throw GameImportError.invalidArchive("the ZIP central directory is damaged")
        }
        guard declaredTotal <= PortablePackageConstants.maxTotalUncompressedBytes else {
            throw GameImportError.unsafeArchive("the archive expands beyond the ZIP32 size limit")
        }
        self.entries = parsed
        // Validate each local header once up front (cheap; a few dozen seeks).
        for entry in parsed {
            try validateLocalHeader(for: entry)
        }
    }

    deinit {
        try? handle.close()
    }

    // MARK: - Queries

    func entry(named name: String) -> PortableArchiveEntry? {
        entries.first { $0.name == name }
    }

    var entryNames: [String] { entries.map(\.name) }

    /// Reads a small entry fully into memory (manifest / GameInfo / cover).
    func readEntryData(_ entry: PortableArchiveEntry,
                       maxBytes: UInt64,
                       expectedUncompressed: UInt64? = nil) throws -> Data {
        let expected = expectedUncompressed ?? entry.uncompressedSize
        guard expected <= maxBytes else {
            throw GameImportError.unsafeArchive("an archive entry exceeds its size limit")
        }
        var output = Data()
        output.reserveCapacity(Int(min(expected, 16 * 1024 * 1024)))
        try streamEntry(entry, expectedUncompressed: expected, maxBytes: maxBytes) { chunk in
            output.append(contentsOf: chunk)
        }
        guard UInt64(output.count) == expected else {
            throw GameImportError.invalidArchive("the ZIP entry size does not match its header")
        }
        return output
    }

    /// Streams one entry into a file inside the staging folder, computing its
    /// SHA-256 and CRC-32 incrementally. The file is removed again on failure.
    @discardableResult
    func extractEntry(_ entry: PortableArchiveEntry,
                      to targetURL: URL,
                      maxBytes: UInt64,
                      expectedUncompressed: UInt64? = nil) throws -> PortableExtractedEntry {
        let expected = expectedUncompressed ?? entry.uncompressedSize
        guard expected <= maxBytes else {
            throw GameImportError.unsafeArchive("an archive entry exceeds its size limit")
        }
        let fileManager = FileManager.default
        let directory = targetURL.deletingLastPathComponent()
        do {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch {
            throw GameImportError.ioError("could not create the staging folder")
        }
        try? fileManager.removeItem(at: targetURL)
        guard fileManager.createFile(atPath: targetURL.path, contents: nil) else {
            throw GameImportError.ioError("could not create a staging file")
        }
        let writer: FileHandle
        do {
            writer = try FileHandle(forWritingTo: targetURL)
        } catch {
            try? fileManager.removeItem(at: targetURL)
            throw GameImportError.ioError("could not open a staging file")
        }
        var hasher = SHA256()
        var written: UInt64 = 0
        do {
            try streamEntry(entry, expectedUncompressed: expected, maxBytes: maxBytes) { chunk in
                let data: Data
                if let base = chunk.baseAddress, chunk.count > 0 {
                    data = Data(bytes: base, count: chunk.count)
                } else {
                    data = Data()
                }
                try writer.write(contentsOf: data)
                hasher.update(data: data)
                written += UInt64(data.count)
            }
            try writer.close()
        } catch {
            try? writer.close()
            try? fileManager.removeItem(at: targetURL)
            throw error
        }
        guard written == expected else {
            try? fileManager.removeItem(at: targetURL)
            throw GameImportError.invalidArchive("the ZIP entry size does not match its header")
        }
        let digest = hasher.finalize().map { String(format: "%02x", $0) }.joined()
        return PortableExtractedEntry(name: entry.name, bytes: written, sha256: digest)
    }

    // MARK: - Streaming

    /// Streams the entry payload through CRC-32 and to onChunk. Verifies the
    /// uncompressed size, the declared maximum and the CRC-32.
    private func streamEntry(_ entry: PortableArchiveEntry,
                             expectedUncompressed: UInt64,
                             maxBytes: UInt64,
                             onChunk: @escaping (UnsafeRawBufferPointer) throws -> Void) throws {
        let local = try locateData(entry)
        var crc = PortableCRC32()
        var written: UInt64 = 0
        let deliver: (UnsafeRawBufferPointer) throws -> Void = { chunk in
            written += UInt64(chunk.count)
            if written > maxBytes || written > expectedUncompressed {
                throw GameImportError.unsafeArchive("an archive entry expands beyond its declared size")
            }
            crc.update(chunk)
            try onChunk(chunk)
        }
        switch entry.method {
        case 0:
            guard entry.compressedSize == expectedUncompressed else {
                throw GameImportError.invalidArchive("the ZIP entry header is damaged")
            }
            var remaining = entry.compressedSize
            var offset = local
            let window = 256 * 1024
            while remaining > 0 {
                let count = Int(min(UInt64(window), remaining))
                let chunk: Data
                do {
                    chunk = try Self.readBytes(handle: handle, offset: offset, count: count, fileSize: fileSize)
                } catch {
                    throw GameImportError.invalidArchive("the ZIP entry data is truncated")
                }
                try chunk.withUnsafeBytes { raw in
                    try deliver(raw)
                }
                offset += UInt64(count)
                remaining -= UInt64(count)
            }
        case 8:
            try inflateStream(offset: local,
                              compressedSize: entry.compressedSize,
                              expectedUncompressed: expectedUncompressed,
                              maxBytes: maxBytes,
                              onChunk: deliver)
        default:
            throw GameImportError.invalidArchive("the archive uses a compression method this app cannot read")
        }
        guard written == expectedUncompressed else {
            throw GameImportError.invalidArchive("the ZIP entry size does not match its header")
        }
        guard crc.finalize() == entry.crc32 else {
            throw GameImportError.invalidArchive("the ZIP entry checksum does not match")
        }
    }

    private func inflateStream(offset: UInt64,
                               compressedSize: UInt64,
                               expectedUncompressed: UInt64,
                               maxBytes: UInt64,
                               onChunk: @escaping (UnsafeRawBufferPointer) throws -> Void) throws {
        // C structs have no zero-argument initializer in Swift; the
        // compression_stream_init call below overwrites every field. Non-nil
        // placeholder pointers satisfy the imported non-optional pointer types.
        var stream = compression_stream(
            dst_ptr: UnsafeMutablePointer<UInt8>(bitPattern: 1)!,
            dst_size: 0,
            src_ptr: UnsafePointer<UInt8>(bitPattern: 1)!,
            src_size: 0,
            state: nil)
        guard compression_stream_init(&stream, COMPRESSION_STREAM_DECODE, COMPRESSION_ZLIB) == COMPRESSION_STATUS_OK else {
            throw GameImportError.invalidArchive("could not start decompression")
        }
        defer { compression_stream_destroy(&stream) }
        let window = 256 * 1024
        let source = UnsafeMutablePointer<UInt8>.allocate(capacity: window)
        let destination = UnsafeMutablePointer<UInt8>.allocate(capacity: window)
        defer {
            source.deallocate()
            destination.deallocate()
        }
        var remainingInput = compressedSize
        var inputOffset = offset
        var produced: UInt64 = 0
        var finished = false
        while !finished {
            let toRead = Int(min(UInt64(window), remainingInput))
            var got = 0
            if toRead > 0 {
                let chunk: Data
                do {
                    chunk = try Self.readBytes(handle: handle, offset: inputOffset, count: toRead, fileSize: fileSize)
                } catch {
                    throw GameImportError.invalidArchive("the ZIP entry data is truncated")
                }
                chunk.withUnsafeBytes { raw in
                    if let base = raw.bindMemory(to: UInt8.self).baseAddress {
                        source.update(from: base, count: toRead)
                    }
                }
                got = toRead
                inputOffset += UInt64(toRead)
                remainingInput -= UInt64(toRead)
            }
            stream.src_ptr = UnsafePointer(source)
            stream.src_size = got
            let finalInput = remainingInput == 0
            var innerDone = false
            while !innerDone {
                stream.dst_ptr = destination
                stream.dst_size = window
                let flags: Int32 = finalInput ? Int32(COMPRESSION_STREAM_FINALIZE.rawValue) : 0
                let status = compression_stream_process(&stream, flags)
                let count = window - stream.dst_size
                if count > 0 {
                    produced += UInt64(count)
                    if produced > expectedUncompressed || produced > maxBytes {
                        throw GameImportError.unsafeArchive("an archive entry expands beyond its declared size")
                    }
                    try onChunk(UnsafeRawBufferPointer(start: destination, count: count))
                }
                if status == COMPRESSION_STATUS_END {
                    finished = true
                    innerDone = true
                } else if status == COMPRESSION_STATUS_ERROR {
                    throw GameImportError.invalidArchive("the ZIP entry could not be decompressed")
                } else {
                    // COMPRESSION_STATUS_OK: need more input or more output room.
                    if stream.src_size == 0 {
                        if count == 0 {
                            if finalInput {
                                throw GameImportError.invalidArchive("the ZIP entry data is truncated")
                            }
                            innerDone = true
                        }
                    }
                }
            }
        }
        guard produced == expectedUncompressed else {
            throw GameImportError.invalidArchive("the ZIP entry size does not match its header")
        }
    }

    // MARK: - Local headers

    private func validateLocalHeader(for entry: PortableArchiveEntry) throws {
        _ = try locateData(entry)
    }

    /// Validates the local file header and returns the payload's file offset.
    private func locateData(_ entry: PortableArchiveEntry) throws -> UInt64 {
        guard entry.localOffset + 30 <= fileSize else {
            throw GameImportError.invalidArchive("the ZIP local header is truncated")
        }
        let header: Data
        do {
            header = try Self.readBytes(handle: handle, offset: entry.localOffset, count: 30, fileSize: fileSize)
        } catch {
            throw GameImportError.invalidArchive("the ZIP local header is truncated")
        }
        guard Self.u32(header, 0) == 0x0403_4B50 else {
            throw GameImportError.invalidArchive("the ZIP local header is damaged")
        }
        let nameLength = UInt64(Self.u16(header, 26))
        let extraLength = UInt64(Self.u16(header, 28))
        let dataOffset = entry.localOffset + 30 + nameLength + extraLength
        guard dataOffset <= fileSize, entry.compressedSize <= fileSize - dataOffset else {
            throw GameImportError.invalidArchive("the ZIP entry data is truncated")
        }
        guard dataOffset + entry.compressedSize <= centralDirectoryOffset else {
            throw GameImportError.invalidArchive("the ZIP entry overlaps the central directory")
        }
        guard nameLength == UInt64(entry.nameBytes.count), nameLength <= 256 else {
            throw GameImportError.invalidArchive("the ZIP local header name does not match the central directory")
        }
        let localName: Data
        do {
            localName = try Self.readBytes(handle: handle,
                                           offset: entry.localOffset + 30,
                                           count: Int(nameLength),
                                           fileSize: fileSize)
        } catch {
            throw GameImportError.invalidArchive("the ZIP local header is truncated")
        }
        guard localName == entry.nameBytes else {
            throw GameImportError.invalidArchive("the ZIP local header name does not match the central directory")
        }
        return dataOffset
    }

    // MARK: - Byte helpers

    private static func compressedSizeIsZeroWithUncompressed(compressed: UInt64, uncompressed: UInt64, method: UInt16) -> Bool {
        // A stored entry must have equal sizes; deflate can legitimately encode
        // a non-empty payload with a zero compressed size only when the payload
        // is empty. Treat compressed == 0 && uncompressed > 0 as damaged.
        method == 0 && compressed != uncompressed || (compressed == 0 && uncompressed > 0)
    }

    private static func extraContainsZIP64(_ data: Data, offset: Int, length: Int) -> Bool {
        guard offset >= 0, length >= 0, offset + length <= data.count else { return false }
        var position = offset
        let end = offset + length
        while position + 4 <= end {
            let id = u16(data, position)
            let size = Int(u16(data, position + 2))
            if id == 0x0001 { return true }
            position += 4 + size
        }
        return false
    }

    private static func findEndOfCentralDirectory(in tail: Data) -> Int? {
        guard tail.count >= 22 else { return nil }
        var index = tail.count - 22
        while index >= 0 {
            if u32(tail, index) == 0x0605_4B50 {
                let commentLength = Int(u16(tail, index + 20))
                if index + 22 + commentLength == tail.count {
                    return index
                }
            }
            index -= 1
        }
        return nil
    }

    private static func readBytes(handle: FileHandle, offset: UInt64, count: Int, fileSize: UInt64) throws -> Data {
        guard count >= 0, offset <= fileSize, UInt64(count) <= fileSize - offset else {
            throw GameImportError.invalidArchive("the archive is truncated")
        }
        if count == 0 { return Data() }
        do {
            try handle.seek(toOffset: offset)
            guard let data = try handle.read(upToCount: count), data.count == count else {
                throw GameImportError.invalidArchive("the archive is truncated")
            }
            return data
        } catch let error as GameImportError {
            throw error
        } catch {
            throw GameImportError.ioError("the archive could not be read")
        }
    }

    private static func u16(_ data: Data, _ offset: Int) -> UInt16 {
        let base = data.startIndex + offset
        return UInt16(data[base]) | (UInt16(data[base + 1]) << 8)
    }

    private static func u32(_ data: Data, _ offset: Int) -> UInt32 {
        let base = data.startIndex + offset
        return UInt32(data[base])
            | (UInt32(data[base + 1]) << 8)
            | (UInt32(data[base + 2]) << 16)
            | (UInt32(data[base + 3]) << 24)
    }
}

// MARK: - Disk space

enum PortableDiskSpace {
    /// Free bytes on the volume holding url (important-usage capacity first,
    /// plain capacity as the fallback). nil when the system does not report it.
    static func availableBytes(at url: URL) -> UInt64? {
        if let values = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]),
           let capacity = values.volumeAvailableCapacityForImportantUsage, capacity > 0 {
            return UInt64(capacity)
        }
        if let values = try? url.resourceValues(forKeys: [.volumeAvailableCapacityKey]),
           let capacity = values.volumeAvailableCapacity, capacity > 0 {
            return UInt64(capacity)
        }
        return nil
    }
}
