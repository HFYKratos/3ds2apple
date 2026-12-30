//
//  PackStream.swift
//  3ds2apple 0.7.0 v2 - streaming / chunked on-device pack signer (M1).
//
//  Same CodeDirectory / CMS / entitlement layout as M1 OnDeviceSelfSigner.sign,
//  but file-in/file-out with 4 MiB chunks + 16 KiB page hashing so 300 MB packs
//  stay well under the 500 MB RSS ceiling (M1 in-memory 524 MB measured 3.0 GiB).
//
//  Public production entry is PackSigner.signFile(jobID:) (job bound; only a
//  job id crosses the API). This file exposes the internal streaming core.
//
import Foundation
import CryptoKit

struct StreamingSignOptions {
    var chunkBytes: Int = 4 * 1024 * 1024
    var verifyAfterSign: Bool = true
    var reserveBytes: UInt64 = 64 * 1024 * 1024
}

struct StreamingSignResult: Equatable {
    let signedBytes: UInt64
    let unsignedBytes: UInt64
    let unsignedSHA256: String
    let signedSHA256: String
    let codeDirectorySHA256: String
    let certificateSHA256: String
    let certificateSerial: String
    let teamID: String
    let appBundleID: String
    let applicationIdentifier: String
    let signingTime: Date
    let signatureBytes: UInt64
}

enum PackStreamSigner {
    static let pageSize = 1 << 14
    static let codeDirectoryMagic: UInt32 = 0xFADE_0C02
    static let codeDirectoryVersion: UInt32 = 0x20400
    static let codeDirectoryHeaderSize = 88
    static let specialSlots = 7
    static let maxLoadCommandBytes = 256 * 1024

