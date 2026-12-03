import SwiftUI
import PhotosUI
import UIKit
import ImageIO

enum NativeImages {
    @MainActor static func jpeg(_ item: PhotosPickerItem) async throws -> Data {
        guard let raw = try await item.loadTransferable(type: Data.self), raw.count <= 30_000_000,
              let source = CGImageSourceCreateWithData(raw as CFData, nil),
              let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 2000,
                kCGImageSourceShouldCacheImmediately: true
              ] as CFDictionary) else { throw APIError(status: 400, message: "Choose a supported photo smaller than 30 MB.") }
        // Decode only a bounded thumbnail, not the full camera image in memory.
        guard let data = UIImage(cgImage: thumbnail).jpegData(compressionQuality: 0.82), data.count <= 8_000_000 else { throw APIError(status: 400, message: "This photo is too large. Choose a smaller image.") }
        return data
    }
}

struct NativeProjectPhotos: View {
    @EnvironmentObject private var session: SessionStore
    let project: Project
    @State private var selection: PhotosPickerItem?
    @State private var pendingData: Data?
    @State private var pendingKey = UUID().uuidString
    @State private var pendingID: String?
    @State private var remove: ProjectFile?
    private var files: [ProjectFile] { (session.workspace?.uploads ?? []).filter { $0.projectId == project.id && $0.status == "ready" && $0.contentType.hasPrefix("image/") && ($0.userId == nil || $0.userId == project.customerId) } }
    var body: some View {
        AplimeList {
            Section("Project photos (\(files.count)/5)") {
                ForEach(files) { file in
                    ProjectPhotoView(file: file, expandable: true)
                    Button("Remove " + file.name, role: .destructive) { remove = file }.disabled(session.busy)
                }
                if files.count < 5 && pendingData == nil {
                    PhotosPicker(selection: $selection, matching: .images) { Label("Add photo", systemImage: "photo.badge.plus") }.disabled(session.busy)
                }
                if pendingData != nil {
                    Button("Retry unfinished upload") { Task { await upload() } }.disabled(session.busy)
                    Button("Discard unfinished upload", role: .destructive) { Task { await session.perform {
                        if let id = pendingID { let _: EmptyResponse = try await session.api.request("uploads/" + id, method: "DELETE") }
                        pendingID = nil; pendingData = nil; selection = nil
                    } } }.disabled(session.busy)
                }
                if session.busy { ProgressView("Saving photo…") }
            }
        }.navigationTitle("Project photos").nativeErrors()
            .onChange(of: selection) { _, value in
                guard let value else { return }
                Task { await session.perform {
                    pendingData = try await NativeImages.jpeg(value); pendingKey = UUID().uuidString; pendingID = nil
                }; if pendingData != nil { await upload() } }
            }
            .confirmationDialog("Remove this photo?", isPresented: Binding(get: { remove != nil }, set: { if !$0 { remove = nil } }), titleVisibility: .visible) {
                Button("Remove photo", role: .destructive) { Task { await session.perform {
                    guard let file = remove, let current = session.workspace?.projects.first(where: { $0.id == project.id }), let version = current.version else { return }
                    let _: EmptyResponse = try await session.api.request("projects/\(project.id)/actions", method: "POST", body: [
                        "type": "update_details", "expectedVersion": version, "title": current.title, "description": current.description,
                        "urgency": current.urgency, "budgetMin": current.budgetMin.map { $0 as Any } ?? NSNull(), "budgetMax": current.budgetMax.map { $0 as Any } ?? NSNull(),
                        "photos": ["expectedIds": files.map(\.id), "photoIds": files.filter { $0.id != file.id }.map(\.id)]
                    ])
                    remove = nil; await session.refresh()
                } } }
            }
    }
    private func upload() async {
        await session.perform {
            guard let data = pendingData else { return }
            if pendingID == nil {
                struct Reservation: Decodable { let id: String }
                let result: Reservation = try await session.api.request("projects/\(project.id)/photos/reservations", method: "POST", body: ["name": "Project photo.jpg", "contentType": "image/jpeg", "size": data.count, "clientKey": pendingKey])
                pendingID = result.id
            }
            guard let id = pendingID else { return }
            let _: EmptyResponse = try await session.api.request("project-photos/\(id)/content", method: "PUT", imageData: data)
            let _: EmptyResponse = try await session.api.request("projects/\(project.id)/photos/complete", method: "POST", body: ["photoIds": [id]])
            pendingData = nil; pendingID = nil; selection = nil; await session.refresh()
        }
    }
}

