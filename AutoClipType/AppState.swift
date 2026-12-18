import Foundation
import Observation

@Observable
final class AppState {
    var isTyping = false
    var canPostEvents = PermissionService.canPostEvents
    var lastErrorMessage: String?
}