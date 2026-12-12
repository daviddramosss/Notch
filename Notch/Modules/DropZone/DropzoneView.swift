import SwiftUI
import UniformTypeIdentifiers
import AppKit

struct DropzoneView: View {
    @StateObject private var manager = DropzoneManager.shared
    var isCompact: Bool = false
    
    @State private var isTargetedFiles = false
    @State private var isTargetedAirDrop = false
    
    var body: some View {
        HStack(spacing: isCompact ? 12 : 16) {
            
            // IZQUIERDA: Files Tray
            DropTargetView(
                isTargeted: $isTargetedFiles,
                isEmpty: manager.items.isEmpty,
                icon: "tray",
                title: "Files Tray",
                subtitle: "Arrastra archivos aquí",
                cornerRadius: isCompact ? 22 : 16
            ) {
                if !manager.items.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(manager.items) { item in
                                VStack(spacing: 4) {
                                    Image(nsImage: item.icon)
                                        .resizable()
                                        .aspectRatio(contentMode: .fit)
                                        .frame(width: 32, height: 32)
                                    Text(item.title)
                                        .font(.system(size: 10, weight: .medium))
                                        .foregroundColor(.white.opacity(0.75))
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                        .frame(width: 58)
                                }
                                .foregroundColor(.white)
                                .onDrag {
                                    let provider = NSItemProvider(object: item.url as NSURL)
                                    provider.suggestedName = item.title
                                    return provider
                                }
                            }
                        }
                        .padding(.leading, 14)
                        .padding(.trailing, 38)
                    }
                    .frame(height: 56)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                    .overlay(alignment: .topTrailing) {
                        Button(action: { manager.clearAll() }) {
                            Image(systemName: "trash.fill")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(.red.opacity(0.85))
                                .frame(width: 24, height: 24)
                                .background(Color.white.opacity(0.1))
                                .clipShape(Circle())
                                .onHover { hovering in
                                    if hovering { NSCursor.pointingHand.push() }
                                    else { NSCursor.pop() }
                                }
                        }
                        .buttonStyle(.plain)
                        .help("Vaciar bandeja")
                        .padding(8)
                    }
                }
            }
            .onDrop(of: [.fileURL], isTargeted: $isTargetedFiles) { providers in
                return manager.handleDrop(providers: providers)
            }
            
            // DERECHA: AirDrop
            DropTargetView(
                isTargeted: $isTargetedAirDrop,
                isEmpty: true, // AirDrop siempre muestra el estado por defecto
                icon: "airplayaudio",
                title: "AirDrop",
                subtitle: airDropSubtitle,
                cornerRadius: isCompact ? 22 : 16
            ) {
                EmptyView()
            }
            .contentShape(RoundedRectangle(cornerRadius: isCompact ? 22 : 16, style: .continuous))
            .onTapGesture {
                manager.shareTrayItemsOrPickFilesForAirDrop()
            }
            .onHover { hovering in
                if hovering { NSCursor.pointingHand.push() }
                else { NSCursor.pop() }
            }
            .onDrop(of: [.fileURL], isTargeted: $isTargetedAirDrop) { providers in
                return manager.handleAirDrop(providers: providers)
            }
            
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, isCompact ? 18 : 22)
        .padding(.top, isCompact ? 4 : 10)
        .padding(.bottom, isCompact ? 18 : 16)
    }
    
    private var airDropSubtitle: String? {
        if let status = manager.airDropStatus {
            return status
        }
        if !manager.items.isEmpty {
            return "Clic para enviar (\(manager.items.count))"
        }
        return "Arrastra o haz clic"
    }
}

// MARK: - Componente Reutilizable
struct DropTargetView<Content: View>: View {
    @Binding var isTargeted: Bool
    let isEmpty: Bool
    let icon: String
    let title: String
    let subtitle: String?
    let cornerRadius: CGFloat
    let content: Content
    
    init(
        isTargeted: Binding<Bool>,
        isEmpty: Bool,
        icon: String,
        title: String,
        subtitle: String?,
        cornerRadius: CGFloat = 16,
        @ViewBuilder content: () -> Content
    ) {
        self._isTargeted = isTargeted
        self.isEmpty = isEmpty
        self.icon = icon
        self.title = title
        self.subtitle = subtitle
        self.cornerRadius = cornerRadius
        self.content = content()
    }
    
    var body: some View {
        ZStack {
            Color(white: 0.05)
            
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(Color.blue.opacity(0.08))
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(Color.blue, lineWidth: 2)
                )
                .opacity(isTargeted ? 1 : 0)
                .animation(.easeInOut(duration: 0.15), value: isTargeted)
            
            // Textos base
            VStack(spacing: 4) {
                if !isTargeted {
                    Image(systemName: icon)
                        .font(.system(size: 22))
                        .foregroundColor(.white.opacity(0.28))
                    Text(title)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(.white.opacity(0.65))
                    if let subtitle = subtitle {
                        Text(subtitle)
                            .font(.system(size: 10.5))
                            .foregroundColor(.white.opacity(0.4))
                            .multilineTextAlignment(.center)
                    }
                } else {
                    Image(systemName: "tray.and.arrow.down.fill")
                        .font(.system(size: 24))
                        .foregroundColor(.blue)
                    Text("¡Suelta el archivo aquí!")
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundColor(.blue)
                }
            }
            .padding(.horizontal, 12)
            .opacity(isTargeted ? 1 : (isEmpty ? 1 : 0))
            
            // Archivos guardados
            content
                .opacity(isTargeted ? 0 : (isEmpty ? 0 : 1))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}