struct NativeReviewEditor: View {
    @EnvironmentObject private var session: SessionStore
    @Environment(\.dismiss) private var dismiss
    let project: Project
    @State private var rating = 0
    @State private var bodyText = ""
    @State private var showName = false
    @State private var photos: [ReviewPhoto] = []
    @State private var selection: PhotosPickerItem?
    @State private var confirm = false
    @State private var loaded = false
    var body: some View {
        AplimeForm {
            Section("Your experience") {
                Picker("Rating", selection: $rating) { Text("Choose a rating").tag(0); ForEach(1...5, id: \.self) { Text("\($0) stars").tag($0) } }
                TextField("Your review", text: $bodyText, axis: .vertical).lineLimit(4...12)
                Toggle("Show my first name and last initial", isOn: $showName)
            }
            Section("Optional photos (\(photos.count)/5)") {
                ForEach(photos) { photo in
                    NativeRemotePhoto(path: photo.url)
                    Button("Remove photo", role: .destructive) { Task { await session.perform {
                        let _: EmptyResponse = try await session.api.request("projects/\(project.id)/review-photos/\(photo.slot)", method: "DELETE")
                        try await loadPhotos()
                    } } }.disabled(session.busy)
                }
                if loaded && photos.count < 5 { PhotosPicker(selection: $selection, matching: .images) { Label("Add review photo", systemImage: "photo.badge.plus") }.disabled(session.busy) }
                if !loaded { Button("Load photos") { Task { await session.perform { try await loadPhotos() } } } }
            }
            Text("You can submit one review per completed project. After submission, the review and its photos cannot be edited. The professional may reply once.").font(.footnote)
            Button("Preview review") { confirm = true }.buttonStyle(NativePrimaryButton()).disabled(session.busy || rating == 0 || !loaded || bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || bodyText.count > 2000)
        }.navigationTitle("Review completed work").nativeErrors()
            .task { await session.perform { try await loadPhotos() } }
            .onChange(of: selection) { _, value in guard let value else { return }; Task { await session.perform {
                let data = try await NativeImages.jpeg(value)
                guard let slot = (1...5).first(where: { n in !photos.contains { $0.slot == n } }) else { return }
                let _: EmptyResponse = try await session.api.request("projects/\(project.id)/review-photos/\(slot)", method: "PUT", imageData: data)
                selection = nil; try await loadPhotos()
            } } }
            .sheet(isPresented: $confirm) {
                NavigationStack {
                    AplimeList {
                        Label("\(rating) stars", systemImage: "star.fill").foregroundStyle(.orange)
                        Text(bodyText)
                        Text(showName ? "Your first name and last initial will be public." : "Published without your name.").font(.footnote)
                        ForEach(photos) { NativeRemotePhoto(path: $0.url) }
                        Text("This review and its photos cannot be edited after publishing.").font(.footnote)
                        Button("Publish final review") { Task { await session.perform {
                            let _: EmptyResponse = try await session.api.request("projects/\(project.id)/review", method: "POST", body: ["rating": rating, "body": bodyText, "showName": showName])
                            confirm = false; await session.refresh(); dismiss()
                        } } }.disabled(session.busy)
                    }.navigationTitle("Preview review").toolbar { Button("Back to editing") { confirm = false } }.nativeErrors()
                }.environmentObject(session)
            }
    }
    private func loadPhotos() async throws { photos = try await session.api.request("projects/\(project.id)/review-photos"); loaded = true }
}

struct NativeRemotePhoto: View {
    @EnvironmentObject private var session: SessionStore
    let path: String
    @State private var fullScreen = false
    var body: some View {
        if let url = URL(string: path, relativeTo: session.api.config.apiURL)?.absoluteURL, url.scheme == "https" {
            Button { fullScreen = true } label: {
                AsyncImage(url: url) { image in image.resizable().scaledToFit().frame(maxHeight: 260) } placeholder: { Image(systemName: "photo").frame(height: 100) }
            }.buttonStyle(.plain).accessibilityLabel("View full photo")
            .sheet(isPresented: $fullScreen) {
                NavigationStack { NativeImageViewer(url: url).toolbar { Button("Close") { fullScreen = false } } }
            }
        }
    }
}

