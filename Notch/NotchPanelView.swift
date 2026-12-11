// NotchPanelView.swift
// Vista principal en SwiftUI: renderiza la ventana, cabecera de navegación y distribución de widgets.

import SwiftUI

struct NotchPanelView: View {
    @EnvironmentObject var viewModel: PanelViewModel
    @EnvironmentObject var registry: WidgetRegistry
    @ObservedObject var settings = AppSettings.shared
    
    private var activeNookWidgets: [WidgetID] {
        registry.activeNookWidgets
    }
    
    private var isSingleWidgetCompact: Bool {
        viewModel.isSingleWidgetCompactMode(
            activeNookWidgets: activeNookWidgets,
            adaptiveSingleWidget: settings.adaptiveSingleWidgetWidth
        )
    }
    
    private var currentWidth: CGFloat {
        viewModel.currentWidth(
            activeNookWidgets: activeNookWidgets,
            adaptiveSingleWidget: settings.adaptiveSingleWidgetWidth
        )
    }
    
    private var currentCardHeight: CGFloat {
        viewModel.isExpanded
            ? viewModel.cardHeight(activeNookWidgets: activeNookWidgets, adaptiveSingleWidget: settings.adaptiveSingleWidgetWidth)
            : viewModel.collapsedHeight
    }
    
    private var totalHeight: CGFloat {
        viewModel.currentHeight(
            activeNookWidgets: activeNookWidgets,
            adaptiveSingleWidget: settings.adaptiveSingleWidgetWidth
        )
    }
    
    private var cardCornerRadius: CGFloat {
        guard viewModel.isExpanded else { return 12 }
        if isSingleWidgetCompact {
            return max(42, CGFloat(settings.cornerRadius))
        }
        return CGFloat(settings.cornerRadius)
    }
    
    private var topCornerRadius: CGFloat {
        guard viewModel.isExpanded else { return 0 }
        return cardCornerRadius
    }
    
    /// Desplaza ligeramente el borde superior de la tarjeta por encima del límite superior
    /// de la pantalla para que la parte superior quede más alta e integrada en el bisel,
    /// sin mover el contenido interior.
    private var topOvershoot: CGFloat {
        guard viewModel.isExpanded else { return 0 }
        return topCornerRadius * 0.38
    }
    
