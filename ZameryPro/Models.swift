import Foundation
import SwiftUI
import UIKit

struct NormalizedPoint: Codable {
    var x: Double
    var y: Double
}

struct Measurement: Identifiable, Codable {
    var id = UUID()
    var startX: Double
    var startY: Double
    var endX: Double
    var endY: Double
    var valueMM: Double
    var label: String
    var kind: String? = "line"
    var vertices: [NormalizedPoint]? = nil
    var areaMM2: Double? = nil
    var angleDegrees: Double? = nil
}

struct PhotoRecord: Identifiable, Codable {
    var id = UUID()
    var fileName: String
    var title: String
    var createdAt = Date()
    var calibrationPixels: Double?
    var calibrationMM: Double?
    var measurements: [Measurement] = []
}

struct ProjectRecord: Identifiable, Codable {
    var id = UUID()
    var name: String
    var createdAt = Date()
    var updatedAt = Date()
    var photos: [PhotoRecord] = []
}

@MainActor
final class ProjectStore: ObservableObject {
    @Published private(set) var projects: [ProjectRecord] = []
    private let fm = FileManager.default
    private var root: URL {
        fm.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("ZameryPro", isDirectory: true)
    }
    private var dataURL: URL { root.appendingPathComponent("projects.json") }

    init() {
        try? fm.createDirectory(at: root, withIntermediateDirectories: true)
        load()
    }

