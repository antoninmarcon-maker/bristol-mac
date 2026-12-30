import AVFoundation
import BristolCoeur
import CoreGraphics
import Foundation
import Vision

/// Ce que Vision voit d'un visage dans une image : des faits observables, jamais un état intérieur.
///
/// Tout se passe sur le Mac. L'image n'est ni gardée ni envoyée : il n'en sort que des `FaitVisage` (voir
/// `VISAGES.md`). Les seuils ci-dessous sont des points de départ : ils n'ont pas encore été réglés sur de vrais
/// visages de visio, c'est pourquoi la lecture n'est pas branchée en direct. `bristol visages-essai <fichier>` sert
/// à les regarder sur une image ou une vidéo.
enum LecteurDeVisages {
    struct Vu: Equatable {
        /// De gauche à droite dans l'image : ce n'est pas une identité.
        var rang: Int
        var faits: [FaitVisage]
        /// La qualité donnée par Vision, de 0 à 1.
        var qualite: Double
        /// L'inclinaison de la tête vers le haut ou le bas, en radians : sert à repérer un hochement d'une image à l'autre.
        var tangage: Double?
        /// Les mesures brutes, pour régler les seuils : largeur de la bouche et relèvement de ses coins, rapportés
        /// au visage ; écart entre sourcils et yeux.
        var bouche: Double?
        var coins: Double?
        var sourcils: Double?
    }

    /// Un visage plus petit que cette part de la hauteur de l'image n'est pas lu : c'est une vignette illisible.
    static let tailleMin = 0.08
    static let lacet = 0.38
    static let tangageMax = 0.32
    static let boucheLarge = 0.44
    static let coinsReleves = 0.012
    static let sourcilsBas = 0.115

    static func lire(_ image: CGImage) -> [Vu] {
        let reperes = VNDetectFaceLandmarksRequest()
        let qualite = VNDetectFaceCaptureQualityRequest()
        let lecteur = VNImageRequestHandler(cgImage: image, options: [:])
        guard (try? lecteur.perform([reperes, qualite])) != nil else { return [] }
        let notes = (qualite.results ?? []).map { ($0.boundingBox, Double($0.faceCaptureQuality ?? 0)) }
        let visages = (reperes.results ?? []).sorted { $0.boundingBox.minX < $1.boundingBox.minX }
        return visages.enumerated().map { rang, visage in
            let note = notes.min { distance($0.0, visage.boundingBox) < distance($1.0, visage.boundingBox) }?.1 ?? 0
            var vu = Vu(rang: rang + 1, faits: [], qualite: note, tangage: visage.pitch?.doubleValue)
            guard note >= JournalVisages.seuilDeQualite, Double(visage.boundingBox.height) >= tailleMin else {
                vu.faits = [.illisible]
                return vu
            }
            let lacet = abs(visage.yaw?.doubleValue ?? 0), tangage = abs(visage.pitch?.doubleValue ?? 0)
            vu.faits.append(lacet > Self.lacet || tangage > tangageMax ? .regardAilleurs : .regardEcran)
            // De profil, la bouche et les sourcils ne se mesurent plus : on s'en tient au regard.
            guard lacet <= Self.lacet, let points = visage.landmarks else { return vu }
            if let levres = points.outerLips?.normalizedPoints, levres.count >= 6,
               let gauche = levres.min(by: { $0.x < $1.x }), let droite = levres.max(by: { $0.x < $1.x }) {
                let milieuY = levres.map(\.y).reduce(0, +) / CGFloat(levres.count)
                vu.bouche = Double(droite.x - gauche.x)
                vu.coins = Double((gauche.y + droite.y) / 2 - milieuY)
                if vu.bouche! >= boucheLarge, vu.coins! >= coinsReleves { vu.faits.append(.sourire) }
            }
            if let sg = points.leftEyebrow?.normalizedPoints, let sd = points.rightEyebrow?.normalizedPoints,
               let og = points.leftEye?.normalizedPoints, let od = points.rightEye?.normalizedPoints,
               !sg.isEmpty, !sd.isEmpty, !og.isEmpty, !od.isEmpty {
                func hauteur(_ p: [CGPoint]) -> CGFloat { p.map(\.y).reduce(0, +) / CGFloat(p.count) }
                vu.sourcils = Double(((hauteur(sg) - hauteur(og)) + (hauteur(sd) - hauteur(od))) / 2)
                if vu.sourcils! <= sourcilsBas, !vu.faits.contains(.sourire) { vu.faits.append(.froncement) }
            }
            return vu
        }
    }

