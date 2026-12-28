import Foundation

// Le format retenu des photos, leur cadre, leur coupe, et les champs de la liste qui choisissent ce cadre.

@main enum PhotoTest {
    static func near(_ a: CGFloat?, _ b: CGFloat) -> Bool { a.map { abs($0 - b) < 0.001 } ?? false }

    static func main() throws {
        // Le cadre : 4:5 sans rien savoir, sinon le format vrai, borné.
        precondition(PhotoShapes.frame(nil) == 0.8 && PhotoShapes.frame(0) == 0.8 && PhotoShapes.frame(.nan) == 0.8 && PhotoShapes.frame(-1) == 0.8)
        precondition(PhotoShapes.frame(0.75) == 0.75 && PhotoShapes.frame(1) == 1)
        precondition(PhotoShapes.frame(9 / 16) == 0.72 && PhotoShapes.frame(1.38) == 1.34 && PhotoShapes.frame(1.38, widest: PhotoShapes.duo) == 1.05)

        // Une photo, une clé, quelle que soit sa taille ou son hôte ; une photo remplacée en a une autre.
        let base = "https://wheres.coffee/media/cafes/01ESSAI/1"
        let full = URL(string: base + ".webp?v=a.b")!, small = URL(string: base + ".w320.webp?v=a.b")!, big = URL(string: base + ".w1080.webp?v=a.b")!
        let local = URL(string: "https://localhost:8443/media/cafes/01ESSAI/1.w640.webp?v=a.b")!
        precondition(Set([full, small, big, local].map(PhotoShapeBook.key)).count == 1)
        precondition(PhotoShapeBook.key(full) != PhotoShapeBook.key(URL(string: base + ".webp?v=c")!) && PhotoShapeBook.key(full) != PhotoShapeBook.key(URL(string: base.dropLast() + "2.webp?v=a.b")!))

        // Le carnet : la réponse donnée tient jusqu'au rangement, même quand le vrai format arrive.
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("photo-shapes-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: file) }
        let book = PhotoShapeBook(file: file)
        precondition(book.settled(small) == nil && book.ratio(for: small) == nil)
        book.note(CGSize(width: 320, height: 427), for: small)
        precondition(near(book.ratio(for: big), 320 / 427), "noté en 320, su en 1080")
        precondition(book.settled(big) == nil, "le cadre ne bouge pas sous le doigt")
        book.rearrange()
        precondition(near(book.settled(big), 320 / 427))
        book.note(CGSize(width: 1080, height: 1440), for: big)
        precondition(near(book.ratio(for: full), 320 / 427), "l'arrondi d'une vignette ne réécrit rien")
        book.note(.zero, for: full); book.note(CGSize(width: 10, height: 0), for: full)
        precondition(near(book.ratio(for: full), 320 / 427))

        // Relu au lancement suivant ; un fichier abîmé repart de zéro.
        book.save()
        precondition(near(PhotoShapeBook(file: file).settled(full), 320 / 427))
        try Data("[]".utf8).write(to: file)
        precondition(PhotoShapeBook(file: file).ratio(for: full) == nil && PhotoShapeBook(file: nil).ratio(for: full) == nil)

        // Des chargements en parallèle.
        DispatchQueue.concurrentPerform(iterations: 200) { i in
            let url = URL(string: "https://wheres.coffee/media/cafes/\(i % 20)/1.webp")!
            book.note(CGSize(width: 4, height: 5), for: url); _ = book.settled(url)
        }
        book.rearrange()
        precondition((0..<20).allSatisfy { near(book.settled(URL(string: "https://wheres.coffee/media/cafes/\($0)/1.w320.webp")!), 0.8) })

        // La coupe : le cadre toujours plein, jamais d'étirement, le même centre à toutes les tailles.
        for image in [CGSize(width: 1080, height: 1920), CGSize(width: 900, height: 675), CGSize(width: 600, height: 600)] {
            for frame in [CGSize(width: 117, height: 156), CGSize(width: 393, height: 366), CGSize(width: 393, height: 293)] {
                let r = PhotoCrop.rect(image: image, in: frame)
                precondition(r.minX <= 0.001 && r.minY <= 0.001 && r.maxX >= frame.width - 0.001 && r.maxY >= frame.height - 0.001)
                precondition(near(r.width / r.height, image.width / image.height) && near(r.midX, frame.width / 2) && near(r.midY, frame.height / 2))
            }
        }
        let card = PhotoCrop.rect(image: CGSize(width: 1080, height: 1440), in: CGSize(width: 150, height: 200)), page = PhotoCrop.rect(image: CGSize(width: 320, height: 427), in: CGSize(width: 393, height: 524))
        precondition(abs(card.minY / 200 - page.minY / 524) < 0.002, "même zone au catalogue et sur la fiche, d'une taille de fichier à l'autre")
        precondition(PhotoCrop.rect(image: CGSize(width: 100, height: 200), in: CGSize(width: 100, height: 100), focus: CGPoint(x: 0.5, y: 1)).minY == -100)
        precondition(PhotoCrop.rect(image: .zero, in: CGSize(width: 10, height: 10)).size == CGSize(width: 10, height: 10))

        // La liste : distinctions et spécialités, facultatives ; illisibles, elles ne font pas perdre le café.
        func cafe(_ more: String) -> String { #"{"id":"a","status":"published","slug":"a","name":"A (Centre)","address":"Rue Inventée 1","lat":50.6,"lon":5.5,"citySlug":"liege","countrySlug":"belgique"\#(more)}"# }
        let list = [cafe(#","badges":["new","demain"],"specialties":["matcha"],"tags":["wifi"],"hours":[{"weekday":0,"opens":"08:00","closes":"18:00"}],"photo":{"url":"/a.webp"}"#),
                    cafe(#","badges":{"new":true},"specialties":[1,2]"#), cafe(""), cafe(#","badges":null,"photo":null"#), cafe(#","hours":"lundi""#), cafe(#","tags":7"#)]
        let cafes = try JSONDecoder().decode(Cafes.Page.self, from: Data(#"{"v":1,"cafes":[\#(list.joined(separator: ","))]}"#.utf8)).cafes
        precondition(cafes.count == 4, "horaires ou envies illisibles : la fiche est écartée, comme avant")
        precondition(cafes[0].badges == ["new", "demain"] && cafes[0].specialties == ["matcha"] && cafes[0].tags == ["wifi"] && cafes[0].hours?.count == 1 && cafes[0].photo?.url == "/a.webp")
        precondition(cafes[1...].allSatisfy { $0.badges == nil && $0.specialties == nil && $0.photo == nil && $0.unvisited == nil })

        // Une vraie réponse du site, si on en donne une.
        if CommandLine.arguments.count > 1 {
            let data = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
            let real = try JSONDecoder().decode(Cafes.Page.self, from: data).cafes
            precondition(!real.isEmpty && real.allSatisfy { $0.badges != nil && $0.specialties != nil })
            Swift.print("\(real.count) cafés lus, \(real.filter { $0.badges?.isEmpty == false }.count) avec une distinction")
        }
        Swift.print("photos : ok")
    }
}