    private var cardShape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: topCornerRadius,
            bottomLeadingRadius: cardCornerRadius,
            bottomTrailingRadius: cardCornerRadius,
            topTrailingRadius: topCornerRadius,
            style: .continuous
        )
    }
    
    var body: some View {
        VStack(spacing: viewModel.floatingDockGap) {
            ZStack(alignment: .bottom) {
                ZStack(alignment: .top) {
                    panelBackground
                    
                    Group {
                        if viewModel.isExpanded {
                            expandedContent
                                .transition(.opacity.combined(with: .move(edge: .top)))
                        } else if viewModel.isCompactNowPlayingActive,
                                  let nowPlayingManager = registry.manager(for: .nowPlaying) as? NowPlayingManager {
                            CompactNowPlayingView(
                                notchWidth: viewModel.collapsedWidth,
                                wingWidth: viewModel.compactWingWidth,
                                height: viewModel.collapsedHeight,
                                isPanelExpanded: viewModel.isExpanded
                            )
                            .environmentObject(nowPlayingManager)
                            .transition(.opacity)
                        }
                    }
                    .frame(width: currentWidth, height: currentCardHeight, alignment: .top)
                    .padding(.top, topOvershoot)
                }
                .frame(width: currentWidth, height: currentCardHeight + topOvershoot, alignment: .top)
                .clipShape(cardShape)
                .overlay(
                    cardShape
                        .strokeBorder(
                            Color.white.opacity(viewModel.isExpanded ? 0.12 : 0),
                            lineWidth: 0.75
                        )
                )
            }
            .frame(width: currentWidth, height: currentCardHeight, alignment: .bottom)
            .clipped()
            
            if viewModel.isExpanded && isSingleWidgetCompact {
                FloatingCompactDock(
                    selectedTab: $viewModel.selectedTab,
                    isPinned: $viewModel.isPinned,
                    useMaterialBackground: settings.useMaterialBackground,
                    onOpenSettings: openSettings
                )
                .frame(height: viewModel.floatingDockHeight)
                .padding(.bottom, viewModel.floatingDockBottomMargin)
                .transition(.opacity.combined(with: .scale(scale: 0.92, anchor: .top)))
            }
        }
        .frame(width: currentWidth, height: totalHeight, alignment: .top)
        .ignoresSafeArea()
        .animation(.spring(response: 0.34, dampingFraction: 0.78), value: viewModel.isExpanded)
        .animation(.easeInOut(duration: 0.24), value: viewModel.isCompactNowPlayingActive)
        .animation(.easeInOut(duration: 0.24), value: currentWidth)
    }
    
    @ViewBuilder
    private var panelBackground: some View {
        if viewModel.isExpanded && settings.useMaterialBackground {
            Rectangle()
                .fill(.ultraThinMaterial)
                .environment(\.colorScheme, .dark)
        } else {
            Color.black
        }
    }
    
    private var expandedContent: some View {
        VStack(spacing: 0) {
            if !isSingleWidgetCompact {
                header
                    .frame(height: 28)
                    .padding(.horizontal, max(22, topCornerRadius * 0.72))
                    .padding(.top, 12)
            }
            
            Group {
                if viewModel.selectedTab == .nook {
                    nookContent
                } else {
                    DropzoneView(isCompact: isSingleWidgetCompact)
                }
            }
            .padding(.top, isSingleWidgetCompact ? max(24, viewModel.collapsedHeight - 2) : 0)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
    
    private var nookContent: some View {
        let horizontalPadding: CGFloat = isSingleWidgetCompact ? 18 : 20
        let innerWidth: CGFloat = max(120, currentWidth - (horizontalPadding * 2))
        let cameraWidth: CGFloat = isSingleWidgetCompact ? 104 : 92
        let dividerWidth: CGFloat = 16
        let totalDividersWidth = CGFloat(max(0, activeNookWidgets.count - 1)) * dividerWidth
        
        let hasCamera = activeNookWidgets.contains(.camera)
        let fixedPixels = (hasCamera ? cameraWidth : 0) + totalDividersWidth
        let availableForStretch = max(0, innerWidth - fixedPixels)
        
        let stretchables = activeNookWidgets.filter { $0 != .camera }
        let totalWeight = stretchables.reduce(0.0) { $0 + (settings.widgetWidths[$1.rawValue] ?? 0.3) }
        
        return HStack(alignment: .center, spacing: 0) {
            if !activeNookWidgets.isEmpty {
                ForEach(Array(activeNookWidgets.enumerated()), id: \.element) { index, id in
                    
                    if id == .camera {
                        widgetView(for: .camera)
                            .frame(width: cameraWidth, height: cameraWidth)
                            .clipped()
                    } else {
                        let weight = settings.widgetWidths[id.rawValue] ?? 0.3
                        let fraction = totalWeight > 0 ? (weight / totalWeight) : 1.0
                        let width = availableForStretch * CGFloat(fraction)
                        
                        widgetView(for: id)
                            .frame(width: width)
                            .clipped()
                    }
                    
                    if index < activeNookWidgets.count - 1 {
                        Divider()
                            .background(Color.white.opacity(0.15))
                            .frame(height: 50)
                            .padding(.horizontal, dividerWidth / 2)
                    }
                }
            } else {
                Text("No hay widgets activos")
                    .foregroundColor(.white.opacity(0.3))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(width: innerWidth)
        .frame(maxHeight: .infinity)
        .padding(.horizontal, horizontalPadding)
        .padding(.top, isSingleWidgetCompact ? 4 : 10)
        .padding(.bottom, isSingleWidgetCompact ? 16 : 16)
    }
    
    private var header: some View {
        HStack {
            HStack(spacing: 12) {
                HStack(spacing: 8) {
                    TabButton(title: "Nook", icon: "macwindow", isSelected: viewModel.selectedTab == .nook) {
                        withAnimation(.easeInOut(duration: 0.2)) { viewModel.selectedTab = .nook }
                    }
                    TabButton(title: "Tray", icon: "tray", isSelected: viewModel.selectedTab == .tray) {
                        withAnimation(.easeInOut(duration: 0.2)) { viewModel.selectedTab = .tray }
                    }
                }
                
                PinnedAppsHeaderView()
            }
            
            Spacer()
            
            SystemHeaderView()
                .padding(.trailing, 10)
            
            HStack(spacing: 8) {
                Button {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        viewModel.isPinned.toggle()
                    }
                } label: {
                    Image(systemName: viewModel.isPinned ? "pin.fill" : "pin")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(viewModel.isPinned ? .accentColor : .white.opacity(0.5))
                        .rotationEffect(.degrees(viewModel.isPinned ? 0 : 45))
                        .frame(width: 24, height: 24)
                        .background(viewModel.isPinned ? Color.white.opacity(0.14) : Color.clear)
                        .clipShape(Circle())
                        .onHover { hovering in
                            if hovering { NSCursor.pointingHand.push() }
                            else { NSCursor.pop() }
                        }
                }
                .buttonStyle(.plain)
                .help(viewModel.isPinned ? "Desfijar panel" : "Fijar panel abierto")
                
                Button(action: openSettings) {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 15))
                        .foregroundColor(.white.opacity(0.5))
                        .frame(width: 24, height: 24)
                        .onHover { hovering in
                            if hovering { NSCursor.pointingHand.push() }
                            else { NSCursor.pop() }
                        }
                }
                .buttonStyle(.plain)
                .help("Ajustes")
            }
        }
    }
    
    private func openSettings() {
        NSApp.activate(ignoringOtherApps: true)
        NotificationCenter.default.post(name: NSNotification.Name("OpenSettingsWindow"), object: nil)
    }
    
    @ViewBuilder
    private func widgetView(for id: WidgetID) -> some View {
        switch id {
        case .nowPlaying:
            if let manager = registry.manager(for: id) as? NowPlayingManager {
                NowPlayingView(isCompactSingleWidget: isSingleWidgetCompact)
                    .environmentObject(manager)
            }
        case .calendar:
            if let manager = registry.manager(for: id) as? CalendarWidgetManager {
                CalendarView().environmentObject(manager)
            }
        case .camera:
            if let manager = registry.manager(for: id) as? CameraManager {
                CameraView().environmentObject(manager)
            }
        default: EmptyView()
        }
    }
}

