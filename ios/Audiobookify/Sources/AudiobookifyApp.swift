import AudiobookifyKit
import SwiftUI
import UserNotifications

@main
struct AudiobookifyApp: App {
    @State private var model: AppModel?
    @State private var opens = PendingOpens()
    @State private var taps = PendingTaps()
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        WindowGroup {
            WithLaunchAnimation {
                Group {
                    if let model { RootView(model: model) } else { Color("LaunchBackground").ignoresSafeArea() }
                }
                .task {
                    guard model == nil else { return }
                    let made = await Self.makeModel()
                    model = made
                    opens.deliver { url in Task { await made.open(url) } }
                    let play: (String) -> Void = { folder in Task { await made.playFromNotice(folder) } }
                    delegate.notices.onTap = { [taps] folder in taps.receive(folder, open: play) }
                    taps.deliver(play)
                }
                // Here, not on a screen that exists only once the app is ready: a book
                // opened from Mail during the launch animation must not be dropped.
                .onAppear { if model == nil { delegate.notices.onTap = { [taps] in taps.receive($0, open: nil) } } }
                .onOpenURL { url in opens.receive(url, open: model.map { made in { url in Task { await made.open(url) } } }) }
            }
        }
    }

    /// Finding iCloud can take a moment and must not hold up the main thread,
    /// so it happens while the launch animation plays.
    private static func makeModel() async -> AppModel {
        let paths = AppPaths.standard()
        let location = await Task.detached {
            LibraryLocation.resolve(onDevice: paths.library, container: {
                FileManager.default.url(forUbiquityContainerIdentifier: LibraryLocation.containerID)
            })
        }.value
        return AppModel(paths: paths, installer: VoiceInstaller(directory: paths.voices), location: location,
                        scheduler: SystemScheduler(), noticeCentre: SystemNoticeCentre())
    }
}

/// The notice delegate is set before launch finishes, or a tap that launched the app is lost.
final class AppDelegate: NSObject, UIApplicationDelegate {
    let notices = NoticeDelegate()

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = notices
        return true
    }
}

/// Books handed to the app before it is ready, opened once it is.
@MainActor
final class PendingOpens {
    private var waiting: [URL] = []

    func receive(_ url: URL, open: ((URL) -> Void)?) {
        guard let open else { waiting.append(url); return }
        open(url)
    }

    func deliver(_ open: (URL) -> Void) {
        let urls = waiting
        waiting = []
        urls.forEach(open)
    }
}
