import Foundation
import Network

/// iOS blocks Lanyard's replies to devices on the hotspot until the user grants
/// Local Network access. There is no direct API that reports the permission,
/// but a Bonjour browse needs the same access: browsing for _lanyard._tcp both
/// makes iOS show its permission prompt (while the app is on screen) and tells
/// us whether access was denied. Nothing advertises that service.
///
/// The browse stops once it has a settled answer so it doesn't keep local
/// networking busy; the next `start()` (app back on screen, sharing started)
/// checks again.
final class LocalNetworkCheck {
    static let serviceType = "_lanyard._tcp"
    /// iOS can deny at once while its prompt is still up; wait before believing it.
    static let settle: TimeInterval = 2

    /// Called on the main queue with true when Local Network access is denied.
    var onChange: (Bool) -> Void = { _ in }

    private var browser: NWBrowser?
    private var pending: DispatchWorkItem?
    private var lastDenied: Bool?
    private var checking = false

    func start() {
        stop()
        checking = true
        let parameters = NWParameters()
        parameters.includePeerToPeer = true
        let newBrowser = NWBrowser(for: .bonjour(type: Self.serviceType, domain: nil), using: parameters)
        newBrowser.stateUpdateHandler = { [weak self, weak newBrowser] state in
            DispatchQueue.main.async {
                guard let self = self, let newBrowser = newBrowser, newBrowser === self.browser else { return }
                self.handle(state)
            }
        }
        newBrowser.browseResultsChangedHandler = { _, _ in }
        newBrowser.start(queue: .main)
        browser = newBrowser
    }

    func stop() {
        checking = false
        pending?.cancel()
        pending = nil
        browser?.cancel()
        browser = nil
    }

    private func handle(_ state: NWBrowser.State) {
        guard checking else { return }
        switch state {
        case .ready:
            conclude(denied: false)
        case .waiting(let error), .failed(let error):
            if case .dns(let code) = error, code == DNSServiceErrorType(kDNSServiceErr_PolicyDenied) {
                conclude(denied: true)
            } else if case .failed = state {
                // A failure for some other reason (no local network at all, say)
                // isn't evidence of a denial, so don't warn about it.
                conclude(denied: false)
            }
        default:
            break
        }
    }

    private func conclude(denied: Bool) {
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self = self, self.checking else { return }
            self.checking = false
            self.pending = nil
            self.browser?.cancel()
            self.browser = nil
            if denied != self.lastDenied {
                self.lastDenied = denied
                self.onChange(denied)
            }
        }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.settle, execute: work)
    }
}
