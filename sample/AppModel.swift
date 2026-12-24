import Foundation
import SwiftUI
import UIKit
import MapKit
import CoreLocation
import Combine
import OctetSDK

// MARK: - Pipeline model

enum StepState { case pending, active, done }

struct PipelineStep: Identifiable {
    let id: String
    let label: String
    var state: StepState = .pending
    var seconds: Double?
    var activeAt: Date?

    var kind: StatusKind {
        switch state {
        case .pending: return .pending
        case .active: return .active
        case .done: return .ok
        }
    }
}

/// One line of the curated, sanitized debug feed. Content comes ONLY from public
/// verdict fields + the sample's own timings — never a coordinate/key/token/id.
struct DebugLine: Identifiable {
    let id = UUID()
    let time: Date
    let text: String
}

/// The Generate result-card payload (the predicate answer, not a verification).
struct GenerateResult {
    let result: OctetVerdict.Result
    let regionLabel: String
    let score: Double?               // nil when the licence hides the score
    var bucket: ConfidenceBucket? { ConfidenceBucket(score: score) }
    let fresh: Bool
    let stored: StoredProof?
    var battery: BatteryCost?
    /// Why the answer is indeterminate, in plain words; nil otherwise.
    var reasonText: String?
    /// The raw `OctetVerdict.reason` code, shown by the internal channel only.
    var reasonCode: String?
}

/// Battery consumed across one proof run. iOS exposes only a coarse charge level
/// (~1% steps) and no current/mAh sensor, so `pct` is usually nil (below that
/// resolution) and consumption is only meaningful off-charger — the Android
/// build reads a hardware charge counter for real mAh instead.
struct BatteryCost {
    let pct: Int?
    let charging: Bool
    let durationSec: Double
}

// MARK: - App model

@MainActor
final class AppModel: NSObject, ObservableObject, CLLocationManagerDelegate {

    enum SDKState: Equatable {
        case idle, starting, ready, failed(String)
        var label: String {
            switch self {
            case .idle: return "Waiting for permission…"
            case .starting: return "SDK initializing…"
            case .ready: return "SDK ready"
            case .failed(let m): return "SDK failed: \(m)"
            }
        }
    }

    @Published var sdkState: SDKState = .idle
    @Published var licenseLine: String = ""
    @Published var licenseNotice: String?
    /// The region Generate proves: type + parameters, kept across restarts.
    @Published var region: RegionChoice {
        didSet { if region != oldValue { settings.saveRegion(region) } }
    }
    var selectedCountry: Country {
        let iso = region.effectiveCountryISO
        return demoCountries.first(where: { $0.id == iso }) ?? Country(id: iso, name: countryName(for: iso))
    }
    @Published var steps: [PipelineStep] = []
    @Published var isGenerating = false
    /// When on, Generate bypasses the freshness cache and mints a brand-new proof
    /// (SDK `isWithin(forceFresh: true)`) instead of possibly reusing a still-valid
    /// cached fix — handy to prove a *fresh* run really happened. Bound to the UI toggle.
    @Published var forceFresh = false
    @Published var lastResult: GenerateResult?
    @Published var debug: [DebugLine] = []
    /// Set when a `.octetproof` arrives (share/AirDrop/import) → drives the preview sheet.
    @Published var pendingImport: ProofEnvelope?

