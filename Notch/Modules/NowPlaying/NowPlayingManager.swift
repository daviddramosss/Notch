
// NowPlayingManager.swift
// Gestiona el estado de reproducción multimedia, metadatos y carátulas.

import AppKit
import Combine
import SwiftUI

enum MusicSource {
    case appleMusic
    case spotify
    case other
    case none
}

class NowPlayingManager: NSObject, ObservableObject, NotchWidget {
    let id = WidgetID.nowPlaying
    let title = "Now Playing"
    let requiresPermission = false
    
    @Published var isEnabled: Bool = true
    @Published var songTitle: String = ""
    @Published var artist: String = ""
    @Published var album: String = ""
    @Published var artwork: NSImage? = nil
    @Published var artworkAccentColor: Color = .white
    @Published var isPlaying: Bool = false
    @Published var elapsed: Double = 0
    @Published var duration: Double = 0
    
    @Published var source: MusicSource = .none
    @Published var isDraggingSlider: Bool = false
    // Indica a la View si hay un reproductor nativo controlable.
    // Si es false, los botones se desactivan para no enviar comandos al navegador.
    @Published var canControlPlayback: Bool = false
    
    private var progressTimer: Timer?
    private var initialFetchTask: Task<Void, Never>?
    private var trackStartDate: Date?
    private var trackElapsedAtStart: Double = 0
    
    // [FIX-1.1] Identidad compuesta de pista.
    // Antes solo comparábamos el título, lo cual fallaba con pistas
    // de nombre idéntico (remixes, "Intro", versiones live).
    // Ahora combinamos título + artista + álbum como clave única.
    private var currentTrackKey: String = ""
    
    // [FIX-1.3] Token de generación para invalidar fetches obsoletos.
    // Cada cambio de pista incrementa este contador. Cada descarga de
    // artwork captura el valor al inicio y lo compara al terminar.
    // Si no coincide, el resultado se descarta silenciosamente.
    // Esto elimina la race condition A→B→C sin necesidad de cancelar tasks.
    private var artworkFetchGeneration: UInt64 = 0
    
    override init() {
        super.init()
    }
    
    func activate() {
        setupDistributedNotifications()
        fetchInitialState()
        startProgressTimer()
    }
    
    func deactivate() {
        initialFetchTask?.cancel()
        initialFetchTask = nil
        progressTimer?.invalidate()
        progressTimer = nil
        DistributedNotificationCenter.default().removeObserver(self)
        clear()
    }
    
