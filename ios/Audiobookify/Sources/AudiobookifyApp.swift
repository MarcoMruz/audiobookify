import AudiobookifyKit
import SwiftUI
import UserNotifications

@main
struct AudiobookifyApp: App {
    @State private var model: AppModel?
    @State private var opens = PendingOpens()
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        WindowGroup {
            WithLaunchAnimation {
                Group {
                    if let model { RootView(model: model) } else { Color("LaunchBackground").ignoresSafeArea() }
                }
                .task {
                    guard model == nil else { return }
                    let made = await delegate.models.model()
                    model = made
                    opens.deliver { url in Task { await made.open(url) } }
                    delegate.notices.onTap = { target in Task { await made.openFromNotice(target) } }
                }
                // Here, not on a screen that exists only once the app is ready: a book
                // opened from Mail during the launch animation must not be dropped.
                .onOpenURL { url in opens.receive(url, open: model.map { made in { url in Task { await made.open(url) } } }) }
            }
        }
    }
}

/// One model for the app, made on first need: by the screen, or by iOS waking the app
/// in the background to carry on a book, when there is no screen at all.
@MainActor
final class ModelHolder {
    private var making: Task<AppModel, Never>?

    func model() async -> AppModel {
        if let making { return await making.value }
        let task = Task { await Self.makeModel() }
        making = task
        return await task.value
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
                        scheduler: SystemScheduler(), noticeCentre: SystemNoticeCentre(), catchUp: SystemCatchUp())
    }
}

/// The notice delegate is set before launch finishes, or a tap that launched the app is lost.
final class AppDelegate: NSObject, UIApplicationDelegate {
    let notices = NoticeDelegate()
    @MainActor let models = ModelHolder()

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = notices
        SystemCatchUp.register { [models] task in
            // Woken without a screen, the paused books must be back in the queue first.
            Task {
                let model = await models.model()
                await model.restored()
                model.caughtUp(task)
            }
        }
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
