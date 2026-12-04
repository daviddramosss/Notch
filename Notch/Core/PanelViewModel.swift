import SwiftUI
import Combine

enum NotchTab {
    case nook
    case tray
}

class PanelViewModel: ObservableObject {
    
    @Published var isExpanded: Bool = false
    @Published var isPinned: Bool = false
    @Published var isMenuOrPopoverOpen: Bool = false
    @Published var selectedTab: NotchTab = .nook
    
    var collapsedHeight: CGFloat = 32
    var collapsedWidth: CGFloat = 200
    
    var dynamicExpandedWidth: CGFloat {
        return 720
    }
    
    var dynamicExpandedHeight: CGFloat {
        return CGFloat(AppSettings.shared.expandedHeight)
    }
}
