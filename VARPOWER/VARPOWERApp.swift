//
//  VARPOWERApp.swift
//  VARPOWER
//
//  Created by Alexis Guzman on 22/09/2026.
//

import SwiftUI
import CoreData

@main
struct VARPOWERApp: App {
    let persistenceController = PersistenceController.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(\.managedObjectContext, persistenceController.container.viewContext)
        }
    }
}