// MARK: - Píldora Flotante Inferior (Modo Compacto de 1 Widget)
struct FloatingCompactDock: View {
    @Binding var selectedTab: NotchTab
    @Binding var isPinned: Bool
    let useMaterialBackground: Bool
    let onOpenSettings: () -> Void
    
    @State private var hoveredID: String? = nil
    
    var body: some View {
        HStack(spacing: 4) {
            dockButton(
                id: "nook",
                icon: "house.fill",
                isActive: selectedTab == .nook,
                help: "Nook"
            ) {
                withAnimation(.easeInOut(duration: 0.2)) { selectedTab = .nook }
            }
            
            dockButton(
                id: "tray",
                icon: "tray.fill",
                isActive: selectedTab == .tray,
                help: "Tray"
            ) {
                withAnimation(.easeInOut(duration: 0.2)) { selectedTab = .tray }
            }
            
            Rectangle()
                .fill(Color.white.opacity(0.18))
                .frame(width: 1, height: 14)
                .padding(.horizontal, 3)
            
            dockButton(
                id: "pin",
                icon: isPinned ? "pin.fill" : "pin",
                isActive: isPinned,
                activeColor: .accentColor,
                rotation: isPinned ? 0 : 45,
                help: isPinned ? "Desfijar panel" : "Fijar panel abierto"
            ) {
                withAnimation(.easeInOut(duration: 0.15)) { isPinned.toggle() }
            }
            
            dockButton(
                id: "settings",
                icon: "gearshape.fill",
                isActive: false,
                help: "Ajustes",
                action: onOpenSettings
            )
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(
            Group {
                if useMaterialBackground {
                    Capsule()
                        .fill(.ultraThinMaterial)
                        .environment(\.colorScheme, .dark)
                } else {
                    Capsule()
                        .fill(Color.black)
                }
            }
        )
        .overlay(
            Capsule()
                .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.75)
        )
        .shadow(color: Color.black.opacity(0.32), radius: 8, x: 0, y: 3)
    }
    
    private func dockButton(
        id: String,
        icon: String,
        isActive: Bool,
        activeColor: Color = .white,
        rotation: Double = 0,
        help: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(isActive ? activeColor : .white.opacity(hoveredID == id ? 0.95 : 0.6))
                .rotationEffect(.degrees(rotation))
                .frame(width: 34, height: 28)
                .background(
                    Capsule()
                        .fill(
                            isActive
                                ? Color.white.opacity(0.22)
                                : (hoveredID == id ? Color.white.opacity(0.1) : Color.clear)
                        )
                )
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help(help)
        .onHover { hovering in
            hoveredID = hovering ? id : (hoveredID == id ? nil : hoveredID)
            if hovering { NSCursor.pointingHand.push() } else { NSCursor.pop() }
        }
    }
}

struct TabButton: View {
    let title: String
    let icon: String
    let isSelected: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                Text(title).fontWeight(.semibold)
            }
            .font(.system(size: 12))
            .foregroundColor(isSelected ? .white : .white.opacity(0.4))
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .background(isSelected ? Color.white.opacity(0.15) : Color.clear)
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}