    // MARK: - Notificaciones Distribuidas
    private func setupDistributedNotifications() {
        let center = DistributedNotificationCenter.default()
        center.addObserver(self, selector: #selector(spotifyChanged(_:)), name: NSNotification.Name("com.spotify.client.PlaybackStateChanged"), object: nil)
        center.addObserver(self, selector: #selector(appleMusicChanged(_:)), name: NSNotification.Name("com.apple.Music.playerInfo"), object: nil)
    }
    
    @objc private func appleMusicChanged(_ notification: Notification) {
        guard let info = notification.userInfo else { return }
        updateCoreState(info: info, newSource: .appleMusic)
    }
    
    @objc private func spotifyChanged(_ notification: Notification) {
        guard let info = notification.userInfo else { return }
        updateCoreState(info: info, newSource: .spotify)
    }
    
    private func updateCoreState(info: [AnyHashable: Any], newSource: MusicSource) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            
            self.source = newSource
            
            if self.isDraggingSlider { return }
            
            let newTitle  = info["Name"] as? String ?? ""
            let newArtist = info["Artist"] as? String ?? ""
            let newAlbum  = info["Album"] as? String ?? ""
            let state     = info["Player State"] as? String ?? ""
            let isSpotify = (newSource == .spotify)
            
            // [FIX-1.1] Identidad compuesta en vez de solo título
            let incomingTrackKey = "\(newTitle)|\(newArtist)|\(newAlbum)"
            let trackDidChange = (incomingTrackKey != self.currentTrackKey)
            
            if trackDidChange {
                self.currentTrackKey = incomingTrackKey
                
                // [FIX-1.2] Invalida la carátula ANTES de pedir la nueva.
                // La View verá nil y mostrará el placeholder inmediatamente,
                // eliminando el estado visual "carátula vieja con título nuevo".
                self.artwork = nil
                
                // [FIX-1.3] Incrementa la generación para matar fetches en vuelo
                self.artworkFetchGeneration &+= 1
                let fetchGen = self.artworkFetchGeneration
                
                self.elapsed = 0
                self.trackStartDate = (state == "Playing" || state == "Playing ") ? Date() : nil
                self.trackElapsedAtStart = 0
                
                if isSpotify {
                    // Intento 1: URL directa de la notificación (clave variable entre versiones)
                    let artURLString = info["art_url"] as? String
                        ?? info["Album Art URL"] as? String
                        ?? info["artUrl"] as? String
                    
                    if let urlStr = artURLString, let url = URL(string: urlStr) {
                        self.fetchArtwork(from: url, generation: fetchGen)
                    } else {
                        // Intento 2: AppleScript directo a Spotify (100% fiable)
                        self.fetchSpotifyArtwork(generation: fetchGen)
                    }
                } else {
                    self.fetchArtworkFromMusicApp(generation: fetchGen)
                }
            }
            
            self.songTitle = newTitle
            self.artist    = newArtist
            self.album     = newAlbum
            
            if let dur = info["Total Time"] as? Double, !isSpotify {
                self.duration = dur / 1000.0
            } else if let dur = info["Duration"] as? Double, isSpotify {
                self.duration = dur > 10000 ? dur / 1000.0 : dur
            }
            
            if let pos = info["Current Position"] as? Double, !isSpotify {
                self.elapsed = pos
                self.trackElapsedAtStart = pos
                self.trackStartDate = (state == "Playing" || state == "Playing ") ? Date() : nil
            }
            
            let wasPlaying = self.isPlaying
            self.isPlaying = (state == "Playing" || state == "Playing ")
            
            if self.isPlaying && !wasPlaying {
                self.trackStartDate = Date()
                self.trackElapsedAtStart = self.elapsed
            } else if !self.isPlaying {
                self.trackStartDate = nil
            }
            
            if isSpotify { self.fetchSpotifyPosition() }
            
            self.refreshCanControlPlayback()
        }
    }
    
    // MARK: - Targeting de comandos por app nativa
        
        private enum PlaybackTarget {
            case spotify
            case appleMusic
            case unavailable
        }
        
        private func isAppRunning(bundleID: String) -> Bool {
            !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty
        }
        
        private func resolveActiveTarget() -> PlaybackTarget {
            let spotifyRunning = isAppRunning(bundleID: "com.spotify.client")
            let musicRunning = isAppRunning(bundleID: "com.apple.Music")
            
            // Prioriza la fuente que reportan las notificaciones
            switch source {
            case .spotify:
                if spotifyRunning { return .spotify }
                if musicRunning  { return .appleMusic }
            case .appleMusic:
                if musicRunning  { return .appleMusic }
                if spotifyRunning { return .spotify }
            default:
                // Sin fuente conocida — probamos en orden de preferencia
                if spotifyRunning { return .spotify }
                if musicRunning  { return .appleMusic }
            }
            
            return .unavailable
        }
        
        private func executeAppleScript(_ script: String) {
            DispatchQueue.global(qos: .userInitiated).async {
                var error: NSDictionary?
                NSAppleScript(source: script)?.executeAndReturnError(&error)
                if let err = error { print("Error AppleScript comando: \(err)") }
            }
        }
        
        private func refreshCanControlPlayback() {
            canControlPlayback = resolveActiveTarget() != .unavailable
        }
    
