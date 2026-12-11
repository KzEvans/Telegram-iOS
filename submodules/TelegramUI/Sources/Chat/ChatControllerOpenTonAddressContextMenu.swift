import Foundation
import UIKit
import SwiftSignalKit
import AsyncDisplayKit
import Display
import ContextUI
import AccountContext
import UndoUI
import ChatControllerInteraction

extension ChatControllerImpl {
    func openTonAddressContextMenu(address: String, params: ChatControllerInteraction.LongTapParams) {
        guard let contentNode = params.contentNode, let window = self.window else {
            params.progress?.set(.single(false))
            params.contentNode?.removeFromSupernode()
            return
        }

        let source: ContextContentSource = .extracted(ChatMessageLinkContextExtractedContentSource(chatNode: self.chatDisplayNode, contentNode: contentNode))
        let copyItem: ContextMenuItem = .action(ContextMenuActionItem(text: self.presentationData.strings.Wallet_CopyAddress, icon: { theme in
            return generateTintedImage(image: UIImage(bundleImageName: "Chat/Context Menu/Copy"), color: theme.contextMenu.primaryColor)
        }, action: { [weak self] _, dismiss in
            dismiss(.default)
            guard let self else {
                return
            }
            UIPasteboard.general.string = address
            self.present(UndoOverlayController(presentationData: self.presentationData, content: .copy(text: self.presentationData.strings.Wallet_AddressCopied), elevatedLayout: false, animateInAsReplacement: false, action: { _ in return false }), in: .current)
        }))
        params.progress?.set(.single(false))
        let controller = makeContextController(presentationData: self.presentationData, source: source, items: .single(ContextController.Items(content: .list([copyItem]))), recognizer: params.gesture, gesture: nil, disableScreenshots: false)
        controller.dismissed = { [weak self] in
            self?.canReadHistory.set(true)
        }
        self.canReadHistory.set(false)
        window.presentInGlobalOverlay(controller)
    }
}
