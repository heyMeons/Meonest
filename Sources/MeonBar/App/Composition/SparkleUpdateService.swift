import Combine
import Foundation

@MainActor
final class NoopUpdateService: NSObject, ObservableObject, UpdateControlling {
    @Published private(set) var canCheckForUpdates = false
    @Published private(set) var pendingUpdateVersion: String? = nil
    @Published private(set) var isPendingUpdateReadyToInstall = false

    var automaticallyChecksForUpdates: Bool {
        get { false }
        set { }
    }

    var automaticallyDownloadsUpdates: Bool {
        get { false }
        set { }
    }

    var changes: AnyPublisher<Void, Never> {
        Empty<Void, Never>().eraseToAnyPublisher()
    }

    func start() {}
    func checkForUpdates() {}
}
