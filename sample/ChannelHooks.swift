import SwiftUI
import OctetSDK

#if !OCTET_SAMPLE_INTERNAL
/// This app has the Generate and Verify tabs only, so these hooks do nothing.
enum Channel {
    static func logLevel() -> LogLevel { .info }
    static func creditServiceUrl(activationServerUrl: String) -> String? { nil }
    static func glossaryText(for key: String) -> String? { nil }
    /// An indeterminate answer shows its reason in plain words only.
    static let showsReasonCode = false
    /// Region types beyond the base set: none in this app.
    static let extraRegionKinds: Set<RegionKind> = []
    static func s2Region(cellId: UInt64, heights: HeightBins?) -> OctetRegion? { nil }
}

final class ChannelAppDelegate: NSObject, UIApplicationDelegate {}

struct ChannelTabs: View {
    var body: some View { EmptyView() }
}

struct ChannelHeaderAccessory: View {
    var body: some View { EmptyView() }
}

struct ChannelGenerateBanner: View {
    var body: some View { EmptyView() }
}

struct ChannelGenerateExtras: View {
    var body: some View { EmptyView() }
}

extension View {
    func channelTitleTap() -> some View { self }
    func channelChrome() -> some View { self }
}
#endif
