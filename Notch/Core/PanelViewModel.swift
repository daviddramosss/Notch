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
    @Published var isCompactNowPlayingActive: Bool = false
    
    @Published var collapsedHeight: CGFloat = 32
    @Published var collapsedWidth: CGFloat = 200
    
    let fullExpandedWidth: CGFloat = 720
    let compactWingWidth: CGFloat = 38
    
    var compactExpandedWidth: CGFloat {
        min(fullExpandedWidth, max(340, CGFloat(AppSettings.shared.compactExpandedWidth)))
    }
    
    // Geometría de la píldora flotante inferior (modo compacto de 1 widget)
    let floatingDockGap: CGFloat = 8
    let floatingDockHeight: CGFloat = 36
    let floatingDockBottomMargin: CGFloat = 6
    
    var isCompactActivityVisible: Bool {
        !isExpanded && isCompactNowPlayingActive
    }
    
    var dynamicExpandedWidth: CGFloat {
        return fullExpandedWidth
    }
    
    var dynamicExpandedHeight: CGFloat {
        return CGFloat(AppSettings.shared.expandedHeight)
    }
    
    /// Verdadero cuando el usuario tiene un único widget en Nook y está activado el ancho compacto.
    /// Se mantiene consistente también al pasar a Tray para evitar saltos bruscos de ancho.
    func isSingleWidgetCompactMode(activeNookWidgets: [WidgetID], adaptiveSingleWidget: Bool) -> Bool {
        adaptiveSingleWidget && activeNookWidgets.count == 1
    }
    
    func cardHeight(activeNookWidgets: [WidgetID], adaptiveSingleWidget: Bool) -> CGFloat {
        if isSingleWidgetCompactMode(activeNookWidgets: activeNookWidgets, adaptiveSingleWidget: adaptiveSingleWidget) {
            return max(188, dynamicExpandedHeight)
        }
        return dynamicExpandedHeight
    }
    
    func currentWidth(activeNookWidgets: [WidgetID], adaptiveSingleWidget: Bool) -> CGFloat {
        if isExpanded {
            return isSingleWidgetCompactMode(activeNookWidgets: activeNookWidgets, adaptiveSingleWidget: adaptiveSingleWidget)
                ? compactExpandedWidth
                : fullExpandedWidth
        }
        if isCompactNowPlayingActive {
            return collapsedWidth + (compactWingWidth * 2)
        }
        return collapsedWidth
    }
    
    func currentHeight(activeNookWidgets: [WidgetID], adaptiveSingleWidget: Bool) -> CGFloat {
        guard isExpanded else { return collapsedHeight }
        let mainHeight = cardHeight(activeNookWidgets: activeNookWidgets, adaptiveSingleWidget: adaptiveSingleWidget)
        if isSingleWidgetCompactMode(activeNookWidgets: activeNookWidgets, adaptiveSingleWidget: adaptiveSingleWidget) {
            return mainHeight + floatingDockGap + floatingDockHeight + floatingDockBottomMargin
        }
        return mainHeight
    }
}
