//
//  TestJobHook.swift - QA-only test job injection (M1b part2 / M2).
//
//  Compiled ONLY into the QA-only v2 build via -D V2_TEST_JOB_HOOK. The
//  production/release build has no code here (binary/symbol/string scans must
//  not find V2_TEST_JOB_HOOK or the Test Jobs path). It reads
//  Documents/Test Jobs/<jobId>/{draft.32a,job.json}, validates via
//  BuildJobCoordinator.registerTestJob, and never triggers signing itself.
//
import Foundation

#if V2_TEST_JOB_HOOK
enum TestJobHook {
    static let directoryName = "Test Jobs"

    static func directory(fileManager: FileManager = .default) -> URL? {
        guard let docs = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first else { return nil }
        return docs.appendingPathComponent(directoryName, isDirectory: true)
    }

    /// Registers every valid pending test job directory. Returns registered job ids.
    @discardableResult
    static func scan(coordinator: BuildJobCoordinator = .shared, root: URL? = nil, fileManager: FileManager = .default) -> [String] {
        guard let root = root ?? directory(fileManager: fileManager) else { return [] }
        guard let entries = try? fileManager.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) else { return [] }
        var registered: [String] = []
        for dir in entries {
            var isDir: ObjCBool = false
            guard fileManager.fileExists(atPath: dir.path, isDirectory: &isDir), isDir.boolValue else { continue }
            guard let record = try? coordinator.registerTestJob(directory: dir, source: "test-fixture") else { continue }
            if record.state == .built { registered.append(record.jobId) }
        }
        return registered
    }
}
#else
// Production/release build: intentionally empty (hook compiled out).
#endif
