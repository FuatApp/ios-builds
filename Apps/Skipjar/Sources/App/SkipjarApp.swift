import JarCore
import SwiftUI

@main
struct SkipjarApp: App {
    @State private var pantry: Pantry
    @State private var till: Till
    @State private var billboard: Billboard
    @State private var desk: BuddyDesk
    private let flags: StartFlags

    init() {
        let flags = StartFlags()
        self.flags = flags
        _pantry = State(initialValue: Pantry(flags: flags))
        _till = State(initialValue: Till(flags: flags))
        _billboard = State(initialValue: Billboard.forApp(flags: flags))
        _desk = State(initialValue: BuddyDesk(voice: BuddyCasting.voice(rehearsal: flags.rehearsal)))
    }

    var body: some Scene {
        WindowGroup {
            JarRoot()
                .environment(pantry)
                .environment(till)
                .environment(billboard)
                .environment(desk)
                .preferredColorScheme(.dark)
                .task {
                    let ads = billboard
                    till.proChanged = { owns in ads.settlePro(owns) }
                    await till.reloadEntitlement()
                    await till.stock()
                }
        }
    }
}

/// Eingehender Link oder eingefügter Code, als Blatt angezeigt.
struct Inbox: Identifiable {
    let id = UUID()
    let message: RoundMessage
}

struct JarRoot: View {
    @Environment(Pantry.self) private var pantry
    @Environment(Till.self) private var till
    @Environment(Billboard.self) private var billboard
    @Environment(\.scenePhase) private var scenePhase

    enum Section: Hashable { case jar, buddy, circle, more }

    @State private var section = Section.jar
    @State private var inbox: Inbox?
    @State private var noticeOpen = false

    var body: some View {
        Group {
            if pantry.setupDone {
                tabs
            } else {
                SetupFlow()
            }
        }
        .tint(JarInk.mint)
        .onOpenURL { url in
            if let found = RoundCode.read(url.absoluteString) { inbox = Inbox(message: found) }
        }
        .sheet(item: $inbox) { item in
            InboxSheet(message: item.message) { opened in
                if opened { section = .circle }
            }
        }
        .sheet(isPresented: $noticeOpen) { BillboardNotice() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { billboard.cameBack() }
        }
        .onChange(of: noticeDue) { _, due in
            if due { noticeOpen = true }
        }
        .onAppear {
            if noticeDue { noticeOpen = true }
        }
    }

    /// Der Werbe-Hinweis erscheint erst nach dem Einrichten, nie über dem Einrichten.
    private var noticeDue: Bool {
        pantry.setupDone && till.checked && !till.ownsPro && billboard.wantsNotice && inbox == nil
    }

    private var tabs: some View {
        TabView(selection: $section) {
            JarScreen(openBuddy: { section = .buddy })
                .tabItem { Label("tab.jar", systemImage: "cube.fill") }
                .tag(Section.jar)
            BuddyScreen()
                .tabItem { Label("tab.buddy", systemImage: "bubble.left.and.text.bubble.right") }
                .tag(Section.buddy)
            CircleScreen()
                .tabItem { Label("tab.circle", systemImage: "person.3") }
                .tag(Section.circle)
            MoreScreen()
                .tabItem { Label("tab.more", systemImage: "ellipsis.circle") }
                .tag(Section.more)
        }
        .toolbarBackground(JarInk.aubergine, for: .tabBar)
        .toolbarBackground(.visible, for: .tabBar)
    }
}
