// DropzoneManager.swift
// Gestión de elementos arrastrados (drag and drop) y compartición mediante AirDrop.

import SwiftUI
import AppKit
import UniformTypeIdentifiers
import Combine

struct DroppedItem: Identifiable {
    let id = UUID()
    let url: URL
    let title: String
    let icon: NSImage
}

class DropzoneManager: NSObject, ObservableObject, NSSharingServiceDelegate {
    static let shared = DropzoneManager()
    
    @Published var items: [DroppedItem] = []
    @Published var airDropStatus: String? = nil
    
    // Retenemos la instancia activa de NSSharingService para evitar que se libere
    // antes de que macOS muestre y complete la ventana de AirDrop.
    private var activeSharingService: NSSharingService?
    private var statusResetWorkItem: DispatchWorkItem?
    
    func handleDrop(providers: [NSItemProvider]) -> Bool {
        let validProviders = providers.filter { canExtractFileURL(from: $0) }
        guard !validProviders.isEmpty else { return false }
        
        extractFileURLs(from: validProviders) { [weak self] urls in
            guard let self = self, !urls.isEmpty else { return }
            for url in urls {
                let title = url.lastPathComponent
                let icon = NSWorkspace.shared.icon(forFile: url.path)
                if !self.items.contains(where: { $0.url == url }) {
                    self.items.append(DroppedItem(url: url, title: title, icon: icon))
                }
            }
        }
        return true
    }
    
    func handleAirDrop(providers: [NSItemProvider]) -> Bool {
        let validProviders = providers.filter { canExtractFileURL(from: $0) }
        guard !validProviders.isEmpty else { return false }
        
        extractFileURLs(from: validProviders) { [weak self] urls in
            guard let self = self, !urls.isEmpty else {
                self?.showTemporaryAirDropStatus("No se pudo leer el archivo")
                return
            }
            self.shareViaAirDrop(urls: urls)
        }
        return true
    }
    
    func shareTrayItemsOrPickFilesForAirDrop() {
        if !items.isEmpty {
            shareViaAirDrop(urls: items.map(\.url))
            return
        }
        
        let openPanel = NSOpenPanel()
        openPanel.title = "Enviar por AirDrop"
        openPanel.prompt = "Enviar"
        openPanel.canChooseFiles = true
        openPanel.canChooseDirectories = true
        openPanel.allowsMultipleSelection = true
        
        NSApp.activate(ignoringOtherApps: true)
        openPanel.begin { [weak self] response in
            guard response == .OK, !openPanel.urls.isEmpty else { return }
            self?.shareViaAirDrop(urls: openPanel.urls)
        }
    }
    
    func shareViaAirDrop(urls: [URL]) {
        let validURLs = urls
            .map { (($0 as NSURL).filePathURL ?? $0).standardizedFileURL }
            .filter { FileManager.default.fileExists(atPath: $0.path) }
        
        guard !validURLs.isEmpty else {
            showTemporaryAirDropStatus("Archivo no encontrado")
            return
        }
        
        guard let sharingService = NSSharingService(named: .sendViaAirDrop),
              sharingService.canPerform(withItems: validURLs) else {
            showTemporaryAirDropStatus("AirDrop no disponible")
            return
        }
        
        sharingService.delegate = self
        activeSharingService = sharingService
        showTemporaryAirDropStatus("Abriendo AirDrop...")
        
        // Activamos la app antes de lanzar el servicio para que la ventana de AirDrop
        // aparezca siempre al frente (NSPanel es nonactivatingPanel).
        NSApp.activate(ignoringOtherApps: true)
        sharingService.perform(withItems: validURLs)
    }
    
    func clearAll() {
        items.removeAll()
    }
    
    // MARK: - NSSharingServiceDelegate
    
    func sharingService(_ sharingService: NSSharingService, didShareItems items: [Any]) {
        activeSharingService = nil
        showTemporaryAirDropStatus("Enviado por AirDrop")
    }
    
    func sharingService(_ sharingService: NSSharingService, didFailToShareItems items: [Any], error: any Error) {
        activeSharingService = nil
        let nsError = error as NSError
        if nsError.code != NSUserCancelledError {
            print("[AirDrop] Error al compartir: \(error.localizedDescription)")
            showTemporaryAirDropStatus("Error al compartir")
        } else {
            clearAirDropStatus()
        }
    }
    
    // MARK: - Extracción robusta de URLs de archivo
    
    private func canExtractFileURL(from provider: NSItemProvider) -> Bool {
        provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier)
            || provider.canLoadObject(ofClass: NSURL.self)
    }
    
    private func extractFileURLs(from providers: [NSItemProvider], completion: @escaping ([URL]) -> Void) {
        let group = DispatchGroup()
        let lock = NSLock()
        var extracted: [URL] = []
        
        for provider in providers {
            group.enter()
            
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                    if let url = Self.resolveURL(from: item) {
                        lock.lock()
                        extracted.append(url)
                        lock.unlock()
                    }
                    group.leave()
                }
            } else if provider.canLoadObject(ofClass: NSURL.self) {
                _ = provider.loadObject(ofClass: NSURL.self) { nsurl, _ in
                    if let url = Self.resolveURL(from: nsurl) {
                        lock.lock()
                        extracted.append(url)
                        lock.unlock()
                    }
                    group.leave()
                }
            } else {
                group.leave()
            }
        }
        
        group.notify(queue: .main) {
            // Eliminamos duplicados preservando el orden
            var seen = Set<URL>()
            let unique = extracted.filter { seen.insert($0).inserted }
            completion(unique)
        }
    }
    
    private static func resolveURL(from item: Any?) -> URL? {
        var rawURL: URL?
        if let url = item as? URL {
            rawURL = url
        } else if let nsurl = item as? NSURL {
            rawURL = nsurl as URL
        } else if let data = item as? Data {
            rawURL = URL(dataRepresentation: data, relativeTo: nil)
                ?? String(data: data, encoding: .utf8).flatMap { URL(string: $0.trimmingCharacters(in: .whitespacesAndNewlines)) }
        } else if let str = item as? String {
            rawURL = URL(string: str.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        
        guard let url = rawURL else { return nil }
        return ((url as NSURL).filePathURL ?? url).standardizedFileURL
    }
    
    private func showTemporaryAirDropStatus(_ message: String) {
        statusResetWorkItem?.cancel()
        airDropStatus = message
        let workItem = DispatchWorkItem { [weak self] in
            self?.airDropStatus = nil
        }
        statusResetWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5, execute: workItem)
    }
    
    private func clearAirDropStatus() {
        statusResetWorkItem?.cancel()
        airDropStatus = nil
    }
}