struct NativeReviewsView: View {
    @EnvironmentObject private var session: SessionStore
    let proID: String?
    @State private var reviews: [NativeReview] = []
    @State private var sort = "newest"
    @State private var rating = 0
    @State private var nextOffset: Int?
    @State private var replyTo: NativeReview?
    @State private var reply = ""
    @State private var error: String?
    var body: some View {
        AplimeList {
            if proID != nil {
                Picker("Sort", selection: $sort) { Text("Newest").tag("newest"); Text("Highest").tag("highest"); Text("Lowest").tag("lowest") }
                Picker("Rating", selection: $rating) { Text("All ratings").tag(0); ForEach(1...5, id: \.self) { Text("\($0) stars").tag($0) } }
            }
            if let error { Text(error).foregroundStyle(.red); Button("Try again") { Task { await load() } } }
            ForEach(reviews.filter { rating == 0 || $0.rating == rating }) { review in
                VStack(alignment: .leading, spacing: 10) {
                    Label("\(review.rating) stars", systemImage: "star.fill").foregroundStyle(.orange)
                    Text(review.reviewer ?? "Customer").font(.caption)
                    Text(review.body)
                    ForEach(review.photos ?? []) { NativeRemotePhoto(path: $0.url) }
                    if let projectID = review.projectId { NavigationLink("View review photos", destination: NativeSubmittedReviewPhotos(projectID: projectID)) }
                    if let reply = review.reply { Text("Professional response").font(.headline); Text(reply) }
                    else if session.workspace?.user.role == "pro", proID == nil || proID == session.workspace?.user.id {
                        Button("Reply once") { replyTo = review }
                    }
                }.padding(.vertical, 8)
            }
            if nextOffset != nil { Button("Load more") { Task { await load(more: true) } } }
            Section { NavigationLink("Report a review to support", destination: NativeSupportView()) }
        }.navigationTitle("Reviews").task(id: sort + String(rating)) { await load() }.refreshable { await load() }
            .sheet(item: $replyTo) { review in NavigationStack { AplimeForm {
                Text(review.body)
                TextField("Your response", text: $reply, axis: .vertical).lineLimit(4...10)
                Text("You can reply once. Your submitted response cannot be edited.").font(.footnote)
                Button("Submit response") { Task { await session.perform {
                    let _: EmptyResponse = try await session.api.request("reviews/\(review.id)/reply", method: "POST", body: ["reply": reply])
                    replyTo = nil; reply = ""; await session.refresh(); await load()
                } } }.disabled(session.busy || reply.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || reply.count > 1500)
            }.navigationTitle("Reply to review").toolbar { Button("Cancel") { replyTo = nil; reply = "" } }.nativeErrors() }.environmentObject(session) }
    }
    private func load(more: Bool = false) async {
        do {
            if let proID {
                struct Page: Decodable { let reviews: [NativeReview]; let nextOffset: Int? }
                let query = [URLQueryItem(name: "sort", value: sort), .init(name: "offset", value: String(more ? nextOffset ?? 0 : 0))]
                let page: Page = try await session.api.request("professionals/\(proID)/reviews", query: query)
                reviews = more ? reviews + page.reviews : page.reviews; nextOffset = page.nextOffset
            } else { reviews = session.workspace?.reviews ?? [] }
            error = nil
        } catch { self.error = error.localizedDescription }
    }
}

struct NativeSubmittedReviewPhotos: View {
    @EnvironmentObject private var session: SessionStore
    let projectID: String
    @State private var photos: [ReviewPhoto] = []
    @State private var error: String?
    var body: some View {
        AplimeList {
            ForEach(photos) { NativeRemotePhoto(path: $0.url) }
            if let error { Text(error).foregroundStyle(.red); Button("Retry") { Task { await load() } } }
            else if photos.isEmpty { Text("No photos were attached to this review.") }
        }.navigationTitle("Review photos").task { await load() }
    }
    private func load() async {
        do { photos = try await session.api.request("projects/\(projectID)/review-photos"); error = nil }
        catch { self.error = error.localizedDescription }
    }
}

struct NativeImageViewer: View {
    let url: URL
    @State private var scale: CGFloat = 1
    @GestureState private var gestureScale: CGFloat = 1
    var body: some View {
        GeometryReader { geometry in
            ScrollView([.horizontal, .vertical]) {
                AsyncImage(url: url) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFit().frame(width: geometry.size.width * min(4, max(1, scale * gestureScale)))
                            .gesture(MagnificationGesture().updating($gestureScale) { value, state, _ in state = value }.onEnded { scale = min(4, max(1, scale * $0)) })
                            .onTapGesture(count: 2) { scale = scale == 1 ? 2 : 1 }
                            .accessibilityLabel("Photo. Pinch or double-tap to zoom.")
                    } else if phase.error != nil { ContentUnavailableView("Photo unavailable", systemImage: "photo", description: Text("Close and reload the photo to try again.")) }
                    else { ProgressView().frame(width: geometry.size.width, height: geometry.size.height) }
                }
            }
        }.navigationTitle("Photo").navigationBarTitleDisplayMode(.inline)
    }
}