    // MARK: - El Reloj Matemático
    private func startProgressTimer() {
        progressTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            guard let self = self, self.isPlaying, let start = self.trackStartDate else { return }
            if self.isDraggingSlider { return }
            
            let realElapsed = self.trackElapsedAtStart + Date().timeIntervalSince(start)
            self.elapsed = self.duration > 0 ? min(realElapsed, self.duration) : realElapsed
        }
    }
    
    // MARK: - Arrastrar Barra (Seeking)
    func seekTo(seconds: Double) {
        self.elapsed = seconds
        self.trackElapsedAtStart = seconds
        if self.isPlaying { self.trackStartDate = Date() }
        
        let bundleID = (source == .appleMusic) ? "com.apple.Music" : "com.spotify.client"
        guard isAppRunning(bundleID: bundleID) else { return }
        
        let appName = (source == .appleMusic) ? "Music" : "Spotify"
        let script = """
        tell application "\(appName)" to set player position to \(seconds)
        """
        
        DispatchQueue.global(qos: .userInitiated).async {
            var error: NSDictionary?
            NSAppleScript(source: script)?.executeAndReturnError(&error)
            if let err = error { print(" Error en Seek: \(err)") }
        }
    }
    
    // MARK: - Descarga de Artwork (con protección de generación)
    
    // Todas las funciones de fetch reciben el token de generación.
    // Al completar, comprueban que la generación siga siendo la actual.
    // Si la pista cambió durante la descarga, el resultado se descarta.
    
    private func fetchArtwork(from url: URL, generation: UInt64) {
        URLSession.shared.dataTask(with: url) { [weak self] data, _, error in
            guard let self = self,
                  let data = data,
                  error == nil,
                  let image = NSImage(data: data) else { return }
            
            let accentColor = Self.extractVibrantAccentColor(from: image)
            
            DispatchQueue.main.async {
                // [FIX-1.3] ¿Sigue siendo la misma pista que pidió esta descarga?
                guard self.artworkFetchGeneration == generation else { return }
                self.artwork = image
                self.artworkAccentColor = accentColor
            }
        }.resume()
    }
    
    private func fetchArtworkFromMusicApp(generation: UInt64) {
        let script = """
        tell application "Music"
            try
                set theArtwork to raw data of artwork 1 of current track
                return theArtwork
            end try
        end tell
        """
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            
            // [FIX-1.3] Comprobación temprana antes de ejecutar AppleScript (caro)
            guard self.artworkFetchGeneration == generation else { return }
            
            guard let scriptObject = NSAppleScript(source: script) else { return }
            var error: NSDictionary?
            let descriptor = scriptObject.executeAndReturnError(&error)
            let data = descriptor.data
            let loadedImage = NSImage(data: data)
            let accentColor = loadedImage.map { Self.extractVibrantAccentColor(from: $0) }
            
            DispatchQueue.main.async {
                // [FIX-1.3] Comprobación tardía tras recibir el resultado
                guard self.artworkFetchGeneration == generation else { return }
                
                if let image = loadedImage {
                    self.artwork = image
                    self.artworkAccentColor = accentColor ?? .white
                } else {
                    // Fallback a iTunes Search API — pasa la misma generación
                    self.fetchArtworkFromiTunes(
                        title: self.songTitle,
                        artist: self.artist,
                        generation: generation
                    )
                }
            }
        }
    }
    
    // MARK: - Artwork directo de Spotify vía AppleScript
        private func fetchSpotifyArtwork(generation: UInt64) {
            guard isAppRunning(bundleID: "com.spotify.client") else {
                fetchArtworkFromiTunes(
                    title: self.songTitle,
                    artist: self.artist,
                    album: self.album,
                    generation: generation
                )
                return
            }
            
            let script = """
            tell application "Spotify" to return artwork url of current track
            """
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                guard let self = self else { return }
                guard self.artworkFetchGeneration == generation else { return }
                
                var error: NSDictionary?
                guard let result = NSAppleScript(source: script)?.executeAndReturnError(&error).stringValue,
                      !result.isEmpty,
                      let url = URL(string: result) else {
                    // Último recurso: iTunes Search API con álbum incluido
                    DispatchQueue.main.async {
                        guard self.artworkFetchGeneration == generation else { return }
                        self.fetchArtworkFromiTunes(
                            title: self.songTitle,
                            artist: self.artist,
                            album: self.album,
                            generation: generation
                        )
                    }
                    return
                }
                
                DispatchQueue.main.async {
                    guard self.artworkFetchGeneration == generation else { return }
                    self.fetchArtwork(from: url, generation: generation)
                }
            }
        }
    
    private func fetchArtworkFromiTunes(title: String, artist: String, album: String = "", generation: UInt64) {
            // Incluimos el álbum en la query para que iTunes devuelva el match correcto
            var searchParts = [title, artist]
            if !album.isEmpty { searchParts.append(album) }
            
            let term = searchParts.joined(separator: " ")
                .addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
            let urlStr = "https://itunes.apple.com/search?term=\(term)&limit=1&entity=song"
            guard let url = URL(string: urlStr) else { return }
            
            URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
                guard let self = self else { return }
                guard self.artworkFetchGeneration == generation else { return }
                
                guard let data = data,
                      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let results = json["results"] as? [[String: Any]],
                      let first = results.first,
                      let artUrlStr = first["artworkUrl100"] as? String else { return }
                
                let highResUrlStr = artUrlStr.replacingOccurrences(of: "100x100bb", with: "600x600bb")
                if let highResUrl = URL(string: highResUrlStr) {
                    self.fetchArtwork(from: highResUrl, generation: generation)
                }
            }.resume()
        }
    
    // MARK: - Posición inicial
    private func fetchInitialState() {
        initialFetchTask?.cancel()
        initialFetchTask = Task { @MainActor [weak self] in
            for await isComplete in PermissionsManager.shared.$initialCheckComplete.values {
                guard !Task.isCancelled else { break }
                if isComplete {
                    self?.fetchSpotifyPosition()
                    break
                }
            }
        }
    }
    
    private func fetchSpotifyPosition() {
        guard isAppRunning(bundleID: "com.spotify.client") else { return }
        
        let script = """
        tell application "Spotify" to return (player position as string) & "|" & ((duration of current track / 1000) as string)
        """
        DispatchQueue.global(qos: .background).async { [weak self] in
            var error: NSDictionary?
            if let result = NSAppleScript(source: script)?.executeAndReturnError(&error).stringValue {
                let parts = result.components(separatedBy: "|")
                if parts.count == 2, let pos = Double(parts[0]), let dur = Double(parts[1]), dur > 0 {
                    DispatchQueue.main.async {
                        self?.duration = dur
                        self?.elapsed = pos
                        self?.trackElapsedAtStart = pos
                        if self?.isPlaying == true { self?.trackStartDate = Date() }
                    }
                }
            }
        }
    }
    
    private func clear() {
        songTitle = ""; artist = ""; album = ""; artwork = nil
        artworkAccentColor = .white
        isPlaying = false; elapsed = 0; duration = 0
        trackStartDate = nil; trackElapsedAtStart = 0; source = .none
        currentTrackKey = ""
        artworkFetchGeneration &+= 1  // Invalida cualquier fetch en vuelo al limpiar
        canControlPlayback = false
    }
    
    // MARK: - Extracción de Color Dominante de la Carátula
    private static func extractVibrantAccentColor(from image: NSImage) -> Color {
        guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return .white
        }
        
        let size = 16
        let bytesPerRow = size * 4
        var pixels = [UInt8](repeating: 0, count: size * size * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: &pixels,
            width: size,
            height: size,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return .white
        }
        
        context.interpolationQuality = .medium
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: size, height: size))
        
        struct HueBucket {
            var weight: Double = 0
            var r: Double = 0
            var g: Double = 0
            var b: Double = 0
        }
        
        var buckets = Array(repeating: HueBucket(), count: 12)
        var fallbackWeight: Double = 0
        var fallbackR: Double = 0
        var fallbackG: Double = 0
        var fallbackB: Double = 0
        
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let a = Double(pixels[i + 3]) / 255.0
            guard a > 0.5 else { continue }
            let r = Double(pixels[i]) / 255.0
            let g = Double(pixels[i + 1]) / 255.0
            let b = Double(pixels[i + 2]) / 255.0
            
            let maxC = max(r, g, b)
            let minC = min(r, g, b)
            let delta = maxC - minC
            let brightness = maxC
            let saturation = maxC > 0 ? delta / maxC : 0
            
            guard brightness > 0.18 else { continue }
            
            fallbackWeight += brightness
            fallbackR += r * brightness
            fallbackG += g * brightness
            fallbackB += b * brightness
            
            guard saturation > 0.22 else { continue }
            
            var hue: Double = 0
            if delta > 0 {
                if maxC == r {
                    hue = ((g - b) / delta).truncatingRemainder(dividingBy: 6)
                } else if maxC == g {
                    hue = ((b - r) / delta) + 2
                } else {
                    hue = ((r - g) / delta) + 4
                }
                hue /= 6.0
                if hue < 0 { hue += 1.0 }
            }
            
            let bucketIndex = min(11, Int(hue * 12.0))
            let weight = (saturation * saturation) * (0.4 + 0.6 * brightness)
            buckets[bucketIndex].weight += weight
            buckets[bucketIndex].r += r * weight
            buckets[bucketIndex].g += g * weight
            buckets[bucketIndex].b += b * weight
        }
        
        let baseR: Double
        let baseG: Double
        let baseB: Double
        
        if let best = buckets.max(by: { $0.weight < $1.weight }), best.weight > 0.05 {
            baseR = best.r / best.weight
            baseG = best.g / best.weight
            baseB = best.b / best.weight
        } else if fallbackWeight > 0 {
            baseR = fallbackR / fallbackWeight
            baseG = fallbackG / fallbackWeight
            baseB = fallbackB / fallbackWeight
        } else {
            return .white
        }
        
        let nsColor = NSColor(srgbRed: baseR, green: baseG, blue: baseB, alpha: 1.0)
        var h: CGFloat = 0
        var s: CGFloat = 0
        var v: CGFloat = 0
        var alpha: CGFloat = 1
        nsColor.getHue(&h, saturation: &s, brightness: &v, alpha: &alpha)
        
        // Portadas en blanco y negro o muy neutras usan blanco limpio sobre el notch negro
        if s < 0.14 {
            return .white
        }
        
        let boostedBrightness = max(v, 0.84)
        let boostedSaturation = min(max(s * 1.15, 0.52), 0.95)
        return Color(hue: Double(h), saturation: Double(boostedSaturation), brightness: Double(boostedBrightness))
    }
    
    func makeView() -> some View { NowPlayingView().environmentObject(self) }
    
    // Comandos enrutados vía AppleScript a la app específica.
    // MRMediaRemoteSendCommand se elimina del path de comandos porque
    // envía al "Now Playing client" global del sistema (puede ser Chrome/Safari).
    func togglePlayPause() {
        switch resolveActiveTarget() {
        case .spotify:
            executeAppleScript("tell application \"Spotify\" to playpause")
        case .appleMusic:
            executeAppleScript("tell application \"Music\" to playpause")
        case .unavailable:
            break
        }
    }
    
    func skipNext() {
        switch resolveActiveTarget() {
        case .spotify:
            executeAppleScript("tell application \"Spotify\" to next track")
        case .appleMusic:
            executeAppleScript("tell application \"Music\" to next track")
        case .unavailable:
            break
        }
    }

    func skipPrevious() {
        switch resolveActiveTarget() {
        case .spotify:
            executeAppleScript("tell application \"Spotify\" to previous track")
        case .appleMusic:
            executeAppleScript("tell application \"Music\" to previous track")
        case .unavailable:
            break
        }
    }
    // MARK: - [FEATURE-3] Deep Linking a la app de origen
    func openSourceApp() {
        let appName: String
        let bundleID: String
        switch resolveActiveTarget() {
        case .spotify:
            appName = "Spotify"
            bundleID = "com.spotify.client"
        case .appleMusic:
            appName = "Music"
            bundleID = "com.apple.Music"
        case .unavailable:
            return
        }
        
        // AppleScript fuerza desminiaturizar + traer al frente en un solo paso
        let script = """
        tell application "\(appName)"
            reopen
            activate
        end tell
        """
        
        DispatchQueue.global(qos: .userInitiated).async {
            var error: NSDictionary?
            NSAppleScript(source: script)?.executeAndReturnError(&error)
            
            // Cinturón de seguridad: activate nativo por si AppleScript tarda
            DispatchQueue.main.async {
                NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
                    .first?
                    .activate()
            }
        }
    }
}
