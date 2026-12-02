import SwiftUI
import UIKit

/// Square cover art cut from the YouTube thumbnail, cached on the phone so it shows offline too.
enum Artwork {
    private static let memory = NSCache<NSString, UIImage>()

    static var directory: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Artwork", isDirectory: true)
    }

    static func localURL(_ id: String) -> URL {
        directory.appendingPathComponent("\(id).jpg")
    }

    /// Cached image only (never touches the network).
    static func image(_ id: String) -> UIImage? {
        if let img = memory.object(forKey: id as NSString) { return img }
        guard let img = UIImage(contentsOfFile: localURL(id).path) else { return nil }
        memory.setObject(img, forKey: id as NSString)
        return img
    }

    /// Cached image, or downloads + crops + caches it.
    static func load(_ id: String) async -> UIImage? {
        if let img = image(id) { return img }
        guard let url = URL(string: "https://i.ytimg.com/vi/\(id)/hqdefault.jpg") else { return nil }
        let result = try? await URLSession.shared.data(from: url)
        guard let data = result?.0,
              let full = UIImage(data: data),
              let square = cropSquare(full),
              let jpeg = square.jpegData(compressionQuality: 0.85) else { return nil }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? jpeg.write(to: localURL(id), options: .atomic)
        memory.setObject(square, forKey: id as NSString)
        return square
    }

    /// hqdefault is 4:3 with black bars around a 16:9 picture; take the centre square of the picture.
    private static func cropSquare(_ image: UIImage) -> UIImage? {
        guard let cg = image.cgImage else { return nil }
        let w = CGFloat(cg.width), h = CGFloat(cg.height)
        let contentHeight = min(h, w * 9 / 16)
        let side = min(w, contentHeight)
        let rect = CGRect(x: (w - side) / 2, y: (h - side) / 2, width: side, height: side).integral
        guard let cropped = cg.cropping(to: rect) else { return nil }
        return UIImage(cgImage: cropped)
    }
}

struct ArtworkView: View {
    let id: String
    var size: CGFloat
    var corner: CGFloat = 6

    @State private var image: UIImage?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: corner).fill(Color.primary.opacity(0.08))
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: "music.note")
                    .font(.system(size: size * 0.35))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: corner))
        .task(id: id) {
            image = Artwork.image(id)
            if image == nil { image = await Artwork.load(id) }
        }
    }
}
