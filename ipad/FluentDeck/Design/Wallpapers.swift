import SwiftUI
import UIKit

/// The board's wallpapers: soft blooms of colour on near-black, drawn in code so they stay crisp at
/// any size, plus a photo chosen from the library.
struct Wallpaper: Identifiable {
    struct Bloom {
        var color: Color
        var center: UnitPoint
        /// Radius as a share of the longer side.
        var radius: CGFloat
        var strength: Double = 0.55
    }

    let id: String
    let name: String
    let base: Color
    let blooms: [Bloom]

    static let all: [Wallpaper] = [
        Wallpaper(id: "bloom", name: "Bloom", base: Color(hex: "#06080C"), blooms: [
            Bloom(color: Color(hex: "#0EA5E9"), center: UnitPoint(x: 0.78, y: 0.18), radius: 0.42, strength: 0.5),
            Bloom(color: Color(hex: "#2563EB"), center: UnitPoint(x: 0.22, y: 0.82), radius: 0.48),
            Bloom(color: Color(hex: "#F59E0B"), center: UnitPoint(x: 0.58, y: 0.72), radius: 0.34, strength: 0.38),
            Bloom(color: Color(hex: "#14B8A6"), center: UnitPoint(x: 0.12, y: 0.12), radius: 0.3, strength: 0.3),
        ]),
        Wallpaper(id: "dusk", name: "Dusk", base: Color(hex: "#0A0D18"), blooms: [
            Bloom(color: Color(hex: "#38BDF8"), center: UnitPoint(x: 0.2, y: 0.2), radius: 0.42, strength: 0.42),
            Bloom(color: Color(hex: "#1D4ED8"), center: UnitPoint(x: 0.8, y: 0.78), radius: 0.48),
            Bloom(color: Color(hex: "#F97316"), center: UnitPoint(x: 0.55, y: 0.3), radius: 0.3, strength: 0.3),
        ]),
        Wallpaper(id: "ember", name: "Ember", base: Color(hex: "#140906"), blooms: [
            Bloom(color: Color(hex: "#FB923C"), center: UnitPoint(x: 0.6, y: 0.62), radius: 0.44),
            Bloom(color: Color(hex: "#DC2626"), center: UnitPoint(x: 0.28, y: 0.28), radius: 0.4),
            Bloom(color: Color(hex: "#F59E0B"), center: UnitPoint(x: 0.88, y: 0.15), radius: 0.28, strength: 0.4),
        ]),
        Wallpaper(id: "forest", name: "Forest", base: Color(hex: "#05110D"), blooms: [
            Bloom(color: Color(hex: "#10B981"), center: UnitPoint(x: 0.4, y: 0.62), radius: 0.46, strength: 0.5),
            Bloom(color: Color(hex: "#0EA5E9"), center: UnitPoint(x: 0.75, y: 0.28), radius: 0.36, strength: 0.42),
            Bloom(color: Color(hex: "#14B8A6"), center: UnitPoint(x: 0.12, y: 0.15), radius: 0.3, strength: 0.35),
        ]),
    ]

    static func named(_ id: String) -> Wallpaper { all.first { $0.id == id } ?? all[0] }
}

/// Draws a wallpaper by id: a built-in one, or "photo…" for the saved photo.
struct WallpaperView: View {
    let id: String

    var body: some View {
        GeometryReader { g in
            if id.hasPrefix("photo"), let image = WallpaperPhoto.image(for: id) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: g.size.width, height: g.size.height)
                    .clipped()
                    .overlay(Color.black.opacity(0.22))
            } else {
                let w = Wallpaper.named(id)
                let side = max(g.size.width, g.size.height)
                ZStack {
                    w.base
                    ForEach(Array(w.blooms.enumerated()), id: \.offset) { _, bloom in
                        RadialGradient(colors: [bloom.color.opacity(bloom.strength), bloom.color.opacity(0)],
                                       center: bloom.center, startRadius: 0, endRadius: bloom.radius * side)
                    }
                }
            }
        }
    }
}

/// The photo chosen as wallpaper, kept in the app's own storage at screen size.
enum WallpaperPhoto {
    private static var url: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("wallpaper.jpg")
    }

    @MainActor private static var cache: (id: String, image: UIImage)?

    /// Save a picked photo, scaled to fit a 13-inch iPad's screen. Returns the id to store.
    static func save(_ data: Data) -> String? {
        guard let image = UIImage(data: data) else { return nil }
        let longest: CGFloat = 2752
        let scale = min(1, longest / max(image.size.width, image.size.height))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let resized = UIGraphicsImageRenderer(size: size).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        guard let jpeg = resized.jpegData(compressionQuality: 0.85), (try? jpeg.write(to: url, options: .atomic)) != nil else { return nil }
        return "photo-\(Int(Date().timeIntervalSince1970))"
    }

    @MainActor static func image(for id: String) -> UIImage? {
        if let cache, cache.id == id { return cache.image }
        guard let image = UIImage(contentsOfFile: url.path) else { return nil }
        cache = (id, image)
        return image
    }
}
