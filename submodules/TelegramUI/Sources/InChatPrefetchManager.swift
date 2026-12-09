import Foundation
import SwiftSignalKit
import Postbox
import TelegramCore
import TelegramUIPreferences
import AccountContext
import PhotoResources
import UniversalMediaPlayer
import ChatMessageInteractiveMediaNode
import TelegramUniversalVideoContent

private final class PrefetchMediaContext {
    let fetchDisposable = MetaDisposable()
    
    init() {
    }
}

struct InChatPrefetchOptions: Equatable {
    let networkType: MediaAutoDownloadNetworkType
    let peerType: MediaAutoDownloadPeerType
}

final class InChatPrefetchManager {
    private let context: AccountContext
    private var settings: MediaAutoDownloadSettings
    private var options: InChatPrefetchOptions?
    
    private var messages: [(Message, Media)] = []
    private var directionIsToLater: Bool = true
    
    private var contexts: [MediaId: PrefetchMediaContext] = [:]
    private var searchVideoIds = Set<MediaId>()
    private var searchVideoFetches: [MediaId: Disposable] = [:]
    
    init(context: AccountContext) {
        self.context = context
        self.settings = context.sharedContext.currentAutomaticMediaDownloadSettings
    }
    
    deinit {
        for fetch in self.searchVideoFetches.values {
            fetch.dispose()
        }
        for (_, context) in self.contexts {
            context.fetchDisposable.dispose()
        }
    }
    
    func updateAutoDownloadSettings(_ settings: MediaAutoDownloadSettings) {
        if self.settings != settings {
            self.settings = settings
            self.update()
        }
    }
    
    func updateOptions(_ options: InChatPrefetchOptions) {
        if self.options != options {
            self.options = options
            self.update()
        }
    }
    
    func updateMessages(_ messages: [(Message, Media)], directionIsToLater: Bool) {
        self.messages = messages
        self.directionIsToLater = directionIsToLater
        self.update()
    }

    func updateVisibleSearchVideos(_ videos: [(Message, TelegramMediaFile)]) {
        var visibleIds = Set<MediaId>()
        var visibleVideos: [(Message, TelegramMediaFile)] = []
        if self.options?.networkType == .wifi, self.context.sharedContext.currentAutomaticMediaDownloadSettings.wifi.enabled {
            for (message, file) in videos {
                guard self.searchVideoIds.contains(file.fileId) || self.searchVideoIds.count < 6 else {
                    continue
                }
                if visibleIds.insert(file.fileId).inserted {
                    self.searchVideoIds.insert(file.fileId)
                    visibleVideos.append((message, file))
                    if visibleVideos.count == 2 {
                        break
                    }
                }
            }
        }
        for id in Set(self.searchVideoFetches.keys).subtracting(visibleIds) {
            self.searchVideoFetches.removeValue(forKey: id)?.dispose()
        }
        for (message, file) in visibleVideos where self.searchVideoFetches[file.fileId] == nil {
            let postbox = self.context.account.postbox
            let location: MediaResourceUserLocation = .peer(message.id.peerId)
            let reference: FileMediaReference = .message(message: MessageReference(message), media: file)
            let maximumBytes: Int64 = 1024 * 1024
            let fetch: Signal<Never, NoError>
            if NativeVideoContent.isHLSVideo(file: file) {
                fetch = HLSVideoContent.minimizedHLSQualityPreloadData(postbox: postbox, file: reference, userLocation: location, prefixSeconds: 2, autofetchPlaylist: true, codecConfiguration: HLSCodecConfiguration(context: self.context))
                |> mapToSignal { result -> Signal<Never, NoError> in
                    guard let (qualityFile, range) = result, range.upperBound - range.lowerBound <= maximumBytes else {
                        return .complete()
                    }
                    return freeMediaFileResourceInteractiveFetched(postbox: postbox, userLocation: location, fileReference: qualityFile, resource: qualityFile.media.resource, range: (range, .default))
                    |> ignoreValues
                    |> `catch` { _ in .complete() }
                }
            } else if let size = file.size, size > 0 {
                fetch = freeMediaFileResourceInteractiveFetched(postbox: postbox, userLocation: location, fileReference: reference, resource: file.resource, range: (0 ..< min(size, maximumBytes), .default))
                |> ignoreValues
                |> `catch` { _ in .complete() }
            } else {
                continue
            }
            self.searchVideoFetches[file.fileId] = fetch.startStrict()
        }
    }
    
