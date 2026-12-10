import Foundation
import UIKit
import Display
import ComponentFlow
import TelegramCore
import GiftItemComponent
import PlainButtonComponent
import TelegramPresentationData
import AccountContext
import LottieComponent
import BalancedTextComponent

final class GiftListItemComponent: Component {
    enum Subject {
        case profile
        case name
    }
    
    let context: AccountContext
    let theme: PresentationTheme
    let strings: PresentationStrings
    let subject: Subject
    let gifts: [StarGift.UniqueGift]
    let selectedId: Int64?
    let selectionUpdated: (StarGift.UniqueGift) -> Void
    let tag: AnyObject?
    
    init(
        context: AccountContext,
        theme: PresentationTheme,
        strings: PresentationStrings,
        subject: Subject,
        gifts: [StarGift.UniqueGift],
        selectedId: Int64?,
        selectionUpdated: @escaping (StarGift.UniqueGift) -> Void,
        tag: AnyObject?
    ) {
        self.context = context
        self.theme = theme
        self.strings = strings
        self.subject = subject
        self.gifts = gifts
        self.selectedId = selectedId
        self.selectionUpdated = selectionUpdated
        self.tag = tag
    }
    
    static func ==(lhs: GiftListItemComponent, rhs: GiftListItemComponent) -> Bool {
        if lhs.theme !== rhs.theme {
            return false
        }
        if lhs.strings !== rhs.strings {
            return false
        }
        if lhs.subject != rhs.subject {
            return false
        }
        if lhs.gifts != rhs.gifts {
            return false
        }
        if lhs.selectedId != rhs.selectedId {
            return false
        }
        if lhs.tag !== rhs.tag {
            return false
        }
        return true
    }
    
    final class View: UIView, ComponentTaggedView {
        public func matches(tag: Any) -> Bool {
            if let component = self.component, let componentTag = component.tag {
                let tag = tag as AnyObject
                if componentTag === tag {
                    return true
                }
            }
            return false
        }
        
        private let emptyResultsAnimation = ComponentView<Empty>()
        private let emptyResultsText = ComponentView<Empty>()

        private var giftItems: [AnyHashable: ComponentView<Empty>] = [:]
        
        private(set) var visibleBounds: CGRect?

        private var component: GiftListItemComponent?
        private var state: EmptyComponentState?
        
        private var isUpdating: Bool = false
        
        override public init(frame: CGRect) {
            super.init(frame: frame)
        }
        
        required public init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }
        
        func updateVisibleBounds(_ bounds: CGRect) {
            self.visibleBounds = bounds
            if !self.isUpdating {
                self.state?.updated()
            }
        }
        
