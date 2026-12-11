// CalendarView.swift
// Vista del widget de Calendario: cabecera semanal deslizable y eventos del día seleccionado.

import SwiftUI
import AppKit
import Combine

/// Gestiona el desplazamiento horizontal con trackpad / ratón sobre la tira de días del calendario.
private final class CalendarScrollController: ObservableObject {
    @Published var liveDragOffset: CGFloat = 0

    var isHovering: Bool = false
    var isEnabled: Bool = true
    var onStepDay: ((Int) -> Void)?

    private var monitor: Any?
    private var accumulatedDeltaX: CGFloat = 0
    private let stepThreshold: CGFloat = 34

    func start() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            guard let self = self, self.isHovering, self.isEnabled else {
                return event
            }
            return self.handleScroll(event) ? nil : event
        }
    }

    func stop() {
        if let monitor = monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
        accumulatedDeltaX = 0
        liveDragOffset = 0
    }

    deinit {
        stop()
    }

    private func handleScroll(_ event: NSEvent) -> Bool {
        let dx = event.scrollingDeltaX
        let dy = event.scrollingDeltaY

        // Al terminar el gesto con trackpad devolvemos el desplazamiento visual a 0
        if event.phase == .ended || event.phase == .cancelled {
            resetVisualOffset()
            return abs(dx) > abs(dy)
        }

        // Ignoramos inercia residual para evitar saltos excesivos de muchos días
        guard event.momentumPhase.isEmpty else {
            return abs(dx) > abs(dy)
        }

        // Solo interceptamos gestos predominantemente horizontales
        guard abs(dx) > abs(dy), abs(dx) > 0.05 else {
            return false
        }

        if event.hasPreciseScrollingDeltas {
            accumulatedDeltaX += dx

            var stepped = false
            while accumulatedDeltaX <= -stepThreshold {
                accumulatedDeltaX += stepThreshold
                stepDay(by: 1)
                stepped = true
            }
            while accumulatedDeltaX >= stepThreshold {
                accumulatedDeltaX -= stepThreshold
                stepDay(by: -1)
                stepped = true
            }

            let clamped = max(-stepThreshold * 0.45, min(stepThreshold * 0.45, accumulatedDeltaX * 0.55))
            if stepped {
                liveDragOffset = clamped
            } else {
                withAnimation(.interactiveSpring(response: 0.16, dampingFraction: 0.85)) {
                    liveDragOffset = clamped
                }
            }
        } else {
            // Rueda de ratón discreta
            stepDay(by: dx < 0 ? 1 : -1)
        }

        return true
    }

    private func stepDay(by delta: Int) {
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        withAnimation(.spring(response: 0.24, dampingFraction: 0.86)) {
            onStepDay?(delta)
        }
    }

    func resetVisualOffset() {
        accumulatedDeltaX = 0
        withAnimation(.spring(response: 0.25, dampingFraction: 0.82)) {
            liveDragOffset = 0
        }
    }
}

struct CalendarView: View {
    @EnvironmentObject var manager: CalendarWidgetManager
    @ObservedObject var settings = AppSettings.shared
    @StateObject private var scrollController = CalendarScrollController()

    @State private var lastDragSteppedX: CGFloat = 0
    @State private var isHoveringMonth: Bool = false

    private let dragStepThreshold: CGFloat = 34

