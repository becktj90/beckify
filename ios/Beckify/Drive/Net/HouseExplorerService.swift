import BeckifyMath
import UIKit

/// Shares the Bolt's charge with the owner's House Explorer. Inert unless the
/// build has a key. Nothing here reaches the driver: a failed post is dropped.
/// Call from the main thread.
final class HouseExplorerService {
    static let shared = HouseExplorerService(
        key: HouseExplorerKey(Bundle.main.object(forInfoDictionaryKey: "VEHICLE_INGEST_KEY") as? String)
    )

    /// What the adapter screens say about vehicle data in this build.
    static var dataNote: String {
        shared.isConfigured
            ? "Vehicle data stays on this device, except the charge level, range and time you can share with House Explorer in settings."
            : "Vehicle data stays on this device."
    }

    var isConfigured: Bool { key != nil }

    private let key: HouseExplorerKey?
    private var share: HouseChargeShare
    private lazy var session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = HouseChargeRequest.timeout
        configuration.timeoutIntervalForResource = HouseChargeRequest.timeout
        return URLSession(configuration: configuration, delegate: RedirectBlocker(), delegateQueue: nil)
    }()

    private init(key: HouseExplorerKey?) {
        self.key = key
        share = HouseChargeShare(isConfigured: key != nil)
    }

    func forgetCar() {
        share.forgetCar()
    }

    func update(profile: VehicleProfile, book: OBDReadingBook, rangeMiles: Double?, isLive: Bool) {
        guard let key else { return }
        let reading = HouseChargeReading(profile: profile, book: book, rangeMiles: rangeMiles)
        let isEnabled = DashboardPreferences.shared.sharesChargeLevel
        guard let due = share.update(reading, isLive: isLive, isEnabled: isEnabled, now: Date()) else { return }
        post(due, key: key)
    }

    private func post(_ reading: HouseChargeReading, key: HouseExplorerKey) {
        let session = session
        let work = Task.detached(priority: .utility) {
            _ = await HouseChargeSender.send(
                reading,
                key: key,
                isAllowed: { await MainActor.run { DashboardPreferences.shared.sharesChargeLevel } },
                transport: { request in
                    let (data, response) = try await session.data(for: request)
                    return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
                }
            )
        }
        // A drive usually ends with the phone locked, so ask for time to finish.
        Task { @MainActor in
            var background = UIBackgroundTaskIdentifier.invalid
            background = UIApplication.shared.beginBackgroundTask(withName: "House Explorer") {
                work.cancel()
                UIApplication.shared.endBackgroundTask(background)
                background = .invalid
            }
            await work.value
            if background != .invalid { UIApplication.shared.endBackgroundTask(background) }
        }
    }
}

/// The key goes to House Explorer and nowhere it might redirect to.
private final class RedirectBlocker: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}
