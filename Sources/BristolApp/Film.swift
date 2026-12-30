import AVFoundation
import AppKit

/// Un film fait des photos que l'app prend de ses propres fenêtres, image par image.
///
/// macOS ne laisse pas filmer l'écran sans l'autorisation « Enregistrement de l'écran ». L'app n'en a pas besoin pour
/// se montrer elle-même : elle redessine sa vue dans une image, et ces images font le film. Rien d'autre que la vue
/// donnée ne peut y entrer.
@MainActor
final class Film {
    private let ecrivain: AVAssetWriter
    private let entree: AVAssetWriterInput
    private let adaptateur: AVAssetWriterInputPixelBufferAdaptor
    private let largeur: Int
    private let hauteur: Int
    private let parSeconde: Int32
    private let fond: CGColor
    private(set) var images = 0

    /// - Parameters:
    ///   - taille: en pixels ; ramenée à des nombres pairs, comme le veut le H.264.
    ///   - fond: la couleur sous les parties transparentes de la vue (l'encoche flotte sur du vide).
    init?(vers url: URL, taille: CGSize, parSeconde: Int32 = 30, fond: CGColor = CGColor(gray: 0.93, alpha: 1)) {
        largeur = Int(taille.width) / 2 * 2
        hauteur = Int(taille.height) / 2 * 2
        guard largeur > 0, hauteur > 0 else { return nil }
        try? FileManager.default.removeItem(at: url)
        guard let ecrivain = try? AVAssetWriter(outputURL: url, fileType: .mp4) else { return nil }
        entree = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: largeur, AVVideoHeightKey: hauteur,
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 6_000_000],
        ])
        adaptateur = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: entree, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32ARGB,
            kCVPixelBufferWidthKey as String: largeur, kCVPixelBufferHeightKey as String: hauteur,
        ])
        guard ecrivain.canAdd(entree) else { return nil }
        ecrivain.add(entree)
        guard ecrivain.startWriting() else { return nil }
        ecrivain.startSession(atSourceTime: .zero)
        self.ecrivain = ecrivain
        self.parSeconde = parSeconde
        self.fond = fond
    }

    /// La photo d'une vue telle qu'elle est dessinée à cet instant.
    static func photo(_ vue: NSView) -> CGImage? {
        let cadre = vue.bounds
        guard cadre.width > 0, cadre.height > 0, let image = vue.bitmapImageRepForCachingDisplay(in: cadre) else { return nil }
        vue.cacheDisplay(in: cadre, to: image)
        return image.cgImage
    }

    /// Ajoute une image, la même pendant `fois` images du film.
    func ajouter(_ image: CGImage, fois: Int = 1) {
        guard let reserve = adaptateur.pixelBufferPool else { return }
        for _ in 0..<max(1, fois) {
            var tampon: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, reserve, &tampon)
            guard let tampon else { return }
            CVPixelBufferLockBaseAddress(tampon, [])
            if let contexte = CGContext(
                data: CVPixelBufferGetBaseAddress(tampon), width: largeur, height: hauteur, bitsPerComponent: 8,
                bytesPerRow: CVPixelBufferGetBytesPerRow(tampon), space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue) {
                contexte.setFillColor(fond)
                contexte.fill(CGRect(x: 0, y: 0, width: largeur, height: hauteur))
                // Le haut de l'image reste en haut : une vue plus haute que le film est coupée par le bas.
                contexte.draw(image, in: CGRect(x: 0, y: hauteur - image.height, width: image.width, height: image.height))
            }
            CVPixelBufferUnlockBaseAddress(tampon, [])
            var attente = 0
            while !entree.isReadyForMoreMediaData, attente < 200 { Thread.sleep(forTimeInterval: 0.005); attente += 1 }
            adaptateur.append(tampon, withPresentationTime: CMTime(value: CMTimeValue(images), timescale: parSeconde))
            images += 1
        }
    }

    /// Ferme le fichier. Vrai s'il est écrit.
    func finir() -> Bool {
        entree.markAsFinished()
        let fini = DispatchSemaphore(value: 0)
        ecrivain.finishWriting { fini.signal() }
        fini.wait()
        return ecrivain.status == .completed
    }
}
