// CalendarWidgetManager.swift
import EventKit
import Combine
import SwiftUI

struct CalendarEvent: Identifiable {
    let id:        String
    let title:     String
    let startDate: Date
    let endDate:   Date
    let color:     Color
    let isAllDay:  Bool

    var timeString: String {
        if isAllDay { return "Todo el día" }
        let f = DateFormatter()
        f.timeStyle = .short
        f.locale = .current
        return "\(f.string(from: startDate)) – \(f.string(from: endDate))"
    }

    var isNow: Bool {
        let now = Date()
        return startDate <= now && endDate >= now
    }

    var startsInMinutes: Int {
        Int(startDate.timeIntervalSinceNow / 60)
    }
}

class CalendarWidgetManager: ObservableObject, NotchWidget {

    let id:    WidgetID = .calendar
    let title  = "Calendario"
    let requiresPermission = true

    @Published var isEnabled:        Bool             = true
    @Published var events:           [CalendarEvent]  = []
    @Published var permissionDenied: Bool             = false
    @Published var selectedDayOffset: Int             = 0

    var selectedDate: Date {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        return calendar.date(byAdding: .day, value: selectedDayOffset, to: today) ?? today
    }

    var isViewingToday: Bool {
        selectedDayOffset == 0
    }

    private let store = EKEventStore()
    private var refreshTimer: Timer?
    private var permissionObserverTask: Task<Void, Never>?
    private var settingsCancellable: AnyCancellable?
    private var isMonitoringEvents: Bool = false
    private var lastShowAllDay: Bool = AppSettings.shared.calendarShowAllDay

    // MARK: - Ciclo de vida

    func activate() {
        permissionObserverTask?.cancel()
        permissionObserverTask = Task { @MainActor [weak self] in
            for await status in PermissionsManager.shared.$calendar.values {
                guard !Task.isCancelled, let self = self else { break }
                
                switch status {
                case .granted:
                    self.permissionDenied = false
                    if !self.isMonitoringEvents {
                        self.isMonitoringEvents = true
                        self.loadEvents()
                        self.scheduleRefresh()
                    }
                case .denied:
                    self.permissionDenied = true
                case .notDetermined:
                    break
                }
            }
        }

        settingsCancellable?.cancel()
        lastShowAllDay = AppSettings.shared.calendarShowAllDay
        settingsCancellable = AppSettings.shared.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                DispatchQueue.main.async {
                    guard let self = self else { return }
                    if !AppSettings.shared.calendarSwipeDays && self.selectedDayOffset != 0 {
                        self.resetToToday()
                    }
                    let currentShowAllDay = AppSettings.shared.calendarShowAllDay
                    if currentShowAllDay != self.lastShowAllDay {
                        self.lastShowAllDay = currentShowAllDay
                        self.loadEvents()
                    }
                }
            }
    }

    func deactivate() {
        permissionObserverTask?.cancel()
        permissionObserverTask = nil
        settingsCancellable?.cancel()
        settingsCancellable = nil
        isMonitoringEvents = false
        refreshTimer?.invalidate()
        refreshTimer = nil
        selectedDayOffset = 0
        events = []
    }

    // MARK: - Navegación de días

    func selectDay(offset: Int) {
        guard offset != selectedDayOffset else { return }
        selectedDayOffset = offset
        loadEvents()
    }

    func shiftDays(by delta: Int) {
        guard delta != 0 else { return }
        selectDay(offset: selectedDayOffset + delta)
    }

    func resetToToday() {
        selectDay(offset: 0)
    }

    // MARK: - Carga de eventos

    private func loadEvents() {
        guard isMonitoringEvents else { return }

        let calendar = Calendar.current
        let startOfDay = calendar.startOfDay(for: selectedDate)

        guard let endOfDay = calendar.date(
            byAdding: .day, value: 1, to: startOfDay
        ) else { return }

        let predicate = store.predicateForEvents(
            withStart: startOfDay,
            end: endOfDay,
            calendars: nil  // nil = todos los calendarios activos
        )

        let showAllDay = AppSettings.shared.calendarShowAllDay
        let raw = store.events(matching: predicate)
            .filter { showAllDay || !$0.isAllDay }
            .sorted { $0.startDate < $1.startDate }

        DispatchQueue.main.async { [weak self] in
            self?.events = raw.map { ek in
                CalendarEvent(
                    id:        ek.eventIdentifier,
                    title:     ek.title ?? "Sin título",
                    startDate: ek.startDate,
                    endDate:   ek.endDate,
                    color:     Color(cgColor: ek.calendar.cgColor),
                    isAllDay:  ek.isAllDay
                )
            }
        }
    }

    private func scheduleRefresh() {
        // Refresca al inicio de cada minuto para que los tiempos sean precisos
        let now = Date()
        let calendar = Calendar.current
        guard let nextMinute = calendar.nextDate(
            after: now,
            matching: DateComponents(second: 0),
            matchingPolicy: .nextTime
        ) else { return }

        let delay = nextMinute.timeIntervalSince(now)
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self = self, self.isMonitoringEvents else { return }
            self.loadEvents()
            // A partir de aquí, cada 60 s
            self.refreshTimer?.invalidate()
            self.refreshTimer = Timer.scheduledTimer(
                withTimeInterval: 60,
                repeats: true
            ) { [weak self] _ in self?.loadEvents() }
        }
    }

    func makeView() -> some View {
        CalendarView().environmentObject(self)
    }
}