    private func update() {
        guard let options = self.options else {
            return
        }
        
        var validIds = Set<MediaId>()
        for (message, media) in self.messages {
            guard let id = media.id else {
                continue
            }
            if validIds.contains(id) {
                continue
            }
            
            var mediaResource: MediaResource?
            
            var automaticDownload: InteractiveMediaNodeAutodownloadMode = .none
            
            if let telegramImage = media as? TelegramMediaImage {
                mediaResource = largestRepresentationForPhoto(telegramImage)?.resource
                if shouldDownloadMediaAutomatically(settings: self.settings, peerType: options.peerType, networkType: options.networkType, authorPeerId: nil, contactsPeerIds: [], media: .image(telegramImage)) {
                    automaticDownload = .full
                }
            } else if let telegramFile = media as? TelegramMediaFile {
                mediaResource = telegramFile.resource
                // An adaptive (HLS) video plays from its quality files, never from the original: prefetching the original
                // (its first seconds, or all of it) only costs data. The bubble preloads the HLS preload quality when it is
                // shown.
                if NativeVideoContent.isHLSVideo(file: telegramFile) {
                } else if shouldDownloadMediaAutomatically(settings: self.settings, peerType: options.peerType, networkType: options.networkType, authorPeerId: nil, contactsPeerIds: [], media: .file(telegramFile)) {
                    automaticDownload = .full
                } else if shouldPredownloadMedia(settings: self.settings, peerType: options.peerType, networkType: options.networkType, media: .file(telegramFile)) {
                    automaticDownload = .prefetch
                }
            }
            
            if case .none = automaticDownload {
                continue
            }
            guard let resource = mediaResource else {
                continue
            }
            
            validIds.insert(id)
            let context: PrefetchMediaContext
            if let current = self.contexts[id] {
                context = current
            } else {
                context = PrefetchMediaContext()
                self.contexts[id] = context
                
                let priority: FetchManagerPriority = .foregroundPrefetch(direction: self.directionIsToLater ? .toLater : .toEarlier, localOrder: message.index)
                
                if case .full = automaticDownload {
                    if let image = media as? TelegramMediaImage {
                        context.fetchDisposable.set(messageMediaImageInteractiveFetched(fetchManager: self.context.fetchManager, messageId: message.id, messageReference: MessageReference(message), image: image, resource: resource, userInitiated: false, priority: priority, storeToDownloadsPeerId: nil).startStrict())
                    } else if let _ = media as? TelegramMediaWebFile {
                        //strongSelf.fetchDisposable.set(chatMessageWebFileInteractiveFetched(account: context.account, image: image).startStrict())
                    } else if let file = media as? TelegramMediaFile {
                        let fetchSignal = messageMediaFileInteractiveFetched(fetchManager: self.context.fetchManager, messageId: message.id, messageReference: MessageReference(message), file: file, userInitiated: false, priority: priority)
                        context.fetchDisposable.set(fetchSignal.startStrict())
                    }
                } else if case .prefetch = automaticDownload, message.id.peerId.namespace != Namespaces.Peer.SecretChat {
                    if let file = media as? TelegramMediaFile, let _ = file.size {
                        context.fetchDisposable.set(preloadVideoResource(postbox: self.context.account.postbox, userLocation: .peer(message.id.peerId), userContentType: MediaResourceUserContentType(file: file), resourceReference: FileMediaReference.message(message: MessageReference(message), media: file).resourceReference(file.resource), duration: 4.0).startStrict())
                    }
                }
            }
        }
        var removeIds: [MediaId] = []
        for key in self.contexts.keys {
            if !validIds.contains(key) {
                removeIds.append(key)
            }
        }
        for id in removeIds {
            if let context = self.contexts.removeValue(forKey: id) {
                context.fetchDisposable.dispose()
            }
        }
    }
}