    var body: some View {
        GeometryReader { geo in
            VStack(alignment: .center, spacing: 6) {
                weekDaysHeader(availableWidth: geo.size.width)
                
                VStack(alignment: .center, spacing: 2) {
                    if manager.permissionDenied {
                        permissionPrompt
                    } else if manager.events.isEmpty {
                        emptyState
                    } else {
                        eventList
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        }
        .padding(.vertical, 4)
        .onAppear {
            scrollController.isEnabled = settings.calendarSwipeDays
            scrollController.onStepDay = { delta in
                manager.shiftDays(by: delta)
            }
            scrollController.start()
        }
        .onDisappear {
            scrollController.stop()
        }
        .onChange(of: settings.calendarSwipeDays) { _, newValue in
            scrollController.isEnabled = newValue
            if !newValue {
                scrollController.resetVisualOffset()
            }
        }
    }
    
    private func weekDaysHeader(availableWidth: CGFloat) -> some View {
        let radius: Int
        if availableWidth < 180 {
            radius = 1
        } else if availableWidth < 290 {
            radius = 2
        } else if availableWidth < 430 {
            radius = 3
        } else {
            radius = 4
        }
        
        let range = -radius...radius
        let monthFormat: Date.FormatStyle = availableWidth > 410 ? .dateTime.month(.wide) : .dateTime.month(.abbreviated)
        let activeDate = manager.selectedDate
        let accentBlue = Color(red: 0.2, green: 0.5, blue: 1.0)
        
        return HStack(alignment: .center, spacing: 14) {
            Button {
                guard !manager.isViewingToday else { return }
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                    manager.resetToToday()
                }
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(activeDate, format: monthFormat)
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(.white.opacity(isHoveringMonth && !manager.isViewingToday ? 0.85 : 1.0))
                        .layoutPriority(1)
                    
                    if !manager.isViewingToday {
                        Circle()
                            .fill(accentBlue)
                            .frame(width: 5, height: 5)
                            .offset(y: -2)
                    }
                }
            }
            .buttonStyle(.plain)
            .help(manager.isViewingToday ? "" : "Volver a hoy")
            .onHover { hovering in
                isHoveringMonth = hovering
                if !manager.isViewingToday {
                    if hovering { NSCursor.pointingHand.push() } else { NSCursor.pop() }
                }
            }
            
            HStack(spacing: 8) {
                ForEach(range, id: \.self) { offset in
                    let date = Calendar.current.date(byAdding: .day, value: offset, to: activeDate) ?? activeDate
                    let isSelected = offset == 0
                    let isToday = Calendar.current.isDateInToday(date)
                    
                    VStack(spacing: 3) {
                        Text(date, format: .dateTime.weekday(.abbreviated).locale(Locale(identifier: "en_US")))
                            .font(.system(size: 10, weight: isSelected ? .bold : .semibold))
                            .foregroundColor(
                                isSelected
                                    ? accentBlue
                                    : (isToday ? .white.opacity(0.65) : .white.opacity(0.3))
                            )
                            .textCase(.uppercase)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                        
                        Text(date, format: .dateTime.day())
                            .font(.system(size: 14, weight: isSelected ? .bold : (isToday ? .semibold : .regular)))
                            .foregroundColor(
                                isSelected
                                    ? accentBlue
                                    : (isToday ? .white.opacity(0.85) : .white.opacity(0.4))
                            )
                            .overlay(alignment: .bottom) {
                                if isToday && !isSelected {
                                    Circle()
                                        .fill(accentBlue)
                                        .frame(width: 4, height: 4)
                                        .offset(y: 5)
                                }
                            }
                    }
                    .frame(width: 28)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        guard settings.calendarSwipeDays, offset != 0 else { return }
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                            manager.shiftDays(by: offset)
                        }
                    }
                }
            }
            .offset(x: settings.calendarSwipeDays ? scrollController.liveDragOffset : 0)
            .clipped()
            .contentShape(Rectangle())
            .gesture(dayDragGesture)
            .onHover { hovering in
                scrollController.isHovering = hovering
            }
        }
    }
    
    private var dayDragGesture: some Gesture {
        DragGesture(minimumDistance: 6)
            .onChanged { value in
                guard settings.calendarSwipeDays else { return }
                var delta = value.translation.width - lastDragSteppedX
                
                while delta <= -dragStepThreshold {
                    lastDragSteppedX -= dragStepThreshold
                    delta += dragStepThreshold
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.86)) {
                        manager.shiftDays(by: 1)
                    }
                }
                while delta >= dragStepThreshold {
                    lastDragSteppedX += dragStepThreshold
                    delta -= dragStepThreshold
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.86)) {
                        manager.shiftDays(by: -1)
                    }
                }
                
                scrollController.liveDragOffset = max(-dragStepThreshold * 0.45, min(dragStepThreshold * 0.45, delta * 0.55))
            }
            .onEnded { _ in
                lastDragSteppedX = 0
                scrollController.resetVisualOffset()
            }
    }
    
    private var emptyState: some View {
        VStack(spacing: 2) {
            Image(systemName: "calendar.badge.checkmark")
                .font(.system(size: 14))
                .foregroundColor(.white.opacity(0.4))
            
            Text(emptyStateText)
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(.white.opacity(0.5))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .padding(.top, 2)
    }
    
    private var emptyStateText: String {
        if manager.isViewingToday {
            return "Nothing for today"
        }
        let formatted = manager.selectedDate.formatted(
            .dateTime.month(.abbreviated).day().locale(Locale(identifier: "en_US"))
        )
        return "Nothing for \(formatted)"
    }
    
    private var eventList: some View {
        VStack(spacing: 4) {
            ForEach(manager.events.prefix(2)) { event in
                HStack(spacing: 8) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(event.color)
                        .frame(width: 3, height: 16)
                    
                    VStack(alignment: .leading, spacing: 0) {
                        Text(event.title)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Text(event.timeString)
                            .font(.system(size: 11))
                            .foregroundColor(.white.opacity(0.5))
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: 200, alignment: .leading)
            }
        }
        .frame(maxWidth: .infinity, alignment: .center)
    }
    
    private var permissionPrompt: some View {
        Button("Permitir acceso al calendario") {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")!)
        }
        .font(.system(size: 12))
        .foregroundColor(.orange)
        .buttonStyle(.plain)
    }
}
