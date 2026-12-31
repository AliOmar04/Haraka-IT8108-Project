import SwiftUI

/// The photos of a post, each whole and in its own shape, like Threads and Discord show them: one
/// photo as wide as the card allows, or several in a row to swipe through, all equally tall.
/// Tapping a photo opens it full screen (`PhotoViewer`).
///
/// The feed builds every card, so photos are only kept in memory while the card is near the screen.
struct PostPhotos: View {
    let photos: [PostPhoto]
    let author: String

    /// The photo open full screen.
    private struct OpenPhoto: Identifiable { let id: Int }

    /// Width divided by height of each photo, once it has loaded. Kept when the photos are let go,
    /// so the card doesn't change size.
    @State private var shapes: [Int: CGFloat] = [:]
    @State private var isNearScreen = false
    @State private var open: OpenPhoto?
    @Namespace private var transition

    /// The narrowest space for one photo. A taller photo is as high as this, and less wide.
    private static let tallestShape: CGFloat = 0.7
    /// The shape of the row: low enough that a normal landscape photo fits and the next one shows.
    private static let rowShape: CGFloat = 10 / 7

    var body: some View {
        Color.clear
            .aspectRatio(photos.count == 1 ? max(shape(of: 0), Self.tallestShape) : Self.rowShape, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .overlay(alignment: .leading) {
                if isNearScreen {
                    if photos.count == 1 { tile(0) } else { row }
                }
            }
            .onGeometryChange(for: Bool.self) { proxy in
                // Within one screen above or below what is visible.
                guard let screen = proxy.bounds(of: .scrollView(axis: .vertical)) else { return true }
                return screen.insetBy(dx: 0, dy: -screen.height).intersects(CGRect(origin: .zero, size: proxy.size))
            } action: { isNearScreen = $0 }
            .fullScreenCover(item: $open) { photo in
                PhotoViewer(photos: photos, author: author, page: photo.id)
                    .navigationTransition(.zoom(sourceID: photo.id, in: transition))
            }
    }

    /// Reaches the edges of the card, so photos slide out under them instead of stopping short.
    private var row: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: Spacing.small) {
                ForEach(photos.indices, id: \.self) { tile($0) }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.viewAligned)
        .scrollIndicators(.hidden)
        .contentMargins(.horizontal, Spacing.cardPadding, for: .scrollContent)
        .padding(.horizontal, -Spacing.cardPadding)
    }

    /// 3:4, the shape of most phone photos, until the photo has loaded.
    private func shape(of index: Int) -> CGFloat { shapes[index] ?? 3 / 4 }

    private func tile(_ index: Int) -> some View {
        PhotoImage(photo: photos[index]) { size in
            shapes[index] = size.width / size.height
        } picture: { image in
            Button {
                open = OpenPhoto(id: index)
            } label: {
                image
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Photo \(index + 1) of \(photos.count) from \(author)")
            .accessibilityHint("Opens the photo full screen")
            .accessibilityIdentifier("post.photo.\(index)")
        }
        .postPhotoTile(shape: shape(of: index))
        .matchedTransitionSource(id: index, in: transition)
    }
}

extension View {
    /// A photo's own shape with rounded corners. The thin line keeps a white photo visible on a white
    /// card; the grey only shows while the photo loads.
    func postPhotoTile(shape: CGFloat) -> some View {
        frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.border)
            .clipShape(.rect(cornerRadius: Radius.small, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.small, style: .continuous)
                    .strokeBorder(.border)
                    .allowsHitTesting(false)
            }
            .aspectRatio(shape, contentMode: .fit)
    }
}

/// A post's photos full screen: swipe between them, pinch or double-tap to zoom, and close with the
/// button or by dragging down.
struct PhotoViewer: View {
    let photos: [PostPhoto]
    let author: String
    @State var page: Int

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        TabView(selection: $page) {
            ForEach(photos.indices, id: \.self) { index in
                ZoomablePhoto(
                    photo: photos[index], isCurrent: index == page,
                    label: Text("Photo \(index + 1) of \(photos.count) from \(author)"), identifier: "viewer.photo.\(index)"
                )
                .tag(index)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: photos.count > 1 ? .always : .never))
        .ignoresSafeArea()
        .background(.black)
        .overlay(alignment: .topLeading) {
            Button {
                dismiss()
            } label: {
                Image(symbol: .close)
                    .font(.haraka.headline)
                    .foregroundStyle(.white)
                    .frame(width: Size.minTouchTarget, height: Size.minTouchTarget)
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .circle)
            .padding(Spacing.cardPadding)
            .accessibilityLabel("Close")
            .accessibilityIdentifier("viewer.close")
        }
        // The background is always black, so the controls and the status bar are light.
        .preferredColorScheme(.dark)
    }
}

/// One photo that can be zoomed. It sits in a scroll view that grows with the zoom, so a zoomed photo
/// can be moved around. Back at normal size the scrolling is off, so a swipe changes the photo.
private struct ZoomablePhoto: View {
    let photo: PostPhoto
    let isCurrent: Bool
    /// What VoiceOver reads, and what UI tests look for.
    let label: Text
    let identifier: String

    private static let maxZoom: CGFloat = 4
    @State private var zoom: CGFloat = 1
    /// The zoom when the pinch began.
    @State private var startZoom: CGFloat = 1

