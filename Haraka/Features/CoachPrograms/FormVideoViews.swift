import AVKit
import CoreTransferable
import SwiftUI

// Building blocks for form-check videos (Screens 13.3 and 13.4).

/// A video the member picked, copied to a temporary file so it can be watched before it is sent.
nonisolated struct PickedVideo: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { received in
            // The system removes its own file as soon as this returns, so keep a copy.
            let copy = URL.temporaryDirectory
                .appending(path: "form-\(UUID().uuidString)")
                .appendingPathExtension(received.file.pathExtension)
            try FileManager.default.copyItem(at: received.file, to: copy)
            return PickedVideo(url: copy)
        }
    }

    /// The video shrunk to 720p. A phone's own 4K video is several times bigger, which would be
    /// slow to send and could pass Cloudinary's 100 MB limit.
    func smallerCopy() async throws -> Data {
        guard let export = AVAssetExportSession(asset: AVURLAsset(url: url), presetName: AVAssetExportPreset1280x720) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let output = URL.temporaryDirectory.appending(path: "upload-\(UUID().uuidString).mp4")
        defer { try? FileManager.default.removeItem(at: output) }
        try await export.export(to: output, as: .mp4)
        return try Data(contentsOf: output)
    }

    func deleteFile() {
        try? FileManager.default.removeItem(at: url)
    }
}

/// A video with play controls and full screen. Works for a picked file and for an uploaded one.
struct FormVideoPlayer: View {
    let url: URL

    @State private var player: AVPlayer?
    @State private var didFail = false

    var body: some View {
        ZStack {
            if let player {
                SystemVideoPlayer(player: player)
            } else if didFail {
                VStack(spacing: Spacing.small) {
                    Text("Couldn't load the video.")
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)
                    PillButton("Try Again") { Task { await load() } }
                }
            } else {
                ProgressView()
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 220)
        .background(.border)
        .clipShape(.rect(cornerRadius: Radius.small, style: .continuous))
        .task(id: url) { await load() }
        .onDisappear { player?.pause() }
    }

    private func load() async {
        didFail = false
        player = nil
        let asset = AVURLAsset(url: url)
        let isPlayable = (try? await asset.load(.isPlayable)) ?? false
        guard !Task.isCancelled else { return }
        if isPlayable {
            player = AVPlayer(playerItem: AVPlayerItem(asset: asset))
        } else {
            didFail = true
        }
    }
}

/// Apple's own player screen. SwiftUI's `VideoPlayer` has no full screen button on iOS; this one does.
private struct SystemVideoPlayer: UIViewControllerRepresentable {
    let player: AVPlayer

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let controller = AVPlayerViewController()
        controller.player = player
        controller.allowsPictureInPicturePlayback = false
        return controller
    }

    func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {
        if controller.player !== player { controller.player = player }
    }
}

/// The form-check video a client sent, with the exercise it shows (Screen 13.3).
struct FormVideoCard: View {
    let exercise: String
    let url: URL

    var body: some View {
        HarakaCard {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                Label {
                    Text("Form video · \(exercise)")
                        .font(.haraka.headline)
                        .foregroundStyle(.textPrimary)
                } icon: {
                    Image(symbol: .video)
                        .foregroundStyle(.igniteStrong)
                }
                FormVideoPlayer(url: url)
                    .accessibilityLabel("Form video of \(exercise)")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("review.video")
    }
}

#Preview("Form video") {
    FormVideoCard(exercise: "Goblet squat", url: URL(filePath: "/missing.mp4"))
        .padding()
        .background(.appBackground)
}

#Preview("Form video — Dark") {
    FormVideoCard(exercise: "Goblet squat", url: URL(filePath: "/missing.mp4"))
        .padding()
        .background(.appBackground)
        .preferredColorScheme(.dark)
}
