import SwiftUI
import AVKit

/// Your shots, like the Photos app: a grid of squares; tap one to see it, swipe between them.
struct ShotsGallery: View {
    @ObservedObject var shots: Shots
    let say: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var open: UUID?

    private let cols = Array(repeating: GridItem(.flexible(), spacing: 2), count: 3)

    var body: some View {
        NavigationStack {
            ScrollView {
                if shots.list.isEmpty {
                    ContentUnavailableView("No shots yet", systemImage: "film", description: Text("Press the shutter to film a clip or take a photo."))
                        .padding(.top, 120)
                } else {
                    LazyVGrid(columns: cols, spacing: 2) {
                        ForEach(shots.list) { s in
                            Button { open = s.id } label: {
                                Color(white: 0.1).aspectRatio(1, contentMode: .fit)
                                    .overlay { if let t = s.thumb { Image(uiImage: t).resizable().scaledToFill() } }
                                    .clipped()
                                    .overlay(alignment: .bottomTrailing) {
                                        if !s.isPhoto {
                                            Text(String(format: "%d:%02d", Int(s.secs) / 60, Int(s.secs) % 60))
                                                .font(.caption2.weight(.semibold).monospacedDigit()).foregroundStyle(.white)
                                                .shadow(radius: 2).padding(5)
                                        }
                                    }
                                    .overlay(alignment: .bottomLeading) {
                                        if s.saved { Image(systemName: "checkmark.circle.fill").font(.caption).foregroundStyle(.white).shadow(radius: 2).padding(5) }
                                    }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .navigationTitle("Shots")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Camera") { dismiss() } } }
            .navigationDestination(item: $open) { id in ShotPager(shots: shots, start: id, say: say) }
        }
        .preferredColorScheme(.dark)
    }
}

/// One shot full screen; swipe sideways for the next.
struct ShotPager: View {
    @ObservedObject var shots: Shots
    @State var current: UUID
    let say: (String) -> Void
    @State private var asking = false
    @Environment(\.dismiss) private var dismiss

    init(shots: Shots, start: UUID, say: @escaping (String) -> Void) {
        self.shots = shots; self._current = State(initialValue: start); self.say = say
    }

    private var shot: Shot? { shots.list.first { $0.id == current } }

    var body: some View {
        TabView(selection: $current) {
            ForEach(shots.list) { s in
                ShotPage(shot: s, active: s.id == current).tag(s.id)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .background(Color.black.ignoresSafeArea())
        .navigationTitle(shot.map { $0.film } ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .bottomBar) {
                if let s = shot {
                    ShareLink(item: s.url) { Image(systemName: "square.and.arrow.up") }
                    Spacer()
                    Button {
                        shots.save(s) { ok in say(ok ? "Saved to Photos" : "Allow Photos in Settings to save.") }
                    } label: { Image(systemName: s.saved ? "checkmark.circle.fill" : "square.and.arrow.down") }
                    .disabled(s.saved)
                    .accessibilityLabel(s.saved ? "Saved to Photos" : "Save to Photos")
                    Spacer()
                    Button(role: .destructive) { asking = true } label: { Image(systemName: "trash") }
                        .accessibilityLabel("Delete")
                }
            }
        }
        .confirmationDialog("Delete this shot?", isPresented: $asking, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                guard let s = shot else { return }
                let i = shots.list.firstIndex(of: s) ?? 0
                shots.delete(s)
                if shots.list.isEmpty { dismiss() } else { current = shots.list[min(i, shots.list.count - 1)].id }
            }
        }
    }
}

private struct ShotPage: View {
    let shot: Shot
    let active: Bool
    @State private var player: AVPlayer?

    var body: some View {
        Group {
            if shot.isPhoto, let im = UIImage(contentsOfFile: shot.url.path) {
                Image(uiImage: im).resizable().scaledToFit()
            } else if let p = player {
                VideoPlayer(player: p)
            } else {
                Color.black
            }
        }
        .onAppear { if !shot.isPhoto && player == nil { player = AVPlayer(url: shot.url) } }
        .onChange(of: active) { _, a in if !a { player?.pause() } }
        .onDisappear { player?.pause() }
    }
}