    @Published var userLocation: CLLocationCoordinate2D?
    @Published var cameraPosition: MapCameraPosition = .region(
        MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 47.5, longitude: 14.5),
                           span: MKCoordinateSpan(latitudeDelta: 30, longitudeDelta: 30)))

    let store: ProofStore
    let settings: AppSettings

    private(set) var sdk: OctetSdk?
    private let locationManager = CLLocationManager()
    private var startTask: Task<Void, Never>?

    // Region-picker defaulting: seed the picker from the device's GPS country on
    // the first fix, unless the user has already chosen one (a choice is kept
    // across restarts in `region.countryISO`).
    private var didAutoSelectCountry = false
    private var userOverrodeCountry: Bool { region.countryISO != nil }

    init(store: ProofStore, settings: AppSettings) {
        self.store = store
        self.settings = settings
        self.region = settings.loadRegion()
        super.init()
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        steps = baseSteps()
    }

    var isReady: Bool { if case .ready = sdkState { return true } else { return false } }

    // MARK: - lifecycle

    func bootstrap() {
        let status = locationManager.authorizationStatus
        if status == .notDetermined {
            locationManager.requestWhenInUseAuthorization()
        } else {
            handleAuthorization(status)
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in self.handleAuthorization(status) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        let coord = loc.coordinate
        Task { @MainActor in
            let first = (self.userLocation == nil)
            self.userLocation = coord
            if first {
                self.cameraPosition = .region(MKCoordinateRegion(
                    center: coord, span: MKCoordinateSpan(latitudeDelta: 0.05, longitudeDelta: 0.05)))
                self.autoSelectCountry(from: CLLocation(latitude: coord.latitude, longitude: coord.longitude))
                // Circle / ellipse / box default to where the device is.
                self.region.fillLocationIfEmpty(lat: coord.latitude, lon: coord.longitude)
            }
        }
    }

    // MARK: - region selection

    /// The user explicitly picked a region — record it so the GPS default won't
    /// override their choice.
    func userSelectedCountry(_ c: Country) {
        region.countryISO = c.id
    }

    /// "Use my location": centre (and box) from the latest fix.
    func useCurrentLocation() {
        guard let loc = userLocation else { return }
        region.useLocation(lat: loc.latitude, lon: loc.longitude)
    }

    /// One-time: default the region picker to the device's actual GPS country
    /// (reverse-geocoded) on the first fix, unless the user already chose one.
    private func autoSelectCountry(from location: CLLocation) {
        guard !didAutoSelectCountry, !userOverrodeCountry else { return }
        didAutoSelectCountry = true
        CLGeocoder().reverseGeocodeLocation(location) { [weak self] placemarks, _ in
            guard self != nil,
                  let iso = placemarks?.first?.isoCountryCode,
                  let match = demoCountries.first(where: { $0.id == iso }) else { return }
            Task { @MainActor in
                guard let self, !self.userOverrodeCountry else { return }
                self.region.gpsCountryISO = match.id
            }
        }
    }

    private func handleAuthorization(_ status: CLAuthorizationStatus) {
        guard status == .authorizedWhenInUse || status == .authorizedAlways else { return }
        locationManager.startUpdatingLocation()
        guard startTask == nil, sdk == nil else { return }
        startSDK()
    }

    /// "Answer area questions at PLAUSIBLE": persist it and restart the SDK with it.
    func setAnswerAreaAtPlausible(_ on: Bool) {
        guard on != settings.answerAreaAtPlausible else { return }
        settings.answerAreaAtPlausible = on
        // Before location is granted the SDK isn't running; the first start reads the setting.
        guard let running = sdk, !isGenerating else { return }
        sdk = nil
        lastResult = nil
        sdkState = .starting
        log("sdk restart: plausible area answers \(on ? "on" : "off")")
        Task { @MainActor in
            await running.close()
            self.startSDK()
        }
    }

    private func startSDK() {
        sdkState = .starting
        markActive("init")
        log("sdk.start requested")
        startTask = Task { @MainActor in
            let t0 = Date()
            do {
                // NOTE: the committed sample is prod-only. A dev sandbox token + the
                // DEBUG proof-export are your LOCAL overlay (see the #54 recovery note);
                // they are intentionally NOT wired here so the public sample stays clean.
                let logLevel = Channel.logLevel()
                let creditServiceUrl = Channel.creditServiceUrl(activationServerUrl: LocalConfig.activationServerUrl)
                let config = OctetConfig(
                    proofUploadUrl: settings.uploadsEnabled ? LocalConfig.activationServerUrl : nil,
                    creditServiceUrl: creditServiceUrl,
                    advanced: AdvancedConfig(
                        activationServerUrl: LocalConfig.activationServerUrl,
                        logLevel: logLevel,
                        acceptPlausibleContainment: settings.answerAreaAtPlausible))
                let started = try await Octet.start(config: config, startPosition: nil)
                self.sdk = started
                complete("init", since: t0)
                self.sdkState = .ready
                log("sdk.start ok")
                log("activation ✓")
                if let s = started.licenseStatus {
                    licenseLine = "license \(s.state.rawValue)"
                    if s.state == .renewalRecommended, let days = s.daysUntilHardStop {
                        licenseNotice = "The Octet license ends in \(days) day\(days == 1 ? "" : "s"). Licenses renew automatically. If it has not renewed, contact Octet."
                    }
                }
            } catch {
                self.sdkState = .failed("\(error)")
                markFailed("init")
                log("sdk.start failed")
            }
        }
    }

    // MARK: - generate

    func generate() async {
        // Snapshot the choice: the proof is stored under what was asked, even if
        // the fields are edited while it runs.
        let choice = region
        guard let sdk = sdk, !isGenerating, let query = choice.makeRegion() else { return }
        isGenerating = true
        lastResult = nil
        resetForGenerate()
        log(forceFresh ? "generate: region \(choice.logTag) (force-fresh)" : "generate: region \(choice.logTag)")

        UIDevice.current.isBatteryMonitoringEnabled = true
        let battStart = UIDevice.current.batteryLevel
        let chargingStart = Self.isCharging(UIDevice.current.batteryState)
        let t0 = Date()

        let animator = Task { await animateSteps() }
        let verdict = await sdk.loc.isWithin(region: query, atTime: Date(), forceFresh: forceFresh)
        // Let the pipeline animation finish its minimum run so a fast (cached) proof
        // is still a visibly NEW run, not a silent flash of the old checkmarks.
        _ = await animator.value
        finishSteps()

        let battery = Self.batteryCost(startLevel: battStart, chargingStart: chargingStart, since: t0)

        // forceFresh always mints a new proof, so a produced proof is fresh;
        // otherwise trust the SDK's honest "freshly generated" message.
        let fresh = forceFresh || verdict.message.localizedCaseInsensitiveContains("fresh")
        let score = Self.reportedScore(verdict)
        if let bucket = ConfidenceBucket(score: score) { log("fix quality: \(bucketLabel(bucket))") }

        var stored: StoredProof?
        if let proof = verdict.proof {
            let sp = makeStoredProof(from: proof, choice: choice, result: verdict.result, score: score)
            let isNew = store.add(sp)
            stored = sp
            log(isNew ? "proof built (\(proof.proofBytes.count) B) · stored" : "proof already stored")
            if settings.uploadsEnabled { log("upload queued") }
        } else {
            log("no proof produced (\(reasonLabel(verdict.reason)))")
        }

        let indeterminate = verdict.result == .indeterminate
        lastResult = GenerateResult(
            result: verdict.result,
            regionLabel: choice.label,
            score: score,
            fresh: fresh,
            stored: stored,
            battery: battery,
            reasonText: indeterminate ? indeterminateText(verdict.reason, kind: choice.kind) : nil,
            reasonCode: indeterminate && Channel.showsReasonCode ? reasonLabel(verdict.reason) : nil)
        isGenerating = false
    }

    // MARK: - battery cost (coarse; iOS has no charge-counter/current API)

    private static func isCharging(_ s: UIDevice.BatteryState) -> Bool {
        s == .charging || s == .full
    }

    private static func batteryCost(startLevel: Float, chargingStart: Bool, since t0: Date) -> BatteryCost {
        let endLevel = UIDevice.current.batteryLevel
        let charging = chargingStart || isCharging(UIDevice.current.batteryState)
        let duration = Date().timeIntervalSince(t0)
        // Level is -1 when unknown; iOS rounds to ~1% (often 5%) steps, so a
        // single proof usually shows no measurable drop — reported honestly.
        let pct: Int?
        if !charging, startLevel >= 0, endLevel >= 0 {
            let drop = Int(((startLevel - endLevel) * 100).rounded())
            pct = drop > 0 ? drop : nil
        } else {
            pct = nil
        }
        return BatteryCost(pct: pct, charging: charging, durationSec: duration)
    }

    /// A licence that doesn't expose the score gets `overallScore = 0` (4.0 dropped the
    /// other summary fields). That means "not reported", not "weak", so the
    /// sample shows no score or bucket rather than a red LOW 0.00. Read from the summary,
    /// not `LocationProof.spoofingVerdict`: the public build pins a published SDK that
    /// predates that field. LOCKSTEP with Android `reportedScore`.
    static func reportedScore(_ verdict: OctetVerdict) -> Double? {
        let c = verdict.confidence
        return c.overallScore == 0 ? nil : c.overallScore
    }

    private func makeStoredProof(from proof: LocationProof, choice: RegionChoice,
                                 result: OctetVerdict.Result, score: Double?) -> StoredProof {
        StoredProof(
            id: UUID().uuidString,
            proofB64: proof.proofBytes.base64EncodedString(),
            regionISO: choice.kind == .country ? choice.effectiveCountryISO : nil,
            regionLabel: choice.label,
            level: levelLabel(proof.level),
            generatedAtMs: proof.timestampMs,
            createdAt: Date(),
            confidenceScore: score,
            predicateResult: resultLabel(result),
            imported: false,
            sizeBytes: proof.proofBytes.count,
            regionType: choice.kind.rawValue,
            regionParams: choice.params)
    }

    // MARK: - verify

    /// Verify a stored proof. `expectedISO` (an ISO alpha-2 country the caller
    /// picks) drives the region-claim / region-type / region-contains checks: when
    /// set, the verifier confirms the proof's *claimed* location against that
    /// country; when nil those three are reported NOT-CHECKED. This is deliberately
    /// NOT the `isWithin` query region — the query is a question, while the proof
    /// claims the device's actual location, which differs when the answer was "no".
    func verify(_ proof: StoredProof, expectedISO: String?) -> ProofVerification {
        var options = VerifyOptions()
        if let iso = expectedISO, iso.count == 2 {
            options.expectedRegion = .country(isoCode: iso)
        }
        return Octet.verify(proofBytes: proof.proofBytes, options: options)
    }

    // MARK: - import

    /// Verify + store an incoming `.octetproof` envelope. Returns the stored proof
    /// and whether it was newly added (false = already had it).
    func importEnvelope(_ env: ProofEnvelope) -> (proof: StoredProof, isNew: Bool) {
        let bytes = Data(base64Encoded: env.proofB64) ?? Data()
        let label = env.region.count == 2 ? countryName(for: env.region) : env.region
        let sp = StoredProof(
            id: UUID().uuidString,
            proofB64: env.proofB64,
            regionISO: env.region.count == 2 ? env.region : nil,
            regionLabel: label,
            level: "—",
            generatedAtMs: env.generatedAtMs,
            createdAt: Date(),
            confidenceScore: nil,
            predicateResult: nil,
            imported: true,
            sizeBytes: bytes.count)
        let isNew = store.add(sp)
        return (sp, isNew)
    }

    // MARK: - pipeline helpers

    private func baseSteps() -> [PipelineStep] {
        [PipelineStep(id: "init", label: "SDK initialized"),
         PipelineStep(id: "warmup", label: "Sensors warmed up"),
         PipelineStep(id: "locate", label: "Location fixed"),
         PipelineStep(id: "generate", label: "Proof generated")]
    }

    private func resetForGenerate() {
        // Keep init done; reset the rest; append the upload step when uploads are on.
        var s = steps.filter { $0.id == "init" }
        if s.isEmpty { s = [PipelineStep(id: "init", label: "SDK initialized", state: .done)] }
        s += [PipelineStep(id: "warmup", label: "Sensors warmed up"),
              PipelineStep(id: "locate", label: "Location fixed"),
              PipelineStep(id: "generate", label: "Proof generated")]
        if settings.uploadsEnabled { s.append(PipelineStep(id: "upload", label: "Upload queued")) }
        steps = s
    }

    private func animateSteps() async {
        markActive("warmup")
        try? await Task.sleep(for: .milliseconds(500))
        if Task.isCancelled { return }
        complete("warmup"); markActive("locate")
        try? await Task.sleep(for: .milliseconds(700))
        if Task.isCancelled { return }
        complete("locate"); markActive("generate")
    }

    /// Called when the real query returns — complete whatever is still running.
    private func finishSteps() {
        for id in ["warmup", "locate", "generate", "upload"] {
            if let i = steps.firstIndex(where: { $0.id == id }), steps[i].state != .done {
                if steps[i].state == .pending { steps[i].activeAt = Date() }
                complete(id)
            }
        }
    }

    private func markActive(_ id: String) {
        guard let i = steps.firstIndex(where: { $0.id == id }) else { return }
        steps[i].state = .active
        steps[i].activeAt = Date()
    }

    private func complete(_ id: String, since: Date? = nil) {
        guard let i = steps.firstIndex(where: { $0.id == id }) else { return }
        let from = since ?? steps[i].activeAt ?? Date()
        steps[i].seconds = max(0, Date().timeIntervalSince(from))
        steps[i].state = .done
    }

    private func markFailed(_ id: String) {
        guard let i = steps.firstIndex(where: { $0.id == id }) else { return }
        steps[i].state = .pending
    }

    // MARK: - curated debug log (sanitized)

    func log(_ text: String) {
        debug.append(DebugLine(time: Date(), text: text))
        if debug.count > 200 { debug.removeFirst(debug.count - 200) }
    }

    func clearDebug() { debug.removeAll() }

    // MARK: - labels (public, non-sensitive)

    func bucketLabel(_ bucket: ConfidenceBucket) -> String {
        switch bucket {
        case .high: return "strong"
        case .medium: return "ok"
        case .low: return "weak"
        }
    }

    func resultLabel(_ r: OctetVerdict.Result) -> String {
        switch r { case .yes: return "inside"; case .no: return "outside"; case .indeterminate: return "indeterminate" }
    }

    /// The reason code as Android names it (`insufficientPrecision` → `INSUFFICIENT_PRECISION`).
    func reasonLabel(_ r: OctetVerdict.ReasonCode) -> String {
        "\(r)".reduce(into: "") { out, c in
            if c.isUppercase { out += "_" }
            out += c.uppercased()
        }
    }

    /// Why an answer is indeterminate, plus the setting hint when it would help. LOCKSTEP
    /// with Android `SampleViewModel.indeterminateText`: same words on both platforms.
    private func indeterminateText(_ reason: OctetVerdict.ReasonCode, kind: RegionKind) -> String {
        let text = Self.reasonText(reason)
        let hint = reason == .insufficientPrecision && kind.belowSubdivision && !settings.answerAreaAtPlausible
        return hint ? "\(text) Turn on 'Answer area questions at PLAUSIBLE' to answer it." : text
    }

    private static func reasonText(_ reason: OctetVerdict.ReasonCode) -> String {
        switch reason {
        case .insufficientPrecision: return "This location can't be proven this precisely now."
        case .noProofAtResolution: return "No proof this precise is available yet."
        case .noFix: return "No location fix yet. Wait a moment and try again."
        case .staleFix: return "The last location fix is too old to answer this."
        case .regionUnresolved: return "The current region couldn't be worked out."
        case .spoofingDetected: return "The location looks faked, so there is no answer."
        case .mockLocationDetected: return "A mock location is on, so there is no answer."
        case .tampering: return "This device looks modified, so there is no answer."
        case .attestationFailed: return "The device check failed."
        case .permissionRequired: return "Location permission is needed."
        case .licenseInactive: return "The license isn't active."
        case .sdkNotRunning: return "The SDK isn't running."
        case .futureTime: return "The question asks about a time in the future."
        case .notYetReleased: return "This SDK can't answer this question yet."
        case .callerContentNotEnabled: return "This request uses a feature the license doesn't include."
        case .invalidSessionNonce, .invalidDecisionRef, .invalidDecisionTime, .invalidCallerContent:
            return "The question wasn't valid."
        default: return "No answer this time."
        }
    }

    func levelLabel(_ l: ProofLevel) -> String {
        switch l {
        case .onEarth: return "ON_EARTH"
        case .country: return "COUNTRY"
        case .subdivision: return "SUBDIVISION"
        case .city: return "CITY"
        case .continuousArea: return "CONTINUOUS_AREA"
        case .continuousVolume: return "CONTINUOUS_VOLUME"
        default: return "—"
        }
    }
}