    func createProject(_ name: String) {
        let cleaned = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return }
        projects.insert(ProjectRecord(name: cleaned), at: 0)
        save()
    }

    func renameProject(_ project: ProjectRecord, to name: String) {
        guard let index = projects.firstIndex(where: { $0.id == project.id }) else { return }
        let cleaned = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return }
        projects[index].name = cleaned
        touch(index)
    }

    func renamePhoto(_ photo: PhotoRecord, in projectID: UUID, to title: String) {
        let cleaned = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return }
        updatePhoto(photo, projectID: projectID) { $0.title = cleaned }
    }

    func updateMeasurement(_ measurement: Measurement, in photo: PhotoRecord, projectID: UUID, label: String, valueMM: Double) {
        updatePhoto(photo, projectID: projectID) { item in
            guard let index = item.measurements.firstIndex(where: { $0.id == measurement.id }) else { return }
            item.measurements[index].label = label
            item.measurements[index].valueMM = valueMM
        }
    }

    func deleteMeasurement(_ measurement: Measurement, from photo: PhotoRecord, projectID: UUID) {
        updatePhoto(photo, projectID: projectID) { $0.measurements.removeAll { $0.id == measurement.id } }
    }

    func delete(_ project: ProjectRecord) {
        for photo in project.photos { try? fm.removeItem(at: root.appendingPathComponent(photo.fileName)) }
        projects.removeAll { $0.id == project.id }
        save()
    }

    func addPhoto(data: Data, title: String, to projectID: UUID) {
        guard let index = projects.firstIndex(where: { $0.id == projectID }) else { return }
        let name = UUID().uuidString + ".jpg"
        do {
            try data.write(to: root.appendingPathComponent(name), options: .atomic)
            projects[index].photos.append(PhotoRecord(fileName: name, title: title))
            touch(index)
        } catch { }
    }

    func imageURL(for photo: PhotoRecord) -> URL { root.appendingPathComponent(photo.fileName) }
    func imageData(for photo: PhotoRecord) -> Data? { try? Data(contentsOf: imageURL(for: photo)) }

    func duplicate(_ photo: PhotoRecord, in projectID: UUID) {
        guard let index = projects.firstIndex(where: { $0.id == projectID }),
              let data = imageData(for: photo) else { return }
        var copy = photo
        let newFileName = UUID().uuidString + ".jpg"
        do {
            try data.write(to: root.appendingPathComponent(newFileName), options: .atomic)
            copy.id = UUID()
            copy.fileName = newFileName
            copy.title = photo.title + " — копия"
            copy.createdAt = Date()
            projects[index].photos.append(copy)
            touch(index)
        } catch { }
    }

    func updatePhoto(_ photo: PhotoRecord, projectID: UUID, _ change: (inout PhotoRecord) -> Void) {
        guard let p = projects.firstIndex(where: { $0.id == projectID }),
              let i = projects[p].photos.firstIndex(where: { $0.id == photo.id }) else { return }
        change(&projects[p].photos[i])
        touch(p)
    }

    func removePhoto(_ photo: PhotoRecord, from projectID: UUID) {
        guard let p = projects.firstIndex(where: { $0.id == projectID }) else { return }
        try? fm.removeItem(at: imageURL(for: photo))
        projects[p].photos.removeAll { $0.id == photo.id }
        touch(p)
    }

    func exportBackup() -> URL? {
        let photoPayloads = projects.flatMap { project in
            project.photos.compactMap { photo -> BackupPhoto? in
                guard let data = imageData(for: photo) else { return nil }
                return BackupPhoto(fileName: photo.fileName, data: data.base64EncodedString())
            }
        }
        let backup = ProjectBackup(version: 1, createdAt: Date(), projects: projects, photos: photoPayloads)
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(backup)
            let url = root.appendingPathComponent("ZameryPro-Backup.json")
            try data.write(to: url, options: .atomic)
            return url
        } catch { return nil }
    }

    func importBackup(from url: URL) throws {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        let backup = try JSONDecoder().decode(ProjectBackup.self, from: data)
        guard backup.version == 1 else { throw BackupError.unsupportedVersion }
        var restored = backup.projects
        for item in backup.photos {
            guard let imageData = Data(base64Encoded: item.data) else { throw BackupError.invalidPhoto }
            try imageData.write(to: root.appendingPathComponent(item.fileName), options: .atomic)
        }
        projects = restored
        save()
    }

    func exportPDF(_ project: ProjectRecord) -> URL? {
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 595, height: 842))
        let out = root.appendingPathComponent("Замеры-\(project.name).pdf")
        do {
            try renderer.writePDF(to: out) { context in
                for photo in project.photos {
                    context.beginPage()
                    let title = "\(project.name) · \(photo.title)"
                    (title as NSString).draw(at: CGPoint(x: 32, y: 28), withAttributes: [.font: UIFont.boldSystemFont(ofSize: 18)])
                    if let image = imageData(for: photo).flatMap(UIImage.init(data:)) {
                        let rect = CGRect(x: 32, y: 70, width: 531, height: 690)
                        let scale = min(rect.width / image.size.width, rect.height / image.size.height)
                        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
                        let imageRect = CGRect(x: rect.midX - size.width/2, y: rect.midY - size.height/2, width: size.width, height: size.height)
                        image.draw(in: imageRect)
                        for measurement in photo.measurements {
                            let a = CGPoint(x: imageRect.minX + measurement.startX * imageRect.width, y: imageRect.minY + measurement.startY * imageRect.height)
                            let b = CGPoint(x: imageRect.minX + measurement.endX * imageRect.width, y: imageRect.minY + measurement.endY * imageRect.height)
                            let line = UIBezierPath()
                            if measurement.kind == "area", let vertices = measurement.vertices, vertices.count >= 3 {
                                let points = vertices.map { CGPoint(x: imageRect.minX + $0.x * imageRect.width, y: imageRect.minY + $0.y * imageRect.height) }
                                line.move(to: points[0])
                                for point in points.dropFirst() { line.addLine(to: point) }
                                line.close()
                                UIColor.systemYellow.withAlphaComponent(0.16).setFill()
                                line.fill()
                                UIColor.systemYellow.setStroke()
                                line.lineWidth = 2.2
                                line.stroke()
                                for point in points {
                                    let dot = UIBezierPath(ovalIn: CGRect(x: point.x - 3.5, y: point.y - 3.5, width: 7, height: 7))
                                    UIColor.systemYellow.setFill()
                                    dot.fill()
                                }
                            } else if measurement.kind == "angle", let vertices = measurement.vertices, vertices.count == 3 {
                                let points = vertices.map { CGPoint(x: imageRect.minX + $0.x * imageRect.width, y: imageRect.minY + $0.y * imageRect.height) }
                                line.move(to: points[0]); line.addLine(to: points[1]); line.addLine(to: points[2])
                                UIColor.systemYellow.setStroke()
                                line.lineWidth = 2.2
                                line.stroke()
                                for point in points {
                                    let dot = UIBezierPath(ovalIn: CGRect(x: point.x - 3.5, y: point.y - 3.5, width: 7, height: 7))
                                    UIColor.systemYellow.setFill()
                                    dot.fill()
                                }
                            } else {
                                line.move(to: a); line.addLine(to: b)
                                UIColor.systemOrange.setStroke()
                                line.lineWidth = 2.2
                                line.stroke()
                                for point in [a, b] {
                                    let dot = UIBezierPath(ovalIn: CGRect(x: point.x - 3.5, y: point.y - 3.5, width: 7, height: 7))
                                    UIColor.systemOrange.setFill()
                                    dot.fill()
                                }
                            }
                            let caption = measurement.label as NSString
                            let attrs: [NSAttributedString.Key: Any] = [.font: UIFont.boldSystemFont(ofSize: 11), .foregroundColor: UIColor.white]
                            let textSize = caption.size(withAttributes: attrs)
                            let center = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
                            let textRect = CGRect(x: center.x - textSize.width / 2 - 4, y: center.y - textSize.height / 2 - 3, width: textSize.width + 8, height: textSize.height + 6)
                            UIColor.black.withAlphaComponent(0.75).setFill()
                            UIBezierPath(roundedRect: textRect, cornerRadius: 4).fill()
                            caption.draw(in: CGRect(x: textRect.minX + 4, y: textRect.minY + 3, width: textSize.width, height: textSize.height), withAttributes: attrs)
                        }
                    }
                    let summary = photo.measurements.map { "\($0.label): \(Int($0.valueMM)) мм" }.joined(separator: "   ")
                    (summary as NSString).draw(at: CGPoint(x: 32, y: 780), withAttributes: [.font: UIFont.systemFont(ofSize: 11)])
                }
            }
            return out
        } catch { return nil }
    }

    private func touch(_ index: Int) { projects[index].updatedAt = Date(); save() }
    private func load() {
        guard let data = try? Data(contentsOf: dataURL),
              let decoded = try? JSONDecoder().decode([ProjectRecord].self, from: data) else { return }
        projects = decoded
    }
    private func save() {
        guard let data = try? JSONEncoder().encode(projects) else { return }
        try? data.write(to: dataURL, options: .atomic)
    }
}

private struct ProjectBackup: Codable {
    let version: Int
    let createdAt: Date
    let projects: [ProjectRecord]
    let photos: [BackupPhoto]
}

private struct BackupPhoto: Codable {
    let fileName: String
    let data: String
}

enum BackupError: Error {
    case unsupportedVersion
    case invalidPhoto
}