        func update(component: GiftListItemComponent, availableSize: CGSize, state: EmptyComponentState, environment: Environment<Empty>, transition: ComponentTransition) -> CGSize {
            self.isUpdating = true
            defer {
                self.isUpdating = false
            }
            
            self.component = component
            self.state = state
            
            let presentationData = component.context.sharedContext.currentPresentationData.with { $0 }
                  
            let sideInset: CGFloat = 16.0
            let edgeInset: CGFloat = 16.0
            let topInset = edgeInset
            let columnSpacing: CGFloat = 10.0
            let rowSpacing: CGFloat = 10.0
            let itemsInRow = 3
            let effectiveGifts = component.gifts

            let rowsCount = Int(ceil(CGFloat(effectiveGifts.count) / CGFloat(itemsInRow)))
            let itemWidth = floorToScreenPixels((availableSize.width - sideInset * 2.0 - columnSpacing * CGFloat(itemsInRow - 1)) / CGFloat(itemsInRow))
            let itemHeight = itemWidth
            var validIds: [AnyHashable] = []
            var itemFrame = CGRect(origin: CGPoint(x: sideInset, y: topInset), size: CGSize(width: itemWidth, height: itemHeight))
            
            var contentHeight = topInset + edgeInset + itemHeight * CGFloat(rowsCount) + rowSpacing * CGFloat(rowsCount - 1)

            let fadeTransition: ComponentTransition = .easeInOut(duration: 0.25)
            if effectiveGifts.isEmpty {
                let emptyTextSpacing: CGFloat = 16.0
                let emptyAnimationHeight: CGFloat = 100.0
                
                let emptyResultsAnimationSize = self.emptyResultsAnimation.update(
                    transition: .immediate,
                    component: AnyComponent(LottieComponent(
                        content: LottieComponent.AppBundleContent(name: "Style")
                    )),
                    environment: {},
                    containerSize: CGSize(width: emptyAnimationHeight, height: emptyAnimationHeight)
                )
                
 
                let emptyText: String
                switch component.subject {
                case .profile:
                    emptyText = component.strings.ProfileColorSetup_NoProfileGiftsPlaceholder
                case .name:
                    emptyText = component.strings.ProfileColorSetup_NoNameGiftsPlaceholder
                }
                
                let emptyResultsTextSize = self.emptyResultsText.update(
                    transition: .immediate,
                    component: AnyComponent(
                        BalancedTextComponent(
                            text: .plain(NSAttributedString(string: emptyText, font: Font.regular(13.0), textColor: component.theme.list.itemSecondaryTextColor)),
                            horizontalAlignment: .center,
                            maximumNumberOfLines: 0
                        )
                    ),
                    environment: {},
                    containerSize: CGSize(width: availableSize.width - sideInset * 2.0, height: .greatestFiniteMagnitude)
                )
                
                let emptyTotalHeight = emptyResultsAnimationSize.height + emptyTextSpacing + emptyResultsTextSize.height
                let emptyAnimationY = topInset
                
                let emptyResultsAnimationFrame = CGRect(origin: CGPoint(x: floorToScreenPixels((availableSize.width - emptyResultsAnimationSize.width) / 2.0), y: emptyAnimationY), size: emptyResultsAnimationSize)
                let emptyResultsTextFrame = CGRect(origin: CGPoint(x: floorToScreenPixels((availableSize.width - emptyResultsTextSize.width) / 2.0), y: emptyResultsAnimationFrame.maxY + emptyTextSpacing), size: emptyResultsTextSize)
                
                if let view = self.emptyResultsAnimation.view as? LottieComponent.View {
                    if view.superview == nil {
                        view.alpha = 0.0
                        fadeTransition.setAlpha(view: view, alpha: 1.0)
                        self.addSubview(view)
                        view.playOnce()
                    }
                    view.frame = emptyResultsAnimationFrame
                }
                if let view = self.emptyResultsText.view {
                    if view.superview == nil {
                        view.alpha = 0.0
                        fadeTransition.setAlpha(view: view, alpha: 1.0)
                        self.addSubview(view)
                    }
                    view.frame = emptyResultsTextFrame
                }
                contentHeight = topInset + emptyTotalHeight + 21.0
            } else {
                if let view = self.emptyResultsAnimation.view {
                    fadeTransition.setAlpha(view: view, alpha: 0.0, completion: { _ in
                        view.removeFromSuperview()
                    })
                }
                if let view = self.emptyResultsText.view {
                    fadeTransition.setAlpha(view: view, alpha: 0.0, completion: { _ in
                        view.removeFromSuperview()
                    })
                }
            }

            for gift in effectiveGifts {
                var isVisible = false
                if let visibleBounds = self.visibleBounds, visibleBounds.intersects(itemFrame) {
                    isVisible = true
                }
                if isVisible {
                    let id = gift.id
                    let itemId = AnyHashable(id)
                    validIds.append(itemId)
                    
                    var itemTransition = transition
                    let visibleItem: ComponentView<Empty>
                    if let current = self.giftItems[itemId] {
                        visibleItem = current
                    } else {
                        visibleItem = ComponentView()
                        self.giftItems[itemId] = visibleItem
                        itemTransition = .immediate
                    }
                                        
                    let _ = visibleItem.update(
                        transition: itemTransition,
                        component: AnyComponent(
                            PlainButtonComponent(
                                content: AnyComponent(
                                    GiftItemComponent(
                                        context: component.context,
                                        style: .glass,
                                        theme: component.theme,
                                        strings: presentationData.strings,
                                        peer: nil,
                                        subject: .uniqueGift(gift: gift, price: nil),
                                        ribbon: nil,
                                        isHidden: false,
                                        isSelected: gift.id == component.selectedId,
                                        mode: .grid
                                    )
                                ),
                                effectAlignment: .center,
                                action: { [weak self] in
                                    guard let self, let component = self.component, let currentGift = component.gifts.first(where: { $0.id == gift.id }) else {
                                        return
                                    }
                                    component.selectionUpdated(currentGift)
                                },
                                animateAlpha: false,
                                // VoiceOver: the collectible as "Title #number", selected while it is the chosen one.
                                accessibility: ComponentAccessibility(label: gift.title.contains("#\(gift.number)") ? gift.title : "\(gift.title) #\(gift.number)", traits: gift.id == component.selectedId ? .selected : [])
                            )
                        ),
                        environment: {},
                        containerSize: itemFrame.insetBy(dx: -2.0, dy: -2.0).size
                    )
                    if let itemView = visibleItem.view {
                        if itemView.superview == nil {
                            self.insertSubview(itemView, at: 0)
                            
                            if !transition.animation.isImmediate {
                                itemView.layer.animateScale(from: 0.01, to: 1.0, duration: 0.25)
                                itemView.layer.animateAlpha(from: 0.0, to: 1.0, duration: 0.25)
                            }
                        }
                        itemTransition.setFrame(view: itemView, frame: itemFrame.insetBy(dx: -2.0, dy: -2.0))
                    }
                }
                itemFrame.origin.x += itemFrame.width + columnSpacing
                if itemFrame.maxX > availableSize.width {
                    itemFrame.origin.x = sideInset
                    itemFrame.origin.y += itemFrame.height + rowSpacing
                }
            }
            
            var removeIds: [AnyHashable] = []
            for (id, item) in self.giftItems {
                if !validIds.contains(id) {
                    removeIds.append(id)
                    if let itemView = item.view {
                        if !transition.animation.isImmediate {
                            itemView.layer.animateScale(from: 1.0, to: 0.01, duration: 0.25, removeOnCompletion: false)
                            itemView.layer.animateAlpha(from: 1.0, to: 0.0, duration: 0.25, removeOnCompletion: false, completion: { _ in
                                itemView.removeFromSuperview()
                            })
                        } else {
                            itemView.removeFromSuperview()
                        }
                    }
                }
            }
            for id in removeIds {
                self.giftItems.removeValue(forKey: id)
            }
            
            return CGSize(width: availableSize.width, height: contentHeight)
        }
    }

    func makeView() -> View {
        return View(frame: CGRect())
    }
    
    func update(view: View, availableSize: CGSize, state: EmptyComponentState, environment: Environment<Empty>, transition: ComponentTransition) -> CGSize {
        return view.update(component: self, availableSize: availableSize, state: state, environment: environment, transition: transition)
    }
}
