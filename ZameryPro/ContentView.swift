import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject private var store: ProjectStore
    @State private var newName = ""
    @State private var showCreate = false
    @State private var selectedProject: ProjectRecord?
    @State private var selectedPhoto: PhotoRecord?
    @State private var pickerItem: PhotosPickerItem?
    @State private var showCamera = false
    @State private var showShare = false
    @State private var shareURL: URL?
    @State private var renameTarget: ProjectRecord?
    @State private var renameValue = ""
    @State private var photoRenameTarget: PhotoRecord?
    @State private var photoRenameValue = ""
    @State private var showBackupImporter = false
    @State private var backupError = ""

    var body: some View {
        NavigationStack {
            ZStack {
                Color(red: 0.96, green: 0.97, blue: 0.98).ignoresSafeArea()
                if let project = selectedProject {
                    projectScreen(project)
                } else {
                    projectsScreen
                }
            }
            .navigationTitle(selectedProject?.name ?? "Замеры.про")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                if selectedProject != nil {
                    ToolbarItem(placement: .topBarLeading) {
                        Button { selectedProject = nil; selectedPhoto = nil } label: { Image(systemName: "chevron.left") }
                    }
                }
            }
            .sheet(isPresented: $showCreate) {
                NavigationStack {
                    Form { TextField("Название проекта", text: $newName) }
                        .navigationTitle("Новый проект")
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) { Button("Отмена") { showCreate = false } }
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Создать") { store.createProject(newName); newName = ""; showCreate = false }
                            }
                        }
                }.presentationDetents([.medium])
            }
            .sheet(isPresented: $showCamera) { CameraPicker { image in if let project = selectedProject, let data = image.jpegData(compressionQuality: 0.92) { store.addPhoto(data: data, title: "Снимок", to: project.id) } }.ignoresSafeArea() }
            .alert("Переименовать проект", isPresented: Binding(get: { renameTarget != nil }, set: { if !$0 { renameTarget = nil } })) {
                TextField("Название проекта", text: $renameValue)
                Button("Отмена", role: .cancel) { renameTarget = nil }
                Button("Сохранить") { if let target = renameTarget { store.renameProject(target, to: renameValue) }; renameTarget = nil }
            }
            .alert("Переименовать фотографию", isPresented: Binding(get: { photoRenameTarget != nil }, set: { if !$0 { photoRenameTarget = nil } })) {
                TextField("Название фотографии", text: $photoRenameValue)
                Button("Отмена", role: .cancel) { photoRenameTarget = nil }
                Button("Сохранить") { if let target = photoRenameTarget, let project = selectedProject { store.renamePhoto(target, in: project.id, to: photoRenameValue) }; photoRenameTarget = nil }
            }
            .sheet(isPresented: $showShare) {
                if let shareURL { ShareSheet(items: [shareURL]) }
            }
            .fileImporter(isPresented: $showBackupImporter, allowedContentTypes: [.json]) { result in
                do {
                    let url = try result.get()
                    try store.importBackup(from: url)
                } catch {
                    backupError = "Не удалось восстановить резервную копию. Проверьте файл и попробуйте снова."
                }
            }
            .alert("Ошибка резервной копии", isPresented: Binding(get: { !backupError.isEmpty }, set: { if !$0 { backupError = "" } })) {
                Button("OK") { backupError = "" }
            } message: { Text(backupError) }
            .onChange(of: pickerItem) { _, item in
                Task {
                    guard let data = try? await item?.loadTransferable(type: Data.self),
                          let project = selectedProject else { return }
                    store.addPhoto(data: data, title: "Фото \(project.photos.count + 1)", to: project.id)
                }
            }
        }
    }

    private var projectsScreen: some View {
        VStack(spacing: 18) {
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Рабочее пространство").font(.subheadline).foregroundStyle(.secondary)
                    Text("Ваши проекты").font(.title2.bold())
                }
                Spacer()
                Menu {
                    Button { showCreate = true } label: { Label("Новый проект", systemImage: "plus") }
                    Button {
                        if let url = store.exportBackup() { shareURL = url; showShare = true }
                        else { backupError = "Не удалось создать резервную копию." }
                    } label: { Label("Экспорт резервной копии", systemImage: "square.and.arrow.up") }
                    Button { showBackupImporter = true } label: { Label("Восстановить из копии", systemImage: "square.and.arrow.down") }
                } label: {
                    Image(systemName: "plus").font(.headline).foregroundStyle(.white)
                        .frame(width: 46, height: 46).background(Color.blue, in: Circle())
                }
            }.padding(.horizontal)
            if store.projects.isEmpty {
                ContentUnavailableView("Пока нет проектов", systemImage: "square.stack.3d.up", description: Text("Создайте проект и добавьте фотографии для замеров."))
                Spacer()
            } else {
                List {
                    ForEach(store.projects) { project in
                        Button { selectedProject = project } label: {
                            HStack(spacing: 14) {
                                Image(systemName: "folder.fill").font(.title2).foregroundStyle(.blue)
                                    .frame(width: 52, height: 52).background(Color.blue.opacity(0.09), in: RoundedRectangle(cornerRadius: 14))
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(project.name).font(.headline).foregroundStyle(.primary)
                                    Text("\(project.photos.count) фото · \(project.updatedAt.formatted(date: .abbreviated, time: .omitted))")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.tertiary)
                            }.padding(.vertical, 7)
                        }.contextMenu {
                            Button { renameTarget = project; renameValue = project.name } label: { Label("Переименовать", systemImage: "pencil") }
                            Button(role: .destructive) { store.delete(project) } label: { Label("Удалить проект", systemImage: "trash") }
                        }.swipeActions {
                            Button(role: .destructive) { store.delete(project) } label: { Label("Удалить", systemImage: "trash") }
                        }
                    }
                }.listStyle(.insetGrouped)
            }
        }.padding(.top, 12)
    }

    @ViewBuilder private func projectScreen(_ project: ProjectRecord) -> some View {
        if let photo = selectedPhoto {
            PhotoEditorView(projectID: project.id, photo: photo) { selectedPhoto = nil }
        } else {
            VStack(spacing: 14) {
                HStack {
                    Text("\(project.photos.count) фотографий").font(.subheadline).foregroundStyle(.secondary)
                    Spacer()
                    Button { showCamera = true } label: {
                        Label("Камера", systemImage: "camera").font(.subheadline.weight(.semibold))
                    }
                    PhotosPicker(selection: $pickerItem, matching: .images) {
                        Label("Галерея", systemImage: "photo").font(.subheadline.weight(.semibold))
                    }
                }.padding(.horizontal)
                if project.photos.isEmpty {
                    ContentUnavailableView("Добавьте фотографии", systemImage: "camera", description: Text("Снимите объект камерой или выберите готовые фотографии из галереи."))
                    Spacer()
                } else {
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                            ForEach(project.photos) { photo in
                                Button { selectedPhoto = photo } label: {
                                    VStack(alignment: .leading, spacing: 7) {
                                        if let data = store.imageData(for: photo), let image = UIImage(data: data) {
                                            Image(uiImage: image).resizable().scaledToFill().frame(height: 145).clipped().clipShape(RoundedRectangle(cornerRadius: 14))
                                        }
                                        Text(photo.title).font(.subheadline.weight(.medium)).foregroundStyle(.primary)
                                        Text("\(photo.measurements.count) замеров").font(.caption).foregroundStyle(.secondary)
                                    }.frame(maxWidth: .infinity, alignment: .leading)
                                }.contextMenu {
                                    Button { photoRenameTarget = photo; photoRenameValue = photo.title } label: { Label("Переименовать", systemImage: "pencil") }
                                    Button { store.duplicate(photo, in: project.id) } label: { Label("Дублировать", systemImage: "plus.square.on.square") }
                                    Button(role: .destructive) { store.removePhoto(photo, from: project.id) } label: { Label("Удалить", systemImage: "trash") }
                                }
                            }
                        }.padding(.horizontal)
                    }
                }
                Button {
                    if let url = store.exportPDF(project) { shareURL = url; showShare = true }
                } label: {
                    Label("Экспорт проекта в PDF", systemImage: "doc.richtext")
                        .font(.headline).frame(maxWidth: .infinity).padding()
                        .background(Color.blue, in: RoundedRectangle(cornerRadius: 15)).foregroundStyle(.white)
                }.padding(.horizontal).padding(.bottom, 8)
            }.padding(.top, 10)
        }
    }
}

