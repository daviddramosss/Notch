// PanelWindowController.swift
// Controla el ciclo de vida, geometría y animaciones del NSPanel.

import AppKit
import SwiftUI
import Combine

@MainActor
class PanelWindowController {
    var panel: NSPanel!
    var viewModel: PanelViewModel
    private var cancellables = Set<AnyCancellable>()
    private var compactCollapseWorkItem: DispatchWorkItem?
    
    init(viewModel: PanelViewModel) {
        self.viewModel = viewModel
        setupPanel()
        setupBindings()
        refreshCompactNowPlayingState(immediate: true)
    }
    
    private func setupPanel() {
        guard let screen = NSScreen.main else { return }
        let initialRect = notchFrame(for: screen)
        
        panel = NSPanel(
            contentRect: initialRect,
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        
        panel.level = .statusBar
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        
        let rootView = NotchPanelView()
            .environmentObject(viewModel)
            .environmentObject(WidgetRegistry.shared)
        
        let hostingView = NSHostingView(rootView: rootView)
        panel.contentView = hostingView
        
        // SwiftUI recorta individualmente la tarjeta principal y la píldora flotante inferior
        // para permitir el hueco transparente entre ambas sin recortar sombras ni bordes.
        hostingView.wantsLayer = true
        hostingView.layer?.masksToBounds = false
        hostingView.layer?.cornerRadius = 0
        
        panel.orderFrontRegardless()
    }
    
    private func notchFrame(for screen: NSScreen) -> NSRect {
        if let notchArea = screen.auxiliaryTopLeftArea {
            let rightArea = screen.auxiliaryTopRightArea ?? .zero
            let notchWidth = screen.frame.width - notchArea.width - rightArea.width
            let notchX = notchArea.maxX
            
            if viewModel.collapsedHeight != notchArea.height {
                viewModel.collapsedHeight = notchArea.height
            }
            if viewModel.collapsedWidth != notchWidth {
                viewModel.collapsedWidth = notchWidth
            }
            
            return NSRect(
                x: notchX,
                y: screen.frame.maxY - notchArea.height,
                width: notchWidth,
                height: notchArea.height
            )
        }
        
        let fallbackWidth: CGFloat = 200
        if viewModel.collapsedHeight != 32 {
            viewModel.collapsedHeight = 32
        }
        if viewModel.collapsedWidth != fallbackWidth {
            viewModel.collapsedWidth = fallbackWidth
        }
        return NSRect(
            x: screen.frame.midX - fallbackWidth / 2,
            y: screen.frame.maxY - 32,
            width: fallbackWidth,
            height: 32
        )
    }
    
    private func setupBindings() {
        viewModel.$isExpanded
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.animatePanel(isExpansionChange: true)
            }
            .store(in: &cancellables)
        
        viewModel.$isCompactNowPlayingActive
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.animatePanel(isExpansionChange: false)
            }
            .store(in: &cancellables)
        
        viewModel.$selectedTab
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self = self, self.viewModel.isExpanded else { return }
                self.animatePanel(isExpansionChange: false)
            }
            .store(in: &cancellables)
        
        WidgetRegistry.shared.$activeWidgets
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.refreshCompactNowPlayingState(immediate: true)
                if self?.viewModel.isExpanded == true {
                    self?.animatePanel(isExpansionChange: false)
                }
            }
            .store(in: &cancellables)
        
        AppSettings.shared.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                // Esperamos al siguiente ciclo para que @AppStorage ya tenga el nuevo valor
                DispatchQueue.main.async {
                    self?.refreshCompactNowPlayingState(immediate: false)
                    self?.animatePanel(isExpansionChange: false)
                }
            }
            .store(in: &cancellables)
        
        if let nowPlayingManager = WidgetRegistry.shared.manager(for: .nowPlaying) as? NowPlayingManager {
            nowPlayingManager.$isPlaying
                .receive(on: DispatchQueue.main)
                .sink { [weak self] _ in
                    self?.refreshCompactNowPlayingState(immediate: false)
                }
                .store(in: &cancellables)
        }
    }
    
    private func refreshCompactNowPlayingState(immediate: Bool) {
        let isFeatureEnabled = AppSettings.shared.showCompactNowPlaying
        let isWidgetEnabled = WidgetRegistry.shared.activeWidgets.contains(.nowPlaying)
        let isPlaying = (WidgetRegistry.shared.manager(for: .nowPlaying) as? NowPlayingManager)?.isPlaying ?? false
        let shouldBeActive = isFeatureEnabled && isWidgetEnabled && isPlaying
        
        if shouldBeActive {
            compactCollapseWorkItem?.cancel()
            compactCollapseWorkItem = nil
            if !viewModel.isCompactNowPlayingActive {
                viewModel.isCompactNowPlayingActive = true
            }
        } else {
            if immediate || !isFeatureEnabled || !isWidgetEnabled {
                compactCollapseWorkItem?.cancel()
                compactCollapseWorkItem = nil
                if viewModel.isCompactNowPlayingActive {
                    viewModel.isCompactNowPlayingActive = false
                }
            } else if viewModel.isCompactNowPlayingActive {
                // Retraso breve al pausar para evitar parpadeos al cambiar de pista
                compactCollapseWorkItem?.cancel()
                let workItem = DispatchWorkItem { [weak self] in
                    Task { @MainActor in
                        guard let self = self else { return }
                        let stillPlaying = (WidgetRegistry.shared.manager(for: .nowPlaying) as? NowPlayingManager)?.isPlaying ?? false
                        if !stillPlaying {
                            self.viewModel.isCompactNowPlayingActive = false
                        }
                    }
                }
                compactCollapseWorkItem = workItem
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: workItem)
            }
        }
    }
    
    private func animatePanel(isExpansionChange: Bool) {
        guard let screen = NSScreen.main else { return }
        
        let targetFrame = currentTargetFrame(for: screen)
        
        let frameUnchanged = abs(panel.frame.origin.x - targetFrame.origin.x) < 0.5
            && abs(panel.frame.origin.y - targetFrame.origin.y) < 0.5
            && abs(panel.frame.width - targetFrame.width) < 0.5
            && abs(panel.frame.height - targetFrame.height) < 0.5
        
        if frameUnchanged {
            return
        }
        
        NSAnimationContext.runAnimationGroup { context in
            context.duration = isExpansionChange ? 0.3 : 0.26
            context.timingFunction = isExpansionChange
                ? CAMediaTimingFunction(controlPoints: 0.34, 1.45, 0.64, 1.0)
                : CAMediaTimingFunction(controlPoints: 0.25, 1.0, 0.5, 1.0)
            context.allowsImplicitAnimation = true
            
            panel.animator().setFrame(targetFrame, display: true)
        }
    }
    
    private func currentTargetFrame(for screen: NSScreen) -> NSRect {
        let collapsed = notchFrame(for: screen)
        let activeNookWidgets = WidgetRegistry.shared.activeNookWidgets
        let adaptive = AppSettings.shared.adaptiveSingleWidgetWidth
        let targetWidth = viewModel.currentWidth(
            activeNookWidgets: activeNookWidgets,
            adaptiveSingleWidget: adaptive
        )
        let targetHeight = viewModel.currentHeight(
            activeNookWidgets: activeNookWidgets,
            adaptiveSingleWidget: adaptive
        )
        
        return NSRect(
            x: collapsed.midX - (targetWidth / 2),
            y: collapsed.maxY - targetHeight,
            width: targetWidth,
            height: targetHeight
        )
    }
}
