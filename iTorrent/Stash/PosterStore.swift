//
//  PosterStore.swift
//  Drift
//
//  The picture a site shows for its video (the player's poster, else the page's og:image),
//  saved when a download starts. It's the download's thumbnail in the list, the gallery and
//  Files, which is usually a better picture than a frame picked from the video.
//

import UIKit

final class PosterStore: @unchecked Sendable {
    static let shared = PosterStore()

    private let directory: URL = {
        let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("FileDownloads", isDirectory: true)
            .appendingPathComponent("posters", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()

    private func file(for id: UUID) -> URL {
        directory.appendingPathComponent(id.uuidString).appendingPathExtension("jpg")
    }

    /// The saved poster of a download, if there is one.
    func posterFile(for id: UUID) -> URL? {
        let url = file(for: id)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    /// The poster of a downloaded file (Documents/Downloads/<download id>/<name>).
    func posterFile(forDownloadedFile url: URL) -> URL? {
        guard url.isFileURL, let id = UUID(uuidString: url.deletingLastPathComponent().lastPathComponent) else { return nil }
        return posterFile(for: id)
    }

    /// Downloads `poster` for download `id`, sending the page as the Referer.
    func fetch(_ poster: URL, for id: UUID, headers: [String: String]? = nil) {
        guard ["http", "https"].contains(poster.scheme?.lowercased() ?? ""), posterFile(for: id) == nil else { return }
        var request = URLRequest(url: poster, timeoutInterval: 20)
        for key in ["Referer", "User-Agent"] {
            if let value = headers?[key] { request.setValue(value, forHTTPHeaderField: key) }
        }
        let destination = file(for: id)
        URLSession.shared.dataTask(with: request) { data, response, _ in
            guard let data, (response as? HTTPURLResponse).map({ (200..<300).contains($0.statusCode) }) ?? true,
                  let image = UIImage(data: data), image.size.width >= 64, image.size.height >= 36 else { return }
            let scaled = Self.downscaled(image, maxSide: 960)
            guard let jpeg = scaled.jpegData(compressionQuality: 0.85) else { return }
            try? jpeg.write(to: destination, options: .atomic)
            DispatchQueue.main.async {
                if let download = FileDownloadService.shared.downloads.first(where: { $0.id == id }) {
                    FileDownloadService.shared.updates.send(download)
                }
            }
        }.resume()
    }

    func remove(_ id: UUID) {
        try? FileManager.default.removeItem(at: file(for: id))
    }

    private static func downscaled(_ image: UIImage, maxSide: CGFloat) -> UIImage {
        let side = max(image.size.width, image.size.height)
        guard side > maxSide else { return image }
        let factor = maxSide / side
        let size = CGSize(width: (image.size.width * factor).rounded(), height: (image.size.height * factor).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
    }
}