struct PhotoEditorView: View {
    @EnvironmentObject private var store: ProjectStore
    let projectID: UUID
    let photo: PhotoRecord
    let close: () -> Void
    @State private var calibration = ""
    @State private var displayUnit = "мм"
    @State private var firstPoint: CGPoint?
    @State private var secondPoint: CGPoint?
    @State private var calibrationPixelDistance: Double?
    @State private var dragStart: CGPoint?
    @State private var dragEnd: CGPoint?
    @State private var isCalibrating = false
    @State private var isDrawing = false
    @State private var zoomScale: CGFloat = 1
    @State private var savedZoomScale: CGFloat = 1
    @State private var panOffset: CGSize = .zero
    @State private var savedPanOffset: CGSize = .zero
    @State private var navigationMode = false
    @State private var showMeasurements = false
    @State private var editingMeasurement: Measurement?
    @State private var editingLabel = ""
    @State private var editingValue = ""
    @State private var editLinesMode = false
    @State private var activeHandle: String?
    @State private var activeMeasurementID: UUID?
    @State private var activeTool = "line"
    @State private var polygonPoints: [CGPoint] = []
    @State private var displayedImageRect: CGRect = .zero
    @State private var anglePoints: [CGPoint] = []

    private var currentPhoto: PhotoRecord {
        store.projects.first(where: { $0.id == projectID })?.photos.first(where: { $0.id == photo.id }) ?? photo
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button(action: close) { Image(systemName: "chevron.left") }
                Spacer()
                Text(photo.title).font(.headline)
                    .lineLimit(1)
                Spacer()
                Button { editLinesMode.toggle(); isCalibrating = false; activeHandle = nil; activeMeasurementID = nil } label: {
                    Label(editLinesMode ? "Готово" : "Править", systemImage: editLinesMode ? "checkmark" : "point.topleft.down.to.point.bottomright.curvepath")
                }
                Button {
                    navigationMode.toggle()
                    editLinesMode = false
                    isCalibrating = false
                    activeHandle = nil
                    activeMeasurementID = nil
                } label: {
                    Label(navigationMode ? "Замер" : "Навигация", systemImage: navigationMode ? "ruler" : "hand.draw")
                        .font(.subheadline.weight(.semibold))
                }
                Button {
                    zoomScale = 1
                    savedZoomScale = 1
                    panOffset = .zero
                    savedPanOffset = .zero
                } label: { Image(systemName: "arrow.up.left.and.arrow.down.right") }
                Button { isCalibrating = true; editLinesMode = false; navigationMode = false; firstPoint = nil; secondPoint = nil; calibrationPixelDistance = nil; dragStart = nil; dragEnd = nil } label: {
                    Label("Масштаб", systemImage: "ruler").font(.subheadline.weight(.semibold))
                }
            }.padding().background(Color(red: 0.10, green: 0.12, blue: 0.15))
            ZStack {
                Color.black
                if let data = store.imageData(for: photo), let image = UIImage(data: data) {
                    GeometryReader { geo in
                        let fitted = fitRect(imageSize: image.size, in: geo.size)
                        ZStack {
                            Image(uiImage: image).resizable().scaledToFit()
                            Canvas { context, size in
                                for item in currentPhoto.measurements {
                                    if item.kind == "area", let vertices = item.vertices, vertices.count >= 3 {
                                        var polygon = Path()
                                        let points = vertices.map { CGPoint(x: fitted.minX + $0.x * fitted.width, y: fitted.minY + $0.y * fitted.height) }
                                        polygon.move(to: points[0])
                                        for point in points.dropFirst() { polygon.addLine(to: point) }
                                        polygon.closeSubpath()
                                        context.fill(polygon, with: .color(.yellow.opacity(0.16)))
                                        context.stroke(polygon, with: .color(.yellow), style: StrokeStyle(lineWidth: 2.5, lineJoin: .round))
                                        for point in points { drawHandle(context: &context, at: point) }
                                        let center = CGPoint(x: points.map { $0.x }.reduce(0,+)/CGFloat(points.count), y: points.map { $0.y }.reduce(0,+)/CGFloat(points.count))
                                        context.draw(Text(item.label).font(.system(size: 13, weight: .bold)).foregroundColor(.white), at: center)
                                    } else if item.kind == "angle", let vertices = item.vertices, vertices.count == 3 {
                                        let points = vertices.map { CGPoint(x: fitted.minX + $0.x * fitted.width, y: fitted.minY + $0.y * fitted.height) }
                                        var anglePath = Path()
                                        anglePath.move(to: points[0]); anglePath.addLine(to: points[1]); anglePath.addLine(to: points[2])
                                        context.stroke(anglePath, with: .color(.yellow), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                                        for point in points { drawHandle(context: &context, at: point) }
                                        context.draw(Text(item.label).font(.system(size: 13, weight: .bold)).foregroundColor(.white), at: CGPoint(x: points[1].x, y: points[1].y - 22))
                                    } else {
                                        let a = CGPoint(x: fitted.minX + item.startX * fitted.width, y: fitted.minY + item.startY * fitted.height)
                                        let b = CGPoint(x: fitted.minX + item.endX * fitted.width, y: fitted.minY + item.endY * fitted.height)
                                        var path = Path(); path.move(to: a); path.addLine(to: b)
                                        context.stroke(path, with: .color(.yellow), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                                        drawHandle(context: &context, at: a)
                                        drawHandle(context: &context, at: b)
                                        let mid = CGPoint(x: (a.x+b.x)/2, y: (a.y+b.y)/2 - 18)
                                        context.draw(Text(item.label).font(.system(size: 13, weight: .bold)).foregroundColor(.white), at: mid)
                                    }
                                }
                                if polygonPoints.count > 0 {
                                    var preview = Path()
                                    preview.move(to: polygonPoints[0])
                                    for point in polygonPoints.dropFirst() { preview.addLine(to: point) }
                                    context.stroke(preview, with: .color(.cyan), style: StrokeStyle(lineWidth: 2.5, dash: [6,4]))
                                    for point in polygonPoints { drawHandle(context: &context, at: point) }
                                }
                                if !anglePoints.isEmpty {
                                    var preview = Path()
                                    preview.move(to: anglePoints[0])
                                    for point in anglePoints.dropFirst() { preview.addLine(to: point) }
                                    context.stroke(preview, with: .color(.orange), style: StrokeStyle(lineWidth: 3, dash: [5,4]))
                                    for point in anglePoints { drawHandle(context: &context, at: point) }
                                }
                                if let a = dragStart, let b = dragEnd {
                                    var path = Path(); path.move(to: a); path.addLine(to: b)
                                    context.stroke(path, with: .color(.cyan), style: StrokeStyle(lineWidth: 3, dash: [6,4]))
                                    drawHandle(context: &context, at: a); drawHandle(context: &context, at: b)
                                }
                                if isCalibrating, let a = firstPoint, let b = secondPoint {
                                    var path = Path(); path.move(to: a); path.addLine(to: b)
                                    context.stroke(path, with: .color(.green), lineWidth: 3)
                                    drawHandle(context: &context, at: a); drawHandle(context: &context, at: b)
                                }
                            }
                            .contentShape(Rectangle())
                            .onTapGesture { location in
                                guard !navigationMode, !isCalibrating else { return }
                                let point = clamp(location, to: fitted)
                                if activeTool == "area" { polygonPoints.append(point) }
                                if activeTool == "angle" {
                                    anglePoints.append(point)
                                    if anglePoints.count == 3 { finishAngle() }
                                }
                            }
                            .gesture(DragGesture(minimumDistance: 1)
                                .onChanged { value in
                                    guard !navigationMode, activeTool == "line" else { return }
                                    let p = clamp(value.location, to: fitted)
                                    if isCalibrating {
                                        if firstPoint == nil { firstPoint = clamp(value.startLocation, to: fitted) }
                                        secondPoint = p
                                    } else if editLinesMode {
                                        if activeHandle == nil, let hit = nearestHandle(to: clamp(value.startLocation, to: fitted), in: fitted) {
                                            activeMeasurementID = hit.id
                                            activeHandle = hit.handle
                                        }
                                        if let id = activeMeasurementID, let handle = activeHandle {
                                            updateHandle(id: id, handle: handle, point: p, imageRect: fitted)
                                        }
                                    } else {
                                        if dragStart == nil { dragStart = p }
                                        dragEnd = p
                                    }
                                }
                                .onEnded { value in
                                    guard !navigationMode else { return }
                                    let p = clamp(value.location, to: fitted)
                                    if isCalibrating {
                                        let a = firstPoint ?? clamp(value.startLocation, to: fitted)
                                        firstPoint = a
                                        secondPoint = p
                                        let pixelDistance = hypot((p.x-a.x)/fitted.width*image.size.width, (p.y-a.y)/fitted.height*image.size.height)
                                        calibrationPixelDistance = Double(pixelDistance)
                                    } else if editLinesMode {
                                        activeHandle = nil
                                        activeMeasurementID = nil
                                    } else {
                                        guard let a = dragStart else { return }
                                        let b = p
                                        let dx = b.x-a.x, dy = b.y-a.y
                                        guard hypot(dx,dy) > 8 else { dragStart=nil; dragEnd=nil; return }
                                        let sx = (a.x-fitted.minX)/fitted.width
                                        let sy = (a.y-fitted.minY)/fitted.height
                                        let ex = (b.x-fitted.minX)/fitted.width
                                        let ey = (b.y-fitted.minY)/fitted.height
                                        let measured = measurementValue(from: a, to: b, imageRect: fitted)
                                        let label = measured > 0 ? formattedMeasurement(measured) : "Настройте масштаб"
                                        let item = Measurement(startX: sx, startY: sy, endX: ex, endY: ey, valueMM: measured, label: label)
                                        store.updatePhoto(photo, projectID: projectID) { $0.measurements.append(item) }
                                        dragStart=nil; dragEnd=nil
                                    }
                                })
                        }
                        .scaleEffect(zoomScale)
                        .offset(panOffset)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .contentShape(Rectangle())
                        .simultaneousGesture(
                            MagnificationGesture()
                                .onChanged { value in zoomScale = min(max(savedZoomScale * value, 1), 5) }
                                .onEnded { _ in savedZoomScale = zoomScale }
                        )
                        .simultaneousGesture(
                            DragGesture(minimumDistance: 2)
                                .onChanged { value in
                                    guard navigationMode else { return }
                                    panOffset = CGSize(width: savedPanOffset.width + value.translation.width,
                                                       height: savedPanOffset.height + value.translation.height)
                                }
                                .onEnded { _ in if navigationMode { savedPanOffset = panOffset } }
                        )
                        .onAppear { displayedImageRect = fitted }
                        .onChange(of: geo.size) { _, _ in displayedImageRect = fitted }
                    }
                }
            }
            .frame(maxHeight: .infinity)
            .overlay(alignment: .topLeading) {
                Text(isCalibrating ? "Проведите линию по известному размеру" : (editLinesMode ? "Перетащите жёлтый маркер линии" : (navigationMode ? "Перемещайте увеличенное фото" : "Проведите пальцем от начала до конца размера")))
                    .font(.caption.weight(.medium)).padding(9).background(.black.opacity(0.65), in: Capsule()).foregroundStyle(.white).padding(12)
            }
            if isCalibrating {
                VStack(spacing: 10) {
                    HStack {
                        TextField("Известное расстояние", text: $calibration).keyboardType(.decimalPad).textFieldStyle(.roundedBorder)
                        Picker("Единица", selection: $displayUnit) {
                            Text("мм").tag("мм")
                            Text("см").tag("см")
                            Text("м").tag("м")
                        }.pickerStyle(.segmented).frame(width: 150)
                    }
                    HStack {
                        Button("Отмена") { isCalibrating=false; firstPoint=nil; secondPoint=nil; calibrationPixelDistance=nil }
                        Spacer()
                        Button("Сохранить масштаб") { saveCalibration() }.buttonStyle(.borderedProminent)
                            .disabled(firstPoint == nil || secondPoint == nil || Double(calibration.replacingOccurrences(of:",",with:".")) == nil)
                    }
                }.padding().background(Color(red: 0.10, green: 0.12, blue: 0.15))
            } else {
                VStack(spacing: 9) {
                    HStack {
                        Button { activeTool = "line"; polygonPoints.removeAll() } label: { Label("Линия", systemImage: "ruler").foregroundStyle(activeTool == "line" ? .yellow : .white) }
                        Button { activeTool = "area"; polygonPoints.removeAll(); anglePoints.removeAll() } label: { Label("Площадь", systemImage: "polygon").foregroundStyle(activeTool == "area" ? .yellow : .white) }
                        Button { activeTool = "angle"; polygonPoints.removeAll(); anglePoints.removeAll() } label: { Label("Угол", systemImage: "angle").foregroundStyle(activeTool == "angle" ? .yellow : .white) }
                        Spacer()
                        if activeTool == "area" {
                            Button("Готово") { finishArea() }.disabled(polygonPoints.count < 3)
                            Button("Сброс") { polygonPoints.removeAll() }
                        } else if activeTool == "angle" {
                            Text("\(anglePoints.count)/3 точки").font(.caption).foregroundStyle(.secondary)
                            Button("Сброс") { anglePoints.removeAll() }
                        }
                    }
                    HStack {
                        Button { showMeasurements = true } label: { Label("\(currentPhoto.measurements.count) элементов", systemImage: "list.bullet") }
                        Spacer()
                        Button { store.updatePhoto(photo, projectID: projectID) { if !$0.measurements.isEmpty { $0.measurements.removeLast() } } } label: { Label("Отменить", systemImage: "arrow.uturn.backward") }
                            .disabled(currentPhoto.measurements.isEmpty)
                        Button { store.updatePhoto(photo, projectID: projectID) { $0.measurements.removeAll() }; polygonPoints.removeAll(); anglePoints.removeAll() } label: { Image(systemName: "trash") }
                            .disabled(currentPhoto.measurements.isEmpty && polygonPoints.isEmpty && anglePoints.isEmpty)
                    }
                }.padding().background(Color(red: 0.10, green: 0.12, blue: 0.15))
            }
        }.background(.black).foregroundStyle(.white)
            .alert("Изменить замер", isPresented: Binding(get: { editingMeasurement != nil }, set: { if !$0 { editingMeasurement = nil } })) {
                TextField("Подпись", text: $editingLabel)
                TextField("Размер в \(displayUnit)", text: $editingValue).keyboardType(.decimalPad)
                Button("Отмена", role: .cancel) { editingMeasurement = nil }
                Button("Сохранить") {
                    if let target = editingMeasurement, let value = Double(editingValue.replacingOccurrences(of: ",", with: ".")) {
                        store.updateMeasurement(target, in: photo, projectID: projectID, label: editingLabel, valueMM: value * unitFactor)
                    }
                    editingMeasurement = nil
                }
            }
            .sheet(isPresented: $showMeasurements) {
                NavigationStack {
                    List {
                        ForEach(currentPhoto.measurements) { item in
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(item.label == "Настройте масштаб" ? item.label : formattedMeasurement(item.valueMM)).font(.headline)
                                    Text(formattedMeasurement(item.valueMM, precision: 1)).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button { editingMeasurement = item; editingLabel = item.label; editingValue = String(format: "%.1f", item.valueMM / unitFactor) } label: { Image(systemName: "pencil") }
                                Button(role: .destructive) { store.deleteMeasurement(item, from: photo, projectID: projectID) } label: { Image(systemName: "trash") }
                            }
                        }
                    }
                    .navigationTitle("Замеры")
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Готово") { showMeasurements = false } } }
                }
            }
    }

    private func finishAngle() {
        guard anglePoints.count == 3 else { return }
        let vertices = anglePoints.map { NormalizedPoint(x: Double(($0.x - displayedImageRect.minX) / max(1, displayedImageRect.width)), y: Double(($0.y - displayedImageRect.minY) / max(1, displayedImageRect.height))) }
        let a = CGPoint(x: (vertices[0].x - vertices[1].x) * imagePixelWidth, y: (vertices[0].y - vertices[1].y) * imagePixelHeight)
        let b = CGPoint(x: (vertices[2].x - vertices[1].x) * imagePixelWidth, y: (vertices[2].y - vertices[1].y) * imagePixelHeight)
        let denominator = hypot(a.x, a.y) * hypot(b.x, b.y)
        guard denominator > 0 else { anglePoints.removeAll(); return }
        let cosine = max(-1, min(1, (a.x * b.x + a.y * b.y) / denominator))
        let degrees = acos(cosine) * 180 / .pi
        let first = vertices[0]
        let last = vertices[2]
        let item = Measurement(startX: first.x, startY: first.y, endX: last.x, endY: last.y, valueMM: 0, label: String(format: "%.1f°", degrees), kind: "angle", vertices: vertices, angleDegrees: degrees)
        store.updatePhoto(photo, projectID: projectID) { $0.measurements.append(item) }
        anglePoints.removeAll()
        activeTool = "line"
    }

    private func finishArea() {
        guard polygonPoints.count >= 3 else { return }
        let vertices = polygonPoints.map { NormalizedPoint(x: Double(($0.x - displayedImageRect.minX) / max(1, displayedImageRect.width)), y: Double(($0.y - displayedImageRect.minY) / max(1, displayedImageRect.height))) }
        let imageWidth = imagePixelWidth
        let imageHeight = imagePixelHeight
        var twiceArea = 0.0
        for index in vertices.indices {
            let next = vertices[(index + 1) % vertices.count]
            twiceArea += vertices[index].x * imageWidth * next.y * imageHeight - next.x * imageWidth * vertices[index].y * imageHeight
        }
        let pixelArea = abs(twiceArea) / 2
        let areaMM2: Double
        if let pixels = currentPhoto.calibrationPixels, let mm = currentPhoto.calibrationMM, pixels > 0 {
            areaMM2 = pixelArea * pow(mm / pixels, 2)
        } else { areaMM2 = 0 }
        let label = areaMM2 > 0 ? String(format: "%.3f м²", areaMM2 / 1_000_000) : "Площадь · настройте масштаб"
        let first = vertices[0]
        let last = vertices[vertices.count - 1]
        let item = Measurement(startX: first.x, startY: first.y, endX: last.x, endY: last.y, valueMM: 0, label: label, kind: "area", vertices: vertices, areaMM2: areaMM2)
        store.updatePhoto(photo, projectID: projectID) { $0.measurements.append(item) }
        polygonPoints.removeAll()
        activeTool = "line"
    }

    private func nearestHandle(to point: CGPoint, in imageRect: CGRect) -> (id: UUID, handle: String)? {
        var best: (id: UUID, handle: String, distance: CGFloat)?
        for item in currentPhoto.measurements {
            let a = CGPoint(x: imageRect.minX + item.startX * imageRect.width, y: imageRect.minY + item.startY * imageRect.height)
            let b = CGPoint(x: imageRect.minX + item.endX * imageRect.width, y: imageRect.minY + item.endY * imageRect.height)
            for candidate in [("start", a), ("end", b)] {
                let distance = hypot(candidate.1.x - point.x, candidate.1.y - point.y)
                if distance < 28 && (best == nil || distance < best!.distance) {
                    best = (item.id, candidate.0, distance)
                }
            }
        }
        guard let best else { return nil }
        return (best.id, best.handle)
    }

    private func updateHandle(id: UUID, handle: String, point: CGPoint, imageRect: CGRect) {
        let x = Double((point.x - imageRect.minX) / imageRect.width)
        let y = Double((point.y - imageRect.minY) / imageRect.height)
        store.updatePhoto(photo, projectID: projectID) { record in
            guard let index = record.measurements.firstIndex(where: { $0.id == id }) else { return }
            if handle == "start" { record.measurements[index].startX = x; record.measurements[index].startY = y }
            else { record.measurements[index].endX = x; record.measurements[index].endY = y }
            if let pixels = record.calibrationPixels, let millimeters = record.calibrationMM, pixels > 0 {
                let item = record.measurements[index]
                let dx = (item.endX - item.startX) * imagePixelWidth
                let dy = (item.endY - item.startY) * imagePixelHeight
                let value = hypot(dx, dy) / pixels * millimeters
                record.measurements[index].valueMM = value
                record.measurements[index].label = formattedMeasurement(value)
            }
        }
    }

    private func fitRect(imageSize: CGSize, in size: CGSize) -> CGRect {
        let scale = min(size.width/imageSize.width, size.height/imageSize.height)
        let w = imageSize.width*scale, h = imageSize.height*scale
        return CGRect(x:(size.width-w)/2, y:(size.height-h)/2, width:w, height:h)
    }
    private func clamp(_ point: CGPoint, to rect: CGRect) -> CGPoint {
        CGPoint(x:min(max(point.x,rect.minX),rect.maxX), y:min(max(point.y,rect.minY),rect.maxY))
    }
    private func drawHandle(context: inout GraphicsContext, at point: CGPoint) {
        context.fill(Path(ellipseIn:CGRect(x:point.x-4,y:point.y-4,width:8,height:8)),with:.color(.yellow))
    }
    private func measurementValue(from a: CGPoint, to b: CGPoint, imageRect: CGRect) -> Double {
        guard let px=currentPhoto.calibrationPixels, let mm=currentPhoto.calibrationMM, px>0 else { return 0 }
        let normalizedDistance = hypot((b.x-a.x)/imageRect.width*imagePixelWidth, (b.y-a.y)/imageRect.height*imagePixelHeight)
        return normalizedDistance/px*mm
    }
    private var imagePixelWidth: Double {
        guard let data=store.imageData(for:photo), let image=UIImage(data:data) else { return 0 }
        return Double(image.size.width)
    }
    private var imagePixelHeight: Double {
        guard let data=store.imageData(for:photo), let image=UIImage(data:data) else { return 0 }
        return Double(image.size.height)
    }
    private var unitFactor: Double {
        switch displayUnit {
        case "см": return 10
        case "м": return 1000
        default: return 1
        }
    }

    private func formattedMeasurement(_ millimeters: Double, precision: Int = 0) -> String {
        let value = millimeters / unitFactor
        return String(format: "%.*f %@", precision, value, displayUnit)
    }

    private func saveCalibration() {
        guard firstPoint != nil, secondPoint != nil,
              let pixels = calibrationPixelDistance, pixels > 0,
              let entered=Double(calibration.replacingOccurrences(of:",",with:".")), entered>0 else { return }
        let mm = entered * unitFactor
        store.updatePhoto(photo,projectID:projectID) { record in
            record.calibrationPixels = pixels
            record.calibrationMM = mm
            for index in record.measurements.indices {
                let item = record.measurements[index]
                let dx = (item.endX - item.startX) * imagePixelWidth
                let dy = (item.endY - item.startY) * imagePixelHeight
                let value = hypot(dx, dy) / pixels * mm
                record.measurements[index].valueMM = value
                record.measurements[index].label = formattedMeasurement(value)
            }
        }
        isCalibrating=false; calibration=""; firstPoint=nil; secondPoint=nil; calibrationPixelDistance=nil
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: items, applicationActivities: nil) }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}