    private static func distance(_ a: CGRect, _ b: CGRect) -> CGFloat { abs(a.midX - b.midX) + abs(a.midY - b.midY) }

    /// Un hochement : la tête descend puis remonte (ou l'inverse) d'au moins `amplitude` radians sur les dernières images.
    static func hoche(_ tangages: [Double], amplitude: Double = 0.12) -> Bool {
        guard tangages.count >= 3, let haut = tangages.max(), let bas = tangages.min(), haut - bas >= amplitude else { return false }
        guard let iHaut = tangages.firstIndex(of: haut), let iBas = tangages.firstIndex(of: bas) else { return false }
        let entre = min(iHaut, iBas), fin = max(iHaut, iBas)
        // L'extrême est au milieu : il y a bien un aller et un retour.
        return (entre > 0 || fin < tangages.count - 1) && abs((tangages.last ?? 0) - (tangages.first ?? 0)) < (haut - bas) * 0.6
    }

    /// `bristol visages-essai <image ou vidéo>` : ce que le lecteur dit d'un fichier, avec les mesures brutes, puis,
    /// pour une vidéo, le niveau que la synthèse en tirerait. Rien n'est écrit.
    static func essai(_ url: URL) -> Int32 {
        if let source = CGImageSourceCreateWithURL(url as CFURL, nil), CGImageSourceGetCount(source) > 0,
           let image = CGImageSourceCreateImageAtIndex(source, 0, nil) {
            let vus = lire(image)
            print(vus.isEmpty ? "Aucun visage dans cette image." : "\(vus.count) visage(s) :")
            for vu in vus { print(ligne(vu)) }
            return 0
        }
        let film = AVURLAsset(url: url)
        let duree = CMTimeGetSeconds(film.duration)
        guard duree.isFinite, duree > 0 else { print("Ni une image ni une vidéo lisible : \(url.path)"); return 1 }
        let tireur = AVAssetImageGenerator(asset: film)
        tireur.appliesPreferredTrackTransform = true
        tireur.requestedTimeToleranceBefore = .zero
        tireur.requestedTimeToleranceAfter = .zero
        var journal = JournalVisages(portee: .tous, coupure: nil)
        var synthese = SyntheseHumeur()
        var tangages: [Int: [Double]] = [:]
        var dernier: SyntheseHumeur.Niveau?
        var t = 0.0
        while t < duree {
            if let image = try? tireur.copyCGImage(at: CMTime(seconds: t, preferredTimescale: 600), actualTime: nil) {
                let vus = lire(image)
                if vus.isEmpty { journal.noter(ObservationVisage(t: t, visage: 1, fait: .absent), qualite: 1) }
                for vu in vus {
                    print("\(Texte.duree(t)) · " + ligne(vu))
                    if let tangage = vu.tangage { tangages[vu.rang, default: []] = Array((tangages[vu.rang] ?? []).suffix(5)) + [tangage] }
                    var faits = vu.faits
                    if hoche(tangages[vu.rang] ?? []) { faits.append(.hochement); tangages[vu.rang] = [] }
                    for fait in faits { journal.noter(ObservationVisage(t: t, visage: vu.rang, fait: fait), qualite: vu.qualite) }
                }
            }
            for alerte in synthese.avancer(a: t, mots: nil, visages: journal.observations) { print("\(Texte.duree(t)) · NOTE : \(alerte.texte)") }
            if synthese.lecture?.niveau != dernier {
                dernier = synthese.lecture?.niveau
                print("\(Texte.duree(t)) · NIVEAU : \(dernier?.mot ?? "aucun") \(synthese.lecture?.reposeSur ?? [])")
            }
            t += 0.5
        }
        print("\(journal.observations.count) observation(s). Rien n'est écrit ni gardé.")
        return 0
    }

    private static func ligne(_ vu: Vu) -> String {
        func nombre(_ x: Double?) -> String { x.map { String(format: "%.3f", $0) } ?? "?" }
        return "Visage \(vu.rang) : \(vu.faits.map(\.texte).joined(separator: ", ")) · qualité \(nombre(vu.qualite))"
            + " · bouche \(nombre(vu.bouche)), coins \(nombre(vu.coins)), sourcils \(nombre(vu.sourcils)), tangage \(nombre(vu.tangage))"
    }
}
