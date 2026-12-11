import Foundation
import TelegramCore
import AccountContext
import ProfileModel

final class ProfileGroupCallHandler: ProfileActionHandler {
    init(environment: ProfileActionEnvironment, peerId: EnginePeer.Id) {
    }

    func perform(_ action: ProfileAction, source: ProfileActionSource) -> Bool {
        guard case .groupVoiceChat = action else {
            return false
        }
        if case let .button(_, _, buttonGesture) = source {
            buttonGesture?.cancel()
        }
        return true
    }
}
