import SwiftUI
import CoreData

@main
struct VARPOWERApp: App {
    let persistenceController = PersistenceController.shared

    init() {
        AudioDeLaApp.paraReproducir()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(\.managedObjectContext, persistenceController.container.viewContext)
        }
    }
}
