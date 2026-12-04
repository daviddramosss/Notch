// HoverDetector.swift
// Monitoriza eventos de cursor, clics y arrastre de archivos para expandir o contraer el panel.

import AppKit
import Combine
import SwiftUI

class HoverDetector {
    private weak var panel: NSPanel?
    private weak var viewModel: PanelViewModel?
    
    private var globalMonitor: Any?
    private var localMonitor: Any?
    
    private var wasInside: Bool = false
    private var expandTimer: Timer?
    
    // Estado para detectar arrastre activo de archivos sin falsos positivos
    private var lastDragChangeCount: Int = NSPasteboard(name: .drag).changeCount
    private var isDraggingFiles: Bool = false
    
    init(panel: NSPanel, viewModel: PanelViewModel) {
        self.panel = panel
        self.viewModel = viewModel
        setupMonitors()
    }
    
    deinit {
        if let gMonitor = globalMonitor { NSEvent.removeMonitor(gMonitor) }
        if let lMonitor = localMonitor { NSEvent.removeMonitor(lMonitor) }
        expandTimer?.invalidate()
    }
    
    private func setupMonitors() {
        let eventsToWatch: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .leftMouseDown, .leftMouseUp]
        
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: eventsToWatch) { [weak self] event in
            self?.handleMouseEvent(event)
        }
        
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: eventsToWatch) { [weak self] event in
            self?.handleMouseEvent(event)
            return event
        }
    }
    
    private func isMouseInside(includeDragApproachZone: Bool = false) -> Bool {
        guard let panel = panel else { return false }
        let mouseLoc = NSEvent.mouseLocation
        
        if panel.frame.contains(mouseLoc) {
            return true
        }
        
        // Al arrastrar un archivo con el panel cerrado, ampliamos la zona por debajo del notch
        // para abrir el panel antes de tocar el borde superior y evitar activar Mission Control.
        if includeDragApproachZone, let viewModel = viewModel, !viewModel.isExpanded {
            let approachWidth = max(panel.frame.width, 320)
            let approachExtraHeight: CGFloat = 56
            let approachRect = NSRect(
                x: panel.frame.midX - approachWidth / 2,
                y: panel.frame.minY - approachExtraHeight,
                width: approachWidth,
                height: panel.frame.height + approachExtraHeight
            )
            if approachRect.contains(mouseLoc) {
                return true
            }
        }
        
        for window in NSApp.windows where window.isVisible && window != panel {
            if window.title == "Ajustes de Notch" { continue }
            let className = String(describing: type(of: window))
            if className.contains("Popover") || window.parent == panel {
                if window.frame.contains(mouseLoc) {
                    return true
                }
            }
        }
        
        return false
    }
    
    private func updateFileDragState(for event: NSEvent) {
        switch event.type {
        case .leftMouseDown:
            lastDragChangeCount = NSPasteboard(name: .drag).changeCount
            isDraggingFiles = false
            
        case .leftMouseDragged:
            let dragPasteboard = NSPasteboard(name: .drag)
            if dragPasteboard.changeCount != lastDragChangeCount {
                lastDragChangeCount = dragPasteboard.changeCount
                let types = dragPasteboard.types ?? []
                isDraggingFiles = types.contains(.fileURL)
                    || types.contains(NSPasteboard.PasteboardType("NSFilenamesPboardType"))
            }
            
        case .leftMouseUp:
            isDraggingFiles = false
            
        default:
            break
        }
    }
    
    private func handleMouseEvent(_ event: NSEvent) {
        guard panel != nil, let viewModel = viewModel else { return }
        
        updateFileDragState(for: event)
        
        if viewModel.isMenuOrPopoverOpen {
            return
        }
        
        let isFileDragEvent = (event.type == .leftMouseDragged) && isDraggingFiles
        let isInside = isMouseInside(includeDragApproachZone: isFileDragEvent)
        let mode = AppSettings.shared.activationMode
        
        if event.type == .leftMouseDown {
            if isInside {
                if mode == .click {
                    setExpanded(true)
                } else if mode == .doubleClick && event.clickCount == 2 {
                    setExpanded(true)
                } else if mode == .hover {
                    setExpanded(true)
                }
            } else if !viewModel.isPinned {
                setExpanded(false)
            }
        }
        
        if event.type == .mouseMoved || event.type == .leftMouseDragged {
            if isFileDragEvent && isInside {
                wasInside = true
                cancelHoverTimer()
                if !viewModel.isExpanded || viewModel.selectedTab != .tray {
                    expandForFileDrop()
                }
                return
            }
            
            if isInside != wasInside {
                wasInside = isInside
                
                if isInside {
                    if mode == .hover {
                        startHoverTimer()
                    }
                } else {
                    cancelHoverTimer()
                    if !viewModel.isPinned {
                        setExpanded(false)
                    }
                }
            }
        }
    }
    
    private func expandForFileDrop() {
        DispatchQueue.main.async { [weak self] in
            guard let viewModel = self?.viewModel else { return }
            withAnimation(.spring(response: 0.3, dampingFraction: 0.78)) {
                viewModel.selectedTab = .tray
                if !viewModel.isExpanded {
                    viewModel.isExpanded = true
                }
            }
        }
    }
    
    private func startHoverTimer() {
        cancelHoverTimer()
        let delay = AppSettings.shared.hoverExpandDelay
        
        if delay <= 0 {
            setExpanded(true)
        } else {
            expandTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
                self?.setExpanded(true)
            }
        }
    }
    
    private func cancelHoverTimer() {
        expandTimer?.invalidate()
        expandTimer = nil
    }
    
    private func setExpanded(_ expand: Bool) {
        guard viewModel?.isExpanded != expand else { return }
        
        DispatchQueue.main.async { [weak self] in
            withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                self?.viewModel?.isExpanded = expand
            }
        }
    }
}
