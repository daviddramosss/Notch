// NowPlayingView.swift
// Vista del reproductor de música: carátula, metadatos, ondas animadas, barra minimalista y controles de transporte.

import SwiftUI

struct NowPlayingView: View {
    @EnvironmentObject var manager: NowPlayingManager
    @ObservedObject var settings = AppSettings.shared
    var isCompactSingleWidget: Bool = false
    
    @State private var hoveredControl: String? = nil
    
    var body: some View {
        if isCompactSingleWidget {
            compactSingleWidgetBody
        } else {
            standardBody
        }
    }
    
    // MARK: - Diseño Minimalista (1 único widget)
    private var compactSingleWidgetBody: some View {
        VStack(spacing: 12) {
            // Fila 1: Carátula + Título/Artista + Ondas de audio coloreadas
            HStack(alignment: .center, spacing: 12) {
                if settings.nowPlayingShowArtwork {
                    artworkView(size: 50, cornerRadius: 12, showBadge: true)
                }
                
                VStack(alignment: .leading, spacing: 2) {
                    Text(manager.songTitle.isEmpty ? "Sin reproducción" : manager.songTitle)
                        .foregroundColor(.white)
                        .font(.system(size: 15, weight: .bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    
                    Text(manager.artist.isEmpty ? "NotchPanel" : manager.artist)
                        .foregroundColor(.white.opacity(0.6))
                        .font(.system(size: 13, weight: .medium))
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                
                AudioEqualizerView(
                    color: manager.artworkAccentColor,
                    isAnimating: manager.isPlaying,
                    barCount: 6,
                    barWidth: 2.5,
                    barSpacing: 2.4,
                    minHeight: 4,
                    maxHeight: 16
                )
                .opacity(manager.songTitle.isEmpty ? 0.25 : 1.0)
                .padding(.trailing, 2)
            }
            
            // Fila 2: Barra de progreso minimalista tipo cápsula
            if settings.nowPlayingShowProgress {
                progressRow
            }
            
            // Fila 3: Controles centrados de gran presencia
            if settings.nowPlayingShowControls {
                HStack(spacing: 28) {
                    transportButton(id: "prev", systemName: "backward.fill", iconSize: 19, action: manager.skipPrevious)
                    
                    Button(action: manager.togglePlayPause) {
                        Image(systemName: manager.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundColor(.white)
                            .frame(width: 42, height: 42)
                            .background(
                                Circle()
                                    .fill(Color.white.opacity(hoveredControl == "play" ? 0.22 : 0.08))
                            )
                            .scaleEffect(hoveredControl == "play" ? 1.05 : 1.0)
                            .animation(.easeOut(duration: 0.14), value: hoveredControl)
                    }
                    .buttonStyle(.plain)
                    .onHover { hovering in
                        hoveredControl = hovering ? "play" : (hoveredControl == "play" ? nil : hoveredControl)
                        if manager.canControlPlayback {
                            if hovering { NSCursor.pointingHand.push() } else { NSCursor.pop() }
                        }
                    }
                    
                    transportButton(id: "next", systemName: "forward.fill", iconSize: 19, action: manager.skipNext)
                }
                .opacity(manager.canControlPlayback ? 1.0 : 0.3)
                .allowsHitTesting(manager.canControlPlayback)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .padding(.horizontal, 6)
    }
    
    // MARK: - Diseño Estándar (Múltiples widgets)
    private var standardBody: some View {
        HStack(alignment: .center, spacing: 12) {
            if settings.nowPlayingShowArtwork {
                artworkView(size: 56, cornerRadius: 11, showBadge: true)
            }
            
            VStack(spacing: 9) {
                HStack(alignment: .center, spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(manager.songTitle.isEmpty ? "Sin reproducción" : manager.songTitle)
                            .foregroundColor(.white)
                            .font(.system(size: 14, weight: .bold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        
                        Text(manager.artist.isEmpty ? "NotchPanel" : manager.artist)
                            .foregroundColor(.white.opacity(0.6))
                            .font(.system(size: 12, weight: .medium))
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    
                    if manager.isPlaying {
                        AudioEqualizerView(
                            color: manager.artworkAccentColor,
                            isAnimating: manager.isPlaying,
                            barCount: 4,
                            barWidth: 2.2,
                            barSpacing: 2.0,
                            minHeight: 3.5,
                            maxHeight: 13
                        )
                        .padding(.trailing, 4)
                    }
                    
                    if settings.nowPlayingShowControls {
                        HStack(spacing: 10) {
                            transportButton(id: "prev_std", systemName: "backward.fill", iconSize: 14, action: manager.skipPrevious)
                            
                            Button(action: manager.togglePlayPause) {
                                Image(systemName: manager.isPlaying ? "pause.fill" : "play.fill")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundColor(.white)
                                    .frame(width: 32, height: 32)
                                    .background(
                                        Circle()
                                            .fill(Color.white.opacity(hoveredControl == "play_std" ? 0.24 : 0.12))
                                    )
                                    .animation(.easeOut(duration: 0.14), value: hoveredControl)
                            }
                            .buttonStyle(.plain)
                            .onHover { hovering in
                                hoveredControl = hovering ? "play_std" : (hoveredControl == "play_std" ? nil : hoveredControl)
                                if manager.canControlPlayback {
                                    if hovering { NSCursor.pointingHand.push() } else { NSCursor.pop() }
                                }
                            }
                            
                            transportButton(id: "next_std", systemName: "forward.fill", iconSize: 14, action: manager.skipNext)
                        }
                        .opacity(manager.canControlPlayback ? 1.0 : 0.3)
                        .allowsHitTesting(manager.canControlPlayback)
                    }
                }
                
                if settings.nowPlayingShowProgress {
                    progressRow
                }
            }
            .frame(maxWidth: .infinity)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 8)
        .padding(.horizontal, 4)
    }
    
    // MARK: - Componentes compartidos
    private var progressRow: some View {
        HStack(spacing: 10) {
            Text(formatTime(manager.elapsed))
                .foregroundColor(.white.opacity(0.55))
                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                .fixedSize()
            
            MediaProgressBar(
                value: Binding(
                    get: { manager.elapsed },
                    set: { newValue in
                        manager.isDraggingSlider = true
                        manager.elapsed = newValue
                    }
                ),
                total: max(1, manager.duration),
                isInteractive: manager.canControlPlayback && manager.duration > 0,
                onSeekCommit: { committedSeconds in
                    manager.seekTo(seconds: committedSeconds)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                        manager.isDraggingSlider = false
                    }
                }
            )
            
            Text(formatRemainingTime(elapsed: manager.elapsed, duration: manager.duration))
                .foregroundColor(.white.opacity(0.55))
                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                .fixedSize()
        }
    }
    
    private func transportButton(id: String, systemName: String, iconSize: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: iconSize, weight: .semibold))
                .foregroundColor(.white.opacity(hoveredControl == id ? 1.0 : 0.88))
                .frame(width: iconSize + 14, height: iconSize + 14)
                .contentShape(Rectangle())
                .scaleEffect(hoveredControl == id ? 1.08 : 1.0)
                .animation(.easeOut(duration: 0.14), value: hoveredControl)
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            hoveredControl = hovering ? id : (hoveredControl == id ? nil : hoveredControl)
            if manager.canControlPlayback {
                if hovering { NSCursor.pointingHand.push() } else { NSCursor.pop() }
            }
        }
    }
    
    private func artworkView(size: CGFloat, cornerRadius: CGFloat, showBadge: Bool) -> some View {
        ZStack(alignment: .bottomTrailing) {
            Group {
                if let artwork = manager.artwork {
                    Image(nsImage: artwork).resizable().aspectRatio(contentMode: .fill)
                } else {
                    ZStack {
                        Color(white: 0.15)
                        Image(systemName: "music.note.list")
                            .foregroundColor(Color(white: 0.35))
                            .font(.system(size: size * 0.42))
                    }
                }
            }
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(Color.white.opacity(0.1), lineWidth: 0.5)
            )
            
            if showBadge {
                sourceAppIcon.offset(x: 5, y: 5)
            }
        }
        .onTapGesture { manager.openSourceApp() }
        .onHover { hovering in
            if manager.canControlPlayback {
                if hovering { NSCursor.pointingHand.push() } else { NSCursor.pop() }
            }
        }
    }
    
    @ViewBuilder
    private var sourceAppIcon: some View {
        switch manager.source {
        case .appleMusic:
            ZStack {
                Circle().fill(.black).frame(width: 20, height: 20)
                Image(systemName: "applelogo").foregroundColor(.white).font(.system(size: 11))
            }
        case .spotify:
            ZStack {
                Circle().fill(.black).frame(width: 20, height: 20)
                Image("spotifyLogo")
                    .renderingMode(.original)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 14, height: 14)
            }
        default: EmptyView()
        }
    }
    
    private func formatTime(_ seconds: Double) -> String {
        guard seconds > 0 && !seconds.isNaN else { return "0:00" }
        let mins = Int(seconds) / 60
        let secs = Int(seconds) % 60
        return String(format: "%d:%02d", mins, secs)
    }
    
    private func formatRemainingTime(elapsed: Double, duration: Double) -> String {
        guard duration > 0 && !duration.isNaN else { return "-0:00" }
        let remaining = max(0, duration - elapsed)
        let mins = Int(remaining) / 60
        let secs = Int(remaining) % 60
        return String(format: "-%d:%02d", mins, secs)
    }
}

// MARK: - Barra de Progreso Minimalista (estilo cápsula sin tirador nativo)
struct MediaProgressBar: View {
    @Binding var value: Double
    let total: Double
    let isInteractive: Bool
    let onSeekCommit: (Double) -> Void
    
    @State private var isHovering = false
    @State private var isDragging = false
    
    private var progress: CGFloat {
        guard total > 0 else { return 0 }
        return CGFloat(min(max(value / total, 0), 1))
    }
    
    private var barHeight: CGFloat {
        (isHovering || isDragging) && isInteractive ? 7.5 : 5.5
    }
    
    var body: some View {
        GeometryReader { geo in
            let width = max(1, geo.size.width)
            let fillWidth = max(barHeight, width * progress)
            
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.2))
                    .frame(height: barHeight)
                
                Capsule()
                    .fill(Color.white.opacity(isHovering || isDragging ? 0.98 : 0.88))
                    .frame(width: progress > 0 ? min(width, fillWidth) : 0, height: barHeight)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        guard isInteractive else { return }
                        isDragging = true
                        let ratio = min(max(gesture.location.x / width, 0), 1)
                        value = Double(ratio) * total
                    }
                    .onEnded { gesture in
                        guard isInteractive else { return }
                        let ratio = min(max(gesture.location.x / width, 0), 1)
                        let target = Double(ratio) * total
                        value = target
                        isDragging = false
                        onSeekCommit(target)
                    }
            )
        }
        .frame(height: 16)
        .animation(.easeOut(duration: 0.14), value: barHeight)
        .onHover { hovering in
            isHovering = hovering
            if isInteractive {
                if hovering { NSCursor.pointingHand.push() } else { NSCursor.pop() }
            }
        }
    }
}
