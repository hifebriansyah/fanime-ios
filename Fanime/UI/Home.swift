import SwiftUI

enum Route: Hashable {
    case search, downloads, remote, scan
    case anime(Int, String, String?)
}

extension Anime {
    var route: Route { .anime(id, title, cover) }
}

/// The three lists, and the way to everything else.
struct Home: View {
    @State private var api = Api()
    @State private var lists: Lists?
    @State private var disk: Disk?
    @State private var failed: String?
    @State private var tab = 0
    @State private var path: [Route] = []
    @State private var changing = false
    @State private var message: String?
    @State private var remote = Remote()
    @Environment(\.scenePhase) private var phase

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                header
                TabRow(tab: $tab)
                content
            }
            .background(Color.back)
            .foregroundStyle(Color.ink)
            .toolbar(.hidden, for: .navigationBar)
            .navigationTitle("fanime")
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .search: Search(api: api)
                case .downloads: DownloadsPage(api: api)
                case .scan: ScanPage(remote: remote) { path = [.remote] }
                case .remote: RemotePage(remote: remote)
                case let .anime(id, title, cover): AnimePage(api: api, remote: remote, id: id, title: title, cover: cover) { path.append(.remote) }
                }
            }
            // also when coming back from another page, which may have changed the list
            .task(id: [phase == .active, path.isEmpty]) { if phase == .active, path.isEmpty { await load() } }
        }
        .toast($message)
        .onOpenURL { link in // fanime://remote/123456, from the phone's own camera app
            guard let code = Remote.code(in: link.absoluteString) else { return }
            Task { if let problem = await remote.join(code) { message = problem } else { path = [.remote] } }
        }
        .onChange(of: remote.code) { if remote.code == nil, path.last == .remote { path.removeLast() } }
        .onChange(of: remote.message) { if let said = remote.message { (message, remote.message) = (said, nil) } }
        .sheet(isPresented: $changing) { SettingsSheet(api: api) { new in
            if new != api {
                api = new
                remote.api = new
                (lists, disk, failed) = (nil, nil, nil)
            }
            Task { await load() }
        } }
    }

    private var header: some View {
        HStack(spacing: 2) {
            Image("logo").resizable().frame(width: 48, height: 48).accessibilityLabel("fanime")
            Spacer()
            DiskBadge(disk: disk) { message = $0 }.padding(.trailing, 4)
            Button { path.append(remote.code == nil ? .scan : .remote) } label: { Icon("cast").foregroundStyle(remote.code == nil ? Color.ink : .brand).frame(width: 40, height: 44).contentShape(.rect) }
                .buttonStyle(.plain).accessibilityLabel("Remote control")
            IconButton(icon: "download", label: "Downloads") { path.append(.downloads) }
            IconButton(icon: "settings", label: "Settings") { changing = true }
            IconButton(icon: "search", label: "Search") { path.append(.search) }
        }
        .padding(.leading, 12).padding(.trailing, 8)
    }

    @ViewBuilder
    private var content: some View {
        if let lists {
            TabView(selection: $tab) {
                ForEach(Array(lists.tabs.enumerated()), id: \.offset) { index, list in
                    ScrollView {
                        if let failed { Text(verbatim: failed).font(.footnote).foregroundStyle(Color.bad).padding(.horizontal, 14).padding(.top, 6) }
                        if list.isEmpty { Note(text: "No items found.") }
                        AnimeGrid(api: api, list: list)
                    }
                    .contentMargins(.bottom, 30, for: .scrollContent)
                    .refreshable { await load() }
                    .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .ignoresSafeArea(edges: .bottom)
        } else if failed != nil {
            Lost { changing = true }
        } else {
            Loader()
        }
    }

    private func load() async {
        let api = api
        async let space = try? api.disk()
        do {
            let new = try await api.lists()
            if api != self.api { return }
            if new != lists { lists = new }
            failed = nil
        } catch {
            if api != self.api || Task.isCancelled { return }
            failed = "Error: \(error.localizedDescription)"
        }
        if let space = await space, api == self.api { disk = space }
    }
}

struct AnimeGrid: View {
    let api: Api
    let list: [Anime]

    var body: some View {
        CardGrid {
            ForEach(list) { anime in
                NavigationLink(value: anime.route) { Card(title: anime.title, line: anime.line, badge: anime.downloaded > 0 ? "\(anime.downloaded) MP4" : nil, cover: api.picture(anime.cover)) }.buttonStyle(.plain)
            }
        }
    }
}

struct Search: View {
    let api: Api
    @State private var words = ""
    @State private var results: [Anime]?
    @State private var searching: Task<Void, Never>?
    @State private var busy = false
    @State private var failed: String?

    var body: some View {
        VStack(spacing: 0) {
            SearchBox(hint: "Search anime", text: $words, onSearch: search)
            if busy {
                Loader()
            } else {
                ScrollView {
                    if let failed { Note(text: failed) } else if let results {
                        if results.isEmpty { Note(text: "No items found.") }
                        AnimeGrid(api: api, list: results)
                    }
                }
                .scrollDismissesKeyboard(.immediately)
            }
        }
        .page("Search")
    }

    private func search() {
        let words = words.trimmingCharacters(in: .whitespacesAndNewlines)
        if words.isEmpty { return }
        searching?.cancel()
        busy = true
        failed = nil
        searching = Task {
            do {
                let found = try await api.search(words)
                if Task.isCancelled { return }
                results = found
            } catch {
                if Task.isCancelled { return }
                failed = "Error: \(error.localizedDescription)"
            }
            busy = false
        }
    }
}
