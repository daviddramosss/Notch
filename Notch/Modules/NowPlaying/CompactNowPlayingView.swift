// CompactNowPlayingView.swift
// Vista minimalista del reproductor en el notch cerrado: mini carátula a la izquierda y ecualizador coloreado a la derecha.

import SwiftUI

struct CompactNowPlayingView: View {
    @EnvironmentObject var manager: NowPlayingManager
    let notchWidth: CGFloat
    let wingWidth: CGFloat
    let height: CGFloat
    let isPanelExpanded: Bool
    
    var body: some View {
        HStack(spacing: 0) {
            // Ala izquierda: mini carátula redondeada
            leftWing
                .frame(width: wingWidth, height: height)
            
            // Centro: espacio exacto reservado para el notch físico
            Color.clear
                .frame(width: notchWidth, height: height)
            
            // Ala derecha: ecualizador animado con el color dominante de la carátula
            rightWing
                .frame(width: wingWidth, height: height)
        }
        .frame(width: notchWidth + (wingWidth * 2), height: height)
    }
    
    private var leftWing: some View {
        Group {
            if let artwork = manager.artwork {
                Image(nsImage: artwork)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                ZStack {
                    Color(white: 0.16)
                    Image(systemName: "music.note")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.white.opacity(0.7))
                }
            }
        }
        .frame(width: 20, height: 20)
        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .stroke(Color.white.opacity(0.14), lineWidth: 0.5)
        )
        .padding(.leading, 4)
        .transition(.opacity.combined(with: .scale(scale: 0.85)))
        .animation(.easeInOut(duration: 0.25), value: manager.artwork != nil)
    }
    
    private var rightWing: some View {
        AudioEqualizerView(
            color: manager.artworkAccentColor,
            isAnimating: manager.isPlaying && !isPanelExpanded
        )
        .padding(.trailing, 4)
    }
}

struct AudioEqualizerView: View {
    let color: Color
    let isAnimating: Bool
    var barCount: Int = 4
    var barWidth: CGFloat = 2.4
    var barSpacing: CGFloat = 2.2
    var minHeight: CGFloat = 3.5
    var maxHeight: CGFloat = 13.5
    
    private let frequencies: [Double] = [5.4, 7.1, 6.2, 8.0, 5.9, 7.5]
    private let phases: [Double]      = [0.0, 1.4, 2.7, 0.8, 2.1, 3.4]
    
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: !isAnimating)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            HStack(alignment: .center, spacing: barSpacing) {
                ForEach(0..<barCount, id: \.self) { idx in
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [color, color.opacity(0.75)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .frame(width: barWidth, height: barHeight(index: idx, time: t))
                }
            }
            .frame(height: maxHeight, alignment: .center)
        }
        .animation(.easeInOut(duration: 0.45), value: color)
        .animation(.easeInOut(duration: 0.2), value: isAnimating)
    }
    
    private func barHeight(index: Int, time: Double) -> CGFloat {
        guard isAnimating else { return minHeight }
        let freq = frequencies[index % frequencies.count]
        let phase = phases[index % phases.count]
        let primary = sin(time * freq + phase)
        let harmonic = sin(time * (freq * 0.53) + phase * 1.7)
        let normalized = (primary * 0.65 + harmonic * 0.35 + 1.0) * 0.5
        return minHeight + CGFloat(normalized) * (maxHeight - minHeight)
    }
}
