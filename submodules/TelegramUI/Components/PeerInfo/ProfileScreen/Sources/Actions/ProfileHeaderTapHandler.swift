import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import PremiumUI
import ProfileLevelInfoScreen
import ProfileModel
import PresentationDataUtils

/// The header's taps (report I §6): the level badge's sheet, the name badge's Premium intro (an emoji status's with its
/// pack) and a collectible status's gift. Ported from today's header actions, `displayPremiumIntro` and
/// `openUniqueGift`.
final class ProfileHeaderTapHandler: ProfileActionHandler {
    private let environment: ProfileActionEnvironment
    /// Today's 1 s debounce on the Premium intro.
    private var lastPremiumIntroTimestamp: Double?

    init(environment: ProfileActionEnvironment) {
        self.environment = environment
    }

    func perform(_ action: ProfileAction, source: ProfileActionSource) -> Bool {
        switch action {
        case .openHiddenStatusIntro:
            self.openHiddenStatusIntro()
        case .openLevelInfo:
            self.openLevelInfo()
        case let .openPremiumIntro(emojiStatusFileId, overPhoto):
            var sourceView: UIView?
            if case let .row(_, view) = source {
                sourceView = view
            }
            self.openPremiumIntro(emojiStatusFileId: emojiStatusFileId, overPhoto: overPhoto, sourceView: sourceView)
        case .openUniqueGift:
            let environment = self.environment
            let strings = environment.presentationData.strings
            environment.present(textAlertController(
                context: environment.context,
                updatedPresentationData: environment.updatedPresentationData,
                title: strings.PeerInfo_PaneGifts,
                text: strings.Gift_View_UnavailableTitle,
                actions: [TextAlertAction(type: .defaultAction, title: strings.Common_OK, action: {})]
            ))
        default:
            return false
        }
        return true
    }

    /// "when?": today's last-seen Premium explainer (`makePremiumPrivacyControllerController(.presence)`).
    private func openHiddenStatusIntro() {
        let environment = self.environment
        guard let peer = environment.userPeer else {
            return
        }
        environment.push(environment.context.sharedContext.makePremiumPrivacyControllerController(context: environment.context, subject: .presence, peerId: peer.id))
    }

    private func openLevelInfo() {
        let environment = self.environment
        guard let peer = environment.userPeer, let cachedUserData = environment.data?.cachedData as? CachedUserData, let starRating = cachedUserData.starRating else {
            return
        }
        environment.push(ProfileLevelInfoScreen(context: environment.context, peer: peer, starRating: starRating, pendingStarRating: cachedUserData.pendingStarRating, customTheme: environment.presentationData.theme))
    }

    /// The Premium intro, from the emoji status the header shows (with its pack, resolved first) or the Premium badge.
    private func openPremiumIntro(emojiStatusFileId: Int64?, overPhoto: Bool, sourceView: UIView?) {
        let environment = self.environment
        let context = environment.context
        guard let peer = environment.userPeer else {
            return
        }
        let now = CACurrentMediaTime()
        if let lastPremiumIntroTimestamp, now < lastPremiumIntroTimestamp + 1.0 {
            return
        }
        self.lastPremiumIntroTimestamp = now
        guard !PremiumConfiguration.with(appConfiguration: context.currentAppConfiguration.with { $0 }).isPremiumDisabled else {
            return
        }

        let premiumSource: Signal<PremiumSource, NoError>
        if let fileId = emojiStatusFileId {
            premiumSource = context.engine.stickers.resolveInlineStickers(fileIds: [fileId])
            |> mapToSignal { files -> Signal<(TelegramMediaFile, LoadedStickerPack)?, NoError> in
                guard let file = files[fileId] else {
                    return .single(nil)
                }
                return context.engine.stickers.customEmojiPack(file: file)
                |> map { pack -> (TelegramMediaFile, LoadedStickerPack)? in
                    if let pack, case let .result(_, items, _) = pack {
                        return items.first.flatMap { ($0.file._parse(), pack) }
                    }
                    return nil
                }
            }
            |> take(1)
            |> map { fileAndPack -> PremiumSource in
                return .emojiStatus(peer.id, fileId, fileAndPack?.0, fileAndPack?.1)
            }
        } else {
            premiumSource = .single(.profile(peer.id))
        }
        let _ = (premiumSource
        |> deliverOnMainQueue).startStandalone(next: { [weak environment] source in
            guard let environment, let controller = environment.controller else {
                return
            }
            let introController = PremiumIntroScreen(context: context, source: source)
            introController.sourceView = sourceView
            introController.containerView = controller.navigationController?.view
            introController.animationColor = overPhoto ? .white : environment.presentationData.theme.list.itemAccentColor
            environment.push(introController)
        })
    }

}
