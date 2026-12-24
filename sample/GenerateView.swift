import SwiftUI
import MapKit
import OctetSDK

/// The Generate tab: the live (approximated) pipeline with timings, region
/// picker, map, the Generate button and the predicate result card.
struct GenerateView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var settings: AppSettings

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.l) {
                header
                ChannelGenerateBanner()
                PipelineCard(steps: model.steps, state: model.sdkState)
                if let notice = model.licenseNotice {
                    Text(notice).font(.footnote)
                        .padding(Theme.Space.s)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Theme.warn.opacity(0.15), in: RoundedRectangle(cornerRadius: 10))
                }
                regionRow
                map
                generateButton
                forceFreshRow
                plausibleRow
                if let result = model.lastResult {
                    ResultCard(result: result)
                        .transition(.opacity.combined(with: .scale(scale: 0.97, anchor: .top)))
                }
                ChannelGenerateExtras()
            }
            .padding(Theme.Space.l)
            // A fresh run is unmistakable: the old card animates out on tap and the
            // new one scales in when generation finishes (keyed on isGenerating,
            // which flips in the same update as the new result).
            .animation(.easeOut(duration: 0.35), value: model.isGenerating)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationBarHidden(true)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text("Octetproof").font(.title2.bold())
                Text("· Sample").font(.title3).foregroundStyle(.secondary)
                Spacer()
                ChannelHeaderAccessory()
            }
            Text("SDK v\(Octet.sdkVersion) · \(model.licenseLine.isEmpty ? model.sdkState.label : model.licenseLine)")
                .font(.caption).foregroundStyle(.secondary)
        }
        .channelTitleTap()
    }

    /// Region type dropdown, then that type's parameters, then why Generate is
    /// disabled (if it is).
    private var regionRow: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            HStack {
                Text("Region type").foregroundStyle(.secondary)
                Spacer()
                // A short, fixed list, so a .menu Picker is fine here (the long
                // country list stays a pushed, searchable view).
                Picker("Region type", selection: $model.region.kind) {
                    ForEach(RegionKind.offered) { Text($0.title).tag($0) }
                }
                .pickerStyle(.menu)
                .tint(Theme.accent)
            }
            RegionParamsView()
            if let problem = model.region.problem {
                Text(problem).font(.caption).foregroundStyle(Theme.warn)
            }
        }
        .disabled(model.isGenerating)
    }

    private var map: some View {
        Map(position: $model.cameraPosition) {
            if let loc = model.userLocation {
                Marker("You", coordinate: loc).tint(Theme.accent)
            }
        }
        .frame(height: 200)
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private var generateButton: some View {
        Button {
            Task { await model.generate() }
        } label: {
            HStack {
                if model.isGenerating { ProgressView().tint(.white) }
                Text(model.isGenerating ? "Generating…" : "Generate Proof").bold()
            }
            .frame(maxWidth: .infinity).padding(.vertical, 4)
        }
        .buttonStyle(.borderedProminent).tint(Theme.accent)
        .disabled(!model.isReady || model.isGenerating || model.region.problem != nil)
    }

    private var forceFreshRow: some View {
        Toggle(isOn: $model.forceFresh) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Force fresh proof").font(.subheadline)
                Text("Bypass the cache and mint a brand-new proof each time")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .tint(Theme.accent)
        .disabled(model.isGenerating)
    }

    private var plausibleRow: some View {
        Toggle(isOn: Binding(get: { settings.answerAreaAtPlausible },
                             set: { model.setAnswerAreaAtPlausible($0) })) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Answer area questions at PLAUSIBLE").font(.subheadline)
                Text("Lets city, circle, ellipse and box questions be answered from a plausible location, not only a verified one. Off is the SDK default. Changing it restarts the SDK.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .tint(Theme.accent)
        .disabled(model.isGenerating || model.sdkState == .starting)
    }
}

// MARK: - Pipeline card

struct PipelineCard: View {
    let steps: [PipelineStep]
    let state: AppModel.SDKState

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                Text("PIPELINE").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                    .tracking(1)
                ForEach(steps) { step in
                    HStack(spacing: Theme.Space.s) {
                        StatusDot(kind: step.kind)
                        Text(step.label)
                            .font(.subheadline)
                            .foregroundStyle(step.state == .pending ? .secondary : .primary)
                        Spacer()
                        if let s = step.seconds {
                            Text(String(format: "%.1fs", s))
                                .font(Theme.mono(12)).foregroundStyle(.secondary)
                        } else if step.state == .active {
                            ProgressView().controlSize(.mini)
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Result card (predicate answer, not a verification)

struct ResultCard: View {
    let result: GenerateResult

    private var kind: StatusKind {
        switch result.result { case .yes: return .ok; case .no: return .bad; case .indeterminate: return .warn }
    }
    /// The answer, then the question, e.g. "Yes · Within 50 m of 51.50, −0.12".
    private var headline: String {
        switch result.result {
        case .yes: return "Yes · \(result.regionLabel)"
        case .no: return "No · \(result.regionLabel)"
        case .indeterminate: return "Indeterminate · \(result.regionLabel)"
        }
    }

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                HStack(spacing: Theme.Space.s) {
                    StatusDot(kind: kind)
                    Text(headline).font(.headline)
                }
                HStack(spacing: Theme.Space.s) {
                    if let bucket = result.bucket, let score = result.score {
                        Chip(text: bucket.rawValue, tint: bucket.tintKind.color)
                        Text(String(format: "%.2f", score)).font(Theme.mono(12)).foregroundStyle(.secondary)
                    }
                    if result.stored != nil {
                        if result.fresh { Chip(text: "✓ fresh", tint: Theme.pass) }
                        else { Chip(text: "cached") }
                    }
                }
                if let text = result.reasonText {
                    Text(text).font(.footnote)
                }
                if let code = result.reasonCode {
                    Text(code).font(Theme.mono(11)).foregroundStyle(.secondary)
                }
                if let b = result.battery { batteryLine(b) }
                if let stored = result.stored {
                    HStack {
                        NavigationLink { ViewRawView(proof: stored) } label: { Text("View raw") }
                        Spacer()
                        NavigationLink { VerifyDetailView(proof: stored) } label: { Text("Verify ▸") }
                    }
                    .font(.subheadline).tint(Theme.accent).padding(.top, 2)
                } else {
                    Text("No proof produced under current conditions.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
    }

    /// Per-proof battery cost. iOS can only report a coarse level drop (no charge
    /// counter), so most runs read "below resolution" — measured only off-charger.
    @ViewBuilder private func batteryLine(_ b: BatteryCost) -> some View {
        let text: String = {
            if b.charging {
                return "Battery: shown only off-charger — unplug to measure a proof's consumption"
            } else if let pct = b.pct {
                return String(format: "Battery: ~%d%% this run · %.1fs", pct, b.durationSec)
            } else {
                return String(format: "Battery: below iOS's ~1%% level resolution this run · %.1fs", b.durationSec)
            }
        }()
        HStack(spacing: 4) {
            Text(text).font(.footnote).foregroundStyle(.secondary)
            InfoButton(key: "Battery used")
        }
    }
}

// MARK: - Region parameters

/// The fields for the selected region type. Every field writes straight into
/// `model.region`, which validates and persists it.
struct RegionParamsView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        switch model.region.kind {
        case .country:
            HStack {
                Text("Country").foregroundStyle(.secondary)
                Spacer()
                // A pushed, searchable picker — not a .menu Picker: the menu rebuilds
                // (and its scroll resets) every time the map / location republishes.
                NavigationLink {
                    CountryPickerView()
                } label: {
                    HStack(spacing: 4) {
                        Text("\(model.selectedCountry.name) (\(model.selectedCountry.id))")
                        Image(systemName: "chevron.right").font(.caption2)
                    }
                    .foregroundStyle(Theme.accent)
                }
            }
        case .subdivision:
            field("ISO 3166-2 code", "GB-ENG", $model.region.subdivision, caps: true)
        case .city:
            field("City", "London", $model.region.city)
        case .circle:
            centreFields
            Picker("Radius", selection: $model.region.radiusM) {
                ForEach(circleRadiiM, id: \.self) { m in
                    Text(m >= 1_000 ? "\(m / 1_000) km" : "\(m) m").tag(m)
                }
            }
            .pickerStyle(.segmented)
        case .ellipse:
            centreFields
            field("Semi-major axis (m)", "200", $model.region.semiMajorM, numeric: true)
            field("Semi-minor axis (m)", "100", $model.region.semiMinorM, numeric: true)
            field("Rotation (°)", "0", $model.region.rotationDeg, numeric: true)
        case .box:
            locationButton
            field("Latitude min", "", $model.region.latMin, numeric: true)
            field("Latitude max", "", $model.region.latMax, numeric: true)
            field("Longitude min", "", $model.region.lonMin, numeric: true)
            field("Longitude max", "", $model.region.lonMax, numeric: true)
            altitudeFields
        case .cells:
            cellFields
        case .earth:
            field("Max altitude (m)", "10000", $model.region.earthMaxAltM, numeric: true)
        case .voxels:
            cellFields
            altitudeFields
        }
    }

    private var locationButton: some View {
        Button {
            model.useCurrentLocation()
        } label: {
            Label("Use my location", systemImage: "location.fill").font(.subheadline)
        }
        .tint(Theme.accent)
        .disabled(model.userLocation == nil)
    }

    @ViewBuilder private var centreFields: some View {
        locationButton
        field("Centre latitude", "", $model.region.lat, numeric: true)
        field("Centre longitude", "", $model.region.lon, numeric: true)
    }

    @ViewBuilder private var altitudeFields: some View {
        field("Altitude min (m)", "-100", $model.region.altMinM, numeric: true)
        field("Altitude max (m)", "1000", $model.region.altMaxM, numeric: true)
    }

    /// The SDK has no public lat/lon → S2 cell helper, so the cell is a token:
    /// typed in, or a sample cell (London) at a chosen level.
    @ViewBuilder private var cellFields: some View {
        field("S2 cell token", "487604cc", $model.region.s2Token, lowercase: true)
        Menu {
            ForEach(S2Token.sampleLevels, id: \.self) { level in
                Button("Level \(level)") {
                    model.region.s2Token = S2Token.token(S2Token.parent(S2Token.sampleLeaf, level: level))
                }
            }
        } label: {
            Label("Sample cell (London) at level…", systemImage: "square.grid.3x3").font(.subheadline)
        }
        .tint(Theme.accent)
    }

    private func field(_ title: String, _ prompt: String, _ text: Binding<String>,
                       numeric: Bool = false, caps: Bool = false, lowercase: Bool = false) -> some View {
        HStack {
            Text(title).foregroundStyle(.secondary)
            Spacer()
            TextField(prompt, text: text)
                .multilineTextAlignment(.trailing)
                .keyboardType(numeric ? .numbersAndPunctuation : .default)
                .textInputAutocapitalization(caps ? .characters : (lowercase ? .never : .words))
                .autocorrectionDisabled()
                .frame(maxWidth: 170)
        }
    }
}

// MARK: - Country picker (searchable, pushed)

/// The region selector. A pushed, searchable `List` rather than an inline
/// `.menu` Picker — the menu rebuilds and loses its scroll position whenever the
/// map / location updates republish `AppModel`, which made long scrolls jump.
struct CountryPickerView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var filtered: [Country] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return demoCountries }
        return demoCountries.filter {
            $0.name.localizedCaseInsensitiveContains(q) || $0.id.localizedCaseInsensitiveContains(q)
        }
    }

    var body: some View {
        List(filtered) { c in
            Button {
                model.userSelectedCountry(c)
                dismiss()
            } label: {
                HStack {
                    Text("\(c.name) (\(c.id))").foregroundStyle(.primary)
                    Spacer()
                    if c == model.selectedCountry {
                        Image(systemName: "checkmark").foregroundStyle(Theme.accent)
                    }
                }
            }
        }
        .searchable(text: $query, prompt: "Search country")
        .navigationTitle("Region")
        .navigationBarTitleDisplayMode(.inline)
    }
}
