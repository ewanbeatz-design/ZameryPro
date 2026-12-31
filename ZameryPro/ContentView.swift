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
            .sheet(isPresented: $showShare) {
                if let shareURL { ShareSheet(items: [shareURL]) }
            }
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
                Button { showCreate = true } label: {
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
                    PhotosPicker(selection: $pickerItem, matching: .images) {
                        Label("Добавить фото", systemImage: "plus").font(.subheadline.weight(.semibold))
                    }
                }.padding(.horizontal)
                if project.photos.isEmpty {
                    ContentUnavailableView("Добавьте фотографии", systemImage: "camera", description: Text("Выберите снимки из галереи. Съёмка камерой будет доступна в следующем обновлении."))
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
    @State private var firstPoint: CGPoint?
    @State private var secondPoint: CGPoint?
    @State private var isCalibrating = false
    @State private var zoom: CGFloat = 1

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button(action: close) { Image(systemName: "chevron.left") }
                Spacer()
                Text(photo.title).font(.headline)
                Spacer()
                Button { isCalibrating.toggle(); firstPoint = nil; secondPoint = nil } label: {
                    Text(isCalibrating ? "Отмена" : "Масштаб").font(.subheadline.weight(.semibold))
                }
            }.padding()
            ZStack {
                Color.black
                if let data = store.imageData(for: photo), let image = UIImage(data: data) {
                    GeometryReader { geo in
                        Image(uiImage: image).resizable().scaledToFit()
                            .overlay {
                                Canvas { context, size in
                                    if let a = firstPoint, let b = secondPoint {
                                        var path = Path(); path.move(to: a); path.addLine(to: b)
                                        context.stroke(path, with: .color(.yellow), lineWidth: 3)
                                        [a,b].forEach { p in context.fill(Path(ellipseIn: CGRect(x:p.x-5,y:p.y-5,width:10,height:10)), with: .color(.yellow)) }
                                    }
                                }
                            }
                            .contentShape(Rectangle())
                            .gesture(DragGesture(minimumDistance: 0).onEnded { v in
                                let p = v.location
                                if isCalibrating {
                                    if firstPoint == nil { firstPoint = p } else { secondPoint = p }
                                } else {
                                    addMeasurement(point: p, size: geo.size)
                                }
                            })
                    }
                }
            }
            .frame(maxHeight: .infinity)
            .overlay(alignment: .topLeading) {
                Text(isCalibrating ? "Отметьте две точки известного расстояния" : "Нажмите на фото, чтобы добавить отметку")
                    .font(.caption).padding(8).background(.black.opacity(0.6), in: Capsule()).foregroundStyle(.white).padding(12)
            }
            if isCalibrating {
                HStack {
                    TextField("Расстояние, мм", text: $calibration).keyboardType(.decimalPad).textFieldStyle(.roundedBorder)
                    Button("Сохранить") { saveCalibration() }.buttonStyle(.borderedProminent).disabled(firstPoint == nil || secondPoint == nil || Double(calibration.replacingOccurrences(of:",",with:".")) == nil)
                }.padding()
            } else {
                HStack {
                    Label("Замеры: \(photo.measurements.count)", systemImage: "ruler")
                    Spacer()
                    Button("Отменить последний") {
                        store.updatePhoto(photo, projectID: projectID) { if !$0.measurements.isEmpty { $0.measurements.removeLast() } }
                    }.disabled(photo.measurements.isEmpty)
                }.padding()
            }
        }.background(Color.black).foregroundStyle(.white)
    }

    private func saveCalibration() {
        guard let a = firstPoint, let b = secondPoint,
              let mm = Double(calibration.replacingOccurrences(of:",",with:".")) else { return }
        let pixels = hypot(b.x-a.x, b.y-a.y)
        store.updatePhoto(photo, projectID: projectID) { $0.calibrationPixels = pixels; $0.calibrationMM = mm }
        isCalibrating = false; calibration = ""
    }

    private func addMeasurement(point: CGPoint, size: CGSize) {
        let value: Double
        if let px = photo.calibrationPixels, let mm = photo.calibrationMM, px > 0 {
            value = Double(size.width) / px * mm
        } else { value = 0 }
        let m = Measurement(startX: Double(point.x/size.width), startY: Double(point.y/size.height),
                            endX: Double(point.x/size.width), endY: Double(point.y/size.height),
                            valueMM: value, label: value > 0 ? "\(Int(value)) мм" : "Точка — задайте масштаб")
        store.updatePhoto(photo, projectID: projectID) { $0.measurements.append(m) }
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: items, applicationActivities: nil) }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}