import SwiftUI

extension View {
    /// `navigationBarTitleDisplayMode` gibt es nur auf iOS.
    @ViewBuilder func navigationBarTitleDisplayModeInline() -> some View {
        #if os(iOS)
        navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }
}
