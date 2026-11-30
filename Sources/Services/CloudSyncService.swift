import Foundation
import CloudKit

final class CloudSyncService {
    static let shared = CloudSyncService()

    private var container: CKContainer { CKContainer.default() }
    private var privateDB: CKDatabase { container.privateCloudDatabase }

    private let recordType = "ExpenseFlowState"
    private let recordID = CKRecord.ID(recordName: "primary")
    private let payloadField = "payload"
    private let updatedAtField = "updatedAt"

    private init() {}

    var isConfigured: Bool {
        #if targetEnvironment(simulator)
        return false
        #else
        return ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil
        #endif
    }

    func pullLatestState() async throws -> CloudSyncPayload? {
        let status = try await accountStatus()
        guard status == .available else {
            throw CloudSyncError.accountUnavailable
        }

        let record = try await fetchRecord()
        guard let data = record[payloadField] as? Data else {
            throw CloudSyncError.invalidRemoteData
        }

        return try JSONDecoder().decode(CloudSyncPayload.self, from: data)
    }

    func pushState(_ payload: CloudSyncPayload) async throws {
        let status = try await accountStatus()
        guard status == .available else {
            throw CloudSyncError.accountUnavailable
        }

        let data = try JSONEncoder().encode(payload)
        let record = try await fetchRecordIfExists() ?? CKRecord(recordType: recordType, recordID: recordID)
        record[payloadField] = data as CKRecordValue
        record[updatedAtField] = payload.updatedAt as CKRecordValue
        _ = try await save(record)
    }

    private func accountStatus() async throws -> CKAccountStatus {
        guard isConfigured else {
            throw CloudSyncError.notConfigured
        }

        return try await container.accountStatus()
    }

    private func fetchRecord() async throws -> CKRecord {
        do {
            return try await privateDB.record(for: recordID)
        } catch let ckError as CKError where ckError.code == .unknownItem {
            throw CloudSyncError.noRemoteState
        }
    }

    private func fetchRecordIfExists() async throws -> CKRecord? {
        do {
            return try await fetchRecord()
        } catch {
            let ckError = error as? CKError
            if ckError?.code == .unknownItem || (error as? CloudSyncError) == .noRemoteState {
                return nil
            }
            throw error
        }
    }

    private func save(_ record: CKRecord) async throws -> CKRecord {
        do {
            return try await privateDB.save(record)
        } catch {
            throw CloudSyncError.saveFailed
        }
    }

}

enum CloudSyncError: LocalizedError, Equatable {
    case notConfigured
    case accountUnavailable
    case noRemoteState
    case invalidRemoteData
    case saveFailed

    var errorDescription: String? {
        switch self {
        case .notConfigured:
            return "CloudKit capability is not configured for this build."
        case .accountUnavailable:
            return "iCloud account is unavailable for sync."
        case .noRemoteState:
            return "No remote state available yet."
        case .invalidRemoteData:
            return "Remote sync data is invalid."
        case .saveFailed:
            return "Failed to save cloud state."
        }
    }
}