    /// Streams draftURL -> outputURL atomically. The draft must be a thin arm64
    /// MH_DYLIB that already carries LC_CODE_SIGNATURE + __LINKEDIT (draft slot);
    /// an existing CMS/developer signature is rejected (draft-invalid).
    static func signStream(draftURL: URL, outputURL: URL,
                           identity: DeviceSigningIdentity, profile: DeviceProfileInfo,
                           bundleId: String,
                           wwdrG3DER: Data, appleRootDER: Data,
                           signingTime: Date = Date(),
                           options: StreamingSignOptions = .init(),
                           progress: ((_ bytesDone: UInt64, _ bytesTotal: UInt64) -> Void)? = nil,
                           isCancelled: (() -> Bool)? = nil) throws -> StreamingSignResult {
        let fm = FileManager.default
        // --- profile + target validation (fail closed, before any key use) ---
        do {
            try DeviceSigningProfile.validate(identity: identity, profile: profile)
            try DeviceSigningProfile.validateTarget(bundleId: bundleId, teamId: profile.teamID, profile: profile)
        } catch { throw SigningError.map(error) }
        guard wwdrG3DER.count > 0, appleRootDER.count > 0 else { throw SigningError.signFailed }
        guard options.chunkBytes >= pageSize, options.chunkBytes % pageSize == 0 else { throw SigningError.signFailed }

        // --- input metadata ---
        let values: URLResourceValues
        do { values = try draftURL.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey]) }
        catch { throw SigningError.signingIOError }
        guard values.isRegularFile == true, values.isSymbolicLink != true, let fileSizeInt = values.fileSize, fileSizeInt >= 32 else {
            throw SigningError.draftInvalid
        }
        let fileSize = UInt64(fileSizeInt)
        guard fileSize <= PortableV4Constants.maxPackBytes else { throw SigningError.draftInvalid }

        let reader: FileHandle
        do { reader = try FileHandle(forReadingFrom: draftURL) } catch { throw SigningError.signingIOError }
        defer { try? reader.close() }

        let prefixLimit = Int(min(fileSize, UInt64(maxLoadCommandBytes)))
        let prefixData: Data
        do {
            guard let data = try reader.read(upToCount: prefixLimit), data.count == prefixLimit else { throw SigningError.draftInvalid }
            prefixData = data
        } catch let error as SigningError { throw error } catch { throw SigningError.signingIOError }
        var prefix = [UInt8](prefixData)
        let header = try parseHeader(prefix: prefix, fileSize: fileSize)
        let limit = header.limit
        guard limit >= 32, limit <= fileSize else { throw SigningError.draftInvalid }
        // Draft gate: an existing CMS / developer signature means this is not a draft.
        try rejectExistingCMS(reader: reader, fileSize: fileSize, limit: limit)

        // --- constants identical to M1 ---
        let appId = profile.teamID + "." + bundleId
        let requirements: [UInt8] = [0xFA, 0xDE, 0x0C, 0x01, 0x00, 0x00, 0x00, 0x0C, 0x00, 0x00, 0x00, 0x00]
        let reqHash = OnDeviceSelfSigner.sha256(requirements)
        let (xmlBlob, derBlob) = OnDeviceSelfSigner.entitlementsBlobs(appId: appId, teamId: profile.teamID)
        let entHash = OnDeviceSelfSigner.sha256(xmlBlob)
        let derEntHash = OnDeviceSelfSigner.sha256(derBlob)
        let timestamp = OnDeviceSelfSigner.utcTimestamp(signingTime)
        let leaf = [UInt8](identity.certificateDER)
        let chain = leaf + [UInt8](wwdrG3DER) + [UInt8](appleRootDER)
        let pageCount = (limit + UInt64(pageSize) - 1) / UInt64(pageSize)
        let identifier = bundleId
        let team = profile.teamID

        // --- pass 0: exact-size estimate (CD size is fixed; CMS size fixed for RSA PKCS1v15) ---
        let emptyHashes = [UInt8](repeating: 0, count: Int(pageCount) * 32)
        let estimateCD = buildCodeDirectory(pageHashes: emptyHashes, pageCount: Int(pageCount), limit: Int(limit), identifier: identifier, team: team, requirementsHash: reqHash, entitlementsHash: entHash, derEntitlementsHash: derEntHash, execBase: header.textFileOffset, execLimit: header.textFileSize, execFlags: 0)
        let dummyCMS: [UInt8]
        do { dummyCMS = try OnDeviceSelfSigner.buildCMS(codeDirectoryHash: [UInt8](repeating: 0, count: 32), identity: identity, leaf: leaf, chain: chain, timestamp: timestamp) }
        catch { throw SigningError.map(error) }
        let baseNeed = 12 + 5 * 8 + estimateCD.count + requirements.count + xmlBlob.count + derBlob.count + dummyCMS.count + 8
        let estimate = (baseNeed + 1024 + 15) & ~15
        guard estimate >= baseNeed else { throw SigningError.signFailed }

        // --- patch the load-command bytes that live in the code region ---
        guard header.signatureCommand >= 0, header.linkeditCommand >= 0,
              header.signatureCommand + 16 <= prefix.count,
              header.linkeditCommand + 56 <= prefix.count else { throw SigningError.draftInvalid }
        OnDeviceSelfSigner.writeLE32(&prefix, header.signatureCommand + 12, UInt32(estimate))
        let filesize = limit + UInt64(estimate) - header.linkeditFileOffset
        OnDeviceSelfSigner.writeLE64(&prefix, header.linkeditCommand + 48, filesize)
        let vmsize = (filesize + UInt64(pageSize) - 1) & ~UInt64(pageSize - 1)
        OnDeviceSelfSigner.writeLE64(&prefix, header.linkeditCommand + 32, vmsize)

        // --- space check ---
        let reserve = options.reserveBytes
        if let capacity = try? outputURL.deletingLastPathComponent().resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage,
           capacity > 0, UInt64(capacity) < UInt64(estimate) + reserve {
            throw SigningError.signingNoSpace
        }

        // --- streaming write to a private staging file ---
        do { try reader.seek(toOffset: 0) } catch { throw SigningError.signingIOError }
        let staging = outputURL.deletingLastPathComponent().appendingPathComponent(".staging-sign-\(UUID().uuidString).dylib")
        try? fm.removeItem(at: staging)
        guard fm.createFile(atPath: staging.path, contents: nil, attributes: [.posixPermissions: 0o600]) else { throw SigningError.signingIOError }
        let writer: FileHandle
        do { writer = try FileHandle(forWritingTo: staging) } catch { try? fm.removeItem(at: staging); throw SigningError.signingIOError }

        var pageHashes: [UInt8] = []
        pageHashes.reserveCapacity(Int(pageCount) * 32)
        var unsignedHasher = SHA256()
        var signedHasher = SHA256()

        func cleanupAndThrow(_ error: SigningError) -> SigningError {
            try? writer.close()
            try? fm.removeItem(at: staging)
            return error
        }

        do {
            var offset: UInt64 = 0
            var firstChunk = true
            while offset < limit {
                if isCancelled?() == true { throw cleanupAndThrow(.signingCancelled) }
                let want = Int(min(UInt64(options.chunkBytes), limit - offset))
                let data: Data
                do {
                    guard let read = try reader.read(upToCount: want), read.count == want else { throw SigningError.signingIOError }
                    data = read
                } catch let error as SigningError { throw cleanupAndThrow(error) } catch { throw cleanupAndThrow(.signingIOError) }
                var chunk = [UInt8](data)
                if firstChunk {
                    firstChunk = false
                    let n = min(prefix.count, chunk.count)
                    for i in 0..<n { chunk[i] = prefix[i] }
                }
                var p = 0
                while p < chunk.count {
                    let end = min(p + pageSize, chunk.count)
                    pageHashes.append(contentsOf: OnDeviceSelfSigner.sha256(Array(chunk[p..<end])))
                    p = end
                }
                unsignedHasher.update(data: Data(chunk))
                signedHasher.update(data: Data(chunk))
                do { try writer.write(contentsOf: Data(chunk)) } catch { throw cleanupAndThrow(.signingIOError) }
                offset += UInt64(chunk.count)
                progress?(offset, limit)
            }
            guard pageHashes.count == Int(pageCount) * 32, offset == limit else { throw cleanupAndThrow(.signFailed) }

            // --- CodeDirectory + CMS + SuperBlob ---
            let codeDirectory = buildCodeDirectory(pageHashes: pageHashes, pageCount: Int(pageCount), limit: Int(limit), identifier: identifier, team: team, requirementsHash: reqHash, entitlementsHash: entHash, derEntitlementsHash: derEntHash, execBase: header.textFileOffset, execLimit: header.textFileSize, execFlags: 0)
            let cdHash = OnDeviceSelfSigner.sha256(codeDirectory)
            let cms: [UInt8]
            do { cms = try OnDeviceSelfSigner.buildCMS(codeDirectoryHash: cdHash, identity: identity, leaf: leaf, chain: chain, timestamp: timestamp) }
            catch { throw cleanupAndThrow(SigningError.map(error)) }
            let offset0 = 12 + 5 * 8
            let offset1 = offset0 + codeDirectory.count
            let offsetXml = offset1 + requirements.count
            let offsetDer = offsetXml + xmlBlob.count
            let offsetCms = offsetDer + derBlob.count
            var superBlob: [UInt8] = []
            superBlob.reserveCapacity(offsetCms + 8 + cms.count)
            superBlob.append(contentsOf: OnDeviceSelfSigner.be32(0xFADE_0CC0))
            superBlob.append(contentsOf: OnDeviceSelfSigner.be32(0))
            superBlob.append(contentsOf: OnDeviceSelfSigner.be32(5))
            for (type, off) in [(UInt32(0), UInt32(offset0)), (2, UInt32(offset1)), (5, UInt32(offsetXml)), (7, UInt32(offsetDer)), (0x1_0000, UInt32(offsetCms))] {
                superBlob.append(contentsOf: OnDeviceSelfSigner.be32(type))
                superBlob.append(contentsOf: OnDeviceSelfSigner.be32(off))
            }
            superBlob.append(contentsOf: codeDirectory)
            superBlob.append(contentsOf: requirements)
            superBlob.append(contentsOf: xmlBlob)
            superBlob.append(contentsOf: derBlob)
            superBlob.append(contentsOf: OnDeviceSelfSigner.be32(0xFADE_0B01))
            superBlob.append(contentsOf: OnDeviceSelfSigner.be32(UInt32(cms.count + 8)))
            superBlob.append(contentsOf: cms)
            guard superBlob.count <= estimate else { throw cleanupAndThrow(.signFailed) }
            OnDeviceSelfSigner.writeBE32(&superBlob, 4, UInt32(superBlob.count))
            let padding = [UInt8](repeating: 0, count: estimate - superBlob.count)
            let tail = Data(superBlob) + Data(padding)
            signedHasher.update(data: tail)
            do { try writer.write(contentsOf: tail); try writer.synchronize(); try writer.close() } catch { try? fm.removeItem(at: staging); throw SigningError.signingIOError }

            let unsignedBytes = limit
            guard let unsignedDigest = try? unsignedHasher.finalize(), let signedDigest = try? signedHasher.finalize() else { throw cleanupAndThrow(.signFailed) }
            let unsignedSHA = hex(unsignedDigest)
            let signedSHA = hex(signedDigest)
            let cdSHA = hex(OnDeviceSelfSigner.sha256(codeDirectory))
            let result = StreamingSignResult(signedBytes: limit + UInt64(estimate), unsignedBytes: unsignedBytes, unsignedSHA256: unsignedSHA, signedSHA256: signedSHA, codeDirectorySHA256: cdSHA, certificateSHA256: identity.certificateSHA256, certificateSerial: identity.serialHex, teamID: team, appBundleID: bundleId, applicationIdentifier: appId, signingTime: signingTime, signatureBytes: UInt64(estimate))
            let finalSize = limit + UInt64(estimate)
            if options.verifyAfterSign {
                do { try verifySignedOutput(staging, limit: limit, estimate: estimate, pageHashes: pageHashes, pageCount: Int(pageCount), codeDirectorySHA256: cdSHA) }
                catch { try? fm.removeItem(at: staging); throw SigningError.signFailed }
            }
            // atomic publish
            do {
                if fm.fileExists(atPath: outputURL.path) { _ = try fm.replaceItemAt(outputURL, withItemAt: staging) }
                else { try fm.moveItem(at: staging, to: outputURL) }
            } catch { try? fm.removeItem(at: staging); throw SigningError.signingIOError }
            if let vals = try? outputURL.resourceValues(forKeys: [.fileSizeKey]), let size = vals.fileSize, UInt64(size) != finalSize {
                try? fm.removeItem(at: outputURL)
                throw SigningError.signFailed
            }
            return result
        } catch let error as SigningError {
            throw error
        } catch {
            try? writer.close()
            try? fm.removeItem(at: staging)
            throw SigningError.signingIOError
        }
    }

    // MARK: - Mach-O header / draft gate

    struct HeaderInfo {
        let signatureCommand: Int
        let linkeditCommand: Int
        let limit: UInt64
        let linkeditFileOffset: UInt64
        let textFileOffset: UInt64
        let textFileSize: UInt64
    }

    static func parseHeader(prefix: [UInt8], fileSize: UInt64) throws -> HeaderInfo {
        guard prefix.count >= 32,
              OnDeviceSelfSigner.le32(prefix, 0) == 0xFEED_FACF,
              OnDeviceSelfSigner.le32(prefix, 4) == 0x0100_000C else { throw SigningError.draftInvalid }
        let fileType = OnDeviceSelfSigner.le32(prefix, 12)
        guard fileType == 6 else { throw SigningError.draftInvalid }
        let ncmds = OnDeviceSelfSigner.le32(prefix, 16)
        var signatureCommand = -1
        var linkeditCommand = -1
        var textFileOffset: UInt64 = 0
        var textFileSize: UInt64 = 0
        var position = 32
        for _ in 0..<ncmds {
            guard position + 8 <= prefix.count else { throw SigningError.draftInvalid }
            let command = OnDeviceSelfSigner.le32(prefix, position)
            let commandSize = Int(OnDeviceSelfSigner.le32(prefix, position + 4))
            guard commandSize >= 8, position + commandSize <= prefix.count else { throw SigningError.draftInvalid }
            if command == 0x1D {
                signatureCommand = position
            } else if command == 0x19, commandSize >= 72 {
                let nameBytes = Array(prefix[(position + 8)..<(position + 24)]).filter { $0 != 0 }
                let name = String(decoding: nameBytes, as: UTF8.self)
                if name == "__LINKEDIT" { linkeditCommand = position }
                if name == "__TEXT" {
                    textFileOffset = OnDeviceSelfSigner.le64(prefix, position + 40)
                    textFileSize = OnDeviceSelfSigner.le64(prefix, position + 48)
                }
            }
            position += commandSize
        }
        guard signatureCommand >= 0, linkeditCommand >= 0 else { throw SigningError.draftUnsignedRequired }
        let dataoff = UInt64(OnDeviceSelfSigner.le32(prefix, signatureCommand + 8))
        let datasize = UInt64(OnDeviceSelfSigner.le32(prefix, signatureCommand + 12))
        guard dataoff >= 32, dataoff <= fileSize, dataoff + datasize <= fileSize else { throw SigningError.draftInvalid }
        let linkeditFileOffset = OnDeviceSelfSigner.le64(prefix, linkeditCommand + 40)
        guard linkeditFileOffset <= dataoff else { throw SigningError.draftInvalid }
        return HeaderInfo(signatureCommand: signatureCommand, linkeditCommand: linkeditCommand, limit: dataoff, linkeditFileOffset: linkeditFileOffset, textFileOffset: textFileOffset, textFileSize: textFileSize)
    }

    static func rejectExistingCMS(reader: FileHandle, fileSize: UInt64, limit: UInt64) throws {
        let existing = fileSize - limit
        guard existing >= 12 else { return }
        do {
            try reader.seek(toOffset: limit)
            guard let head = try reader.read(upToCount: 12), head.count == 12 else { return }
            let bytes = [UInt8](head)
            let magic = (UInt32(bytes[0]) << 24) | (UInt32(bytes[1]) << 16) | (UInt32(bytes[2]) << 8) | UInt32(bytes[3])
            guard magic == 0xFADE_0CC0 else { return } // non-SuperBlob draft slot: treat as adhoc draft
            let count = (UInt32(bytes[8]) << 24) | (UInt32(bytes[9]) << 16) | (UInt32(bytes[10]) << 8) | UInt32(bytes[11])
            guard count > 0, count <= 16 else { throw SigningError.draftInvalid }
            let need = 12 + Int(count) * 8
            try reader.seek(toOffset: limit)
            guard let indexData = try reader.read(upToCount: need), indexData.count == need else { throw SigningError.draftInvalid }
            let idx = [UInt8](indexData)
            for i in 0..<Int(count) {
                let slotType = (UInt32(idx[12 + i * 8]) << 24) | (UInt32(idx[13 + i * 8]) << 16) | (UInt32(idx[14 + i * 8]) << 8) | UInt32(idx[15 + i * 8])
                if slotType == 0x1_0000 { throw SigningError.draftInvalid }
            }
        } catch let error as SigningError { throw error } catch { throw SigningError.signingIOError }
    }

    // MARK: - CodeDirectory with precomputed page hashes

    static func buildCodeDirectory(pageHashes: [UInt8], pageCount: Int, limit: Int, identifier: String, team: String,
                                   requirementsHash: [UInt8], entitlementsHash: [UInt8], derEntitlementsHash: [UInt8],
                                   execBase: UInt64, execLimit: UInt64, execFlags: UInt64) -> [UInt8] {
        let identifierBytes = Array(identifier.utf8)
        let teamBytes = Array(team.utf8)
        let identifierLength = identifierBytes.count + 1
        let teamLength = teamBytes.count + 1
        let hashOffset = codeDirectoryHeaderSize + identifierLength + teamLength + specialSlots * 32
        let total = hashOffset + pageCount * 32
        var directory = [UInt8](repeating: 0, count: total)
        OnDeviceSelfSigner.writeBE32(&directory, 0, codeDirectoryMagic)
        OnDeviceSelfSigner.writeBE32(&directory, 4, UInt32(total))
        OnDeviceSelfSigner.writeBE32(&directory, 8, codeDirectoryVersion)
        OnDeviceSelfSigner.writeBE32(&directory, 12, 0)
        OnDeviceSelfSigner.writeBE32(&directory, 16, UInt32(hashOffset))
        OnDeviceSelfSigner.writeBE32(&directory, 20, UInt32(codeDirectoryHeaderSize))
        OnDeviceSelfSigner.writeBE32(&directory, 24, UInt32(specialSlots))
        OnDeviceSelfSigner.writeBE32(&directory, 28, UInt32(pageCount))
        OnDeviceSelfSigner.writeBE32(&directory, 32, UInt32(limit))
        directory[36] = 32
        directory[37] = 2
        directory[38] = 0
        directory[39] = 14
        OnDeviceSelfSigner.writeBE32(&directory, 48, UInt32(codeDirectoryHeaderSize + identifierLength))
        OnDeviceSelfSigner.writeBE64(&directory, 64, execBase)
        OnDeviceSelfSigner.writeBE64(&directory, 72, execLimit)
        OnDeviceSelfSigner.writeBE64(&directory, 80, execFlags)
        for (i, b) in identifierBytes.enumerated() { directory[codeDirectoryHeaderSize + i] = b }
        for (i, b) in teamBytes.enumerated() { directory[codeDirectoryHeaderSize + identifierLength + i] = b }
        for i in 0..<32 {
            directory[hashOffset - 2 * 32 + i] = requirementsHash[i]
            directory[hashOffset - 5 * 32 + i] = entitlementsHash[i]
            directory[hashOffset - 7 * 32 + i] = derEntitlementsHash[i]
        }
        if pageHashes.count >= pageCount * 32 {
            for i in 0..<(pageCount * 32) { directory[hashOffset + i] = pageHashes[i] }
        }
        return directory
    }

    static func verifySignedOutput(_ url: URL, limit: UInt64, estimate: Int, pageHashes: [UInt8], pageCount: Int, codeDirectorySHA256: String) throws {
        let fm = FileManager.default
        guard let vals = try? url.resourceValues(forKeys: [.fileSizeKey]), UInt64(vals.fileSize ?? 0) == limit + UInt64(estimate) else { throw SigningError.signFailed }
        let handle: FileHandle
        do { handle = try FileHandle(forReadingFrom: url) } catch { throw SigningError.signingIOError }
        defer { try? handle.close() }
        var offset: UInt64 = 0
        var index = 0
        while offset < limit {
            let want = Int(min(UInt64(4 * 1024 * 1024), limit - offset))
            guard let data = try? handle.read(upToCount: want), data.count == want else { throw SigningError.signFailed }
            let chunk = [UInt8](data)
            var p = 0
            while p < chunk.count {
                let end = min(p + pageSize, chunk.count)
                let digest = OnDeviceSelfSigner.sha256(Array(chunk[p..<end]))
                guard index + 32 <= pageHashes.count else { throw SigningError.signFailed }
                for i in 0..<32 where pageHashes[index + i] != digest[i] { throw SigningError.signFailed }
                index += 32
                p = end
            }
            offset += UInt64(chunk.count)
        }
        guard index == pageCount * 32 else { throw SigningError.signFailed }
    }

    static func hex(_ digest: SHA256.Digest) -> String { digest.map { String(format: "%02x", $0) }.joined() }
    static func hex(_ bytes: [UInt8]) -> String { bytes.map { String(format: "%02x", $0) }.joined() }
}