    var body: some View {
        GeometryReader { proxy in
            ScrollView([.horizontal, .vertical]) {
                PhotoImage(photo: photo, isFullSize: true) { image in
                    image
                        .scaledToFit()
                        .accessibilityLabel(label)
                        .accessibilityIdentifier(identifier)
                        .accessibilityZoomAction { action in
                            setZoom(min(max(zoom + (action.direction == .zoomIn ? 1 : -1), 1), Self.maxZoom))
                        }
                }
                .frame(width: proxy.size.width * zoom, height: proxy.size.height * zoom)
            }
            .scrollIndicators(.hidden)
            .scrollDisabled(zoom == 1)
            .defaultScrollAnchor(.center)
        }
        .contentShape(.rect)
        .onTapGesture(count: 2) {
            withAnimation(Motion.standard) { setZoom(zoom == 1 ? 2.5 : 1) }
        }
        .simultaneousGesture(
            MagnifyGesture()
                .onChanged { zoom = min(max(startZoom * $0.magnification, 1), Self.maxZoom) }
                .onEnded { _ in startZoom = zoom }
        )
        .onChange(of: isCurrent) { setZoom(1) }
    }

    private func setZoom(_ value: CGFloat) {
        zoom = value
        startZoom = value
    }
}

/// A whole photo, with a spinner while it loads and "Try Again" if it can't. In the feed it is a
/// smaller copy, which needs less data and memory; full screen it is the original.
private struct PhotoImage<Picture: View>: View {
    let photo: PostPhoto
    var isFullSize = false
    /// Tells the feed the photo's size once it is known.
    var onLoad: (CGSize) -> Void = { _ in }
    /// Wraps the loaded picture, for example in a button. "Try Again" stays outside it.
    @ViewBuilder let picture: (Image) -> Picture

    @State private var image: UIImage?
    @State private var didFail = false
    /// "Try Again" bumps this, which starts the loading again.
    @State private var retry = 0

    var body: some View {
        ZStack {
            if let image {
                picture(Image(uiImage: image).resizable())
            } else if didFail {
                Button("Try Again") { retry += 1 }
                    .font(.haraka.subheadline.weight(.semibold))
                    .foregroundStyle(.textLink)
                    .frame(minWidth: Size.minTouchTarget, minHeight: Size.minTouchTarget)
            } else {
                ProgressView()
            }
        }
        .task(id: retry) {
            guard image == nil else { return }
            didFail = false
            // A weak connection gets two more tries before the button shows.
            for attempt in 1...3 {
                // The last try asks for the original, in case the smaller copy can't be made.
                if let loaded = await photo.image(isFullSize: isFullSize, usesOriginal: attempt == 3) {
                    onLoad(loaded.size)
                    image = loaded
                    return
                }
                guard !Task.isCancelled else { return }
                if attempt < 3 { try? await Task.sleep(for: .seconds(1)) }
            }
            didFail = !Task.isCancelled
        }
    }
}

extension PostPhoto {
    /// The longest side of a photo in the feed, in pixels: sharp across an iPhone.
    static let feedSide = 1_080

    /// The photo, ready to draw, or `nil` if it can't be loaded. Decoding happens off the main thread,
    /// so scrolling stays smooth.
    /// - Parameter usesOriginal: downloads the original, also for the feed.
    func image(isFullSize: Bool, usesOriginal: Bool = false) async -> UIImage? {
        let data: Data?
        switch self {
        case .stored(let stored):
            data = stored
        case .online(let url):
            // Photos are kept in the phone's cache, so scrolling back doesn't download them again.
            let address = isFullSize || usesOriginal ? url : Self.feedAddress(of: url)
            guard let (body, response) = try? await URLSession.shared.data(from: address),
                  (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
            data = body
        }
        guard let data, let image = UIImage(data: data) else { return nil }
        let longest = max(image.size.width, image.size.height) * image.scale
        // iOS can't prepare every kind of picture (a PNG with a colour table, for example). Those are
        // still fine to show: they are decoded when drawn.
        guard !isFullSize, longest > CGFloat(Self.feedSide) else { return await image.byPreparingForDisplay() ?? image }
        let scale = CGFloat(Self.feedSide) / longest
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        return await image.byPreparingThumbnail(ofSize: size) ?? image
    }

    /// Cloudinary makes a smaller copy when the size is in the address. `c_limit` keeps the whole
    /// photo and never enlarges it, and `f_jpg` stops it from turning a simple picture into a PNG. Any other address stays as it is.
    static func feedAddress(of url: URL) -> URL {
        guard url.host() == "res.cloudinary.com" else { return url }
        let address = url.absoluteString.replacingOccurrences(
            of: "/image/upload/", with: "/image/upload/c_limit,w_\(feedSide),h_\(feedSide),f_jpg/"
        )
        return URL(string: address) ?? url
    }
}

#Preview("Photos") {
    let photos = SampleCommunity.photoPosts(around: .now)[2].photos.map(PostPhoto.stored)
    ScrollView {
        PostPhotos(photos: photos, author: "Noor A.").screenMargins()
        PostPhotos(photos: [photos[0]], author: "Noor A.").screenMargins()
    }
    .background(.appBackground)
}

#Preview("Full screen · Dark") {
    PhotoViewer(photos: SampleCommunity.photoPosts(around: .now)[2].photos.map(PostPhoto.stored), author: "Noor A.", page: 1)
}
