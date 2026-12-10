//
//  TorrentMonitoringService.swift
//  Pulled
//
//  Created by Daniil Vinogradov on 03/04/2024.
//

import MvvmFoundation
import UIKit
import UserNotifications

class TorrentMonitoringService {
    private let disposeBag = DisposeBag()
    @Injected private var torrentService: TorrentService

    init() {
        disposeBag.bind {
            torrentService.updateNotifier.sink { [unowned self] updateModel in
                checkDoneNotification(with: updateModel)
                checkStorageAvailability(with: updateModel)
            }
        }
    }
}

private extension TorrentMonitoringService {
    func checkStorageAvailability(with model: TorrentService.TorrentUpdateModel) {
        guard let handle = model.handle,
              let storage = handle.storage,
              !storage.allowed,
              !handle.snapshot.isPaused
        else { return }

        handle.pauseDownload()
    }

    func checkDoneNotification(with model: TorrentService.TorrentUpdateModel) {
        // Only a real finish: the torrent was downloading a moment ago. A torrent that loads at launch
        // (or after checking its files) already complete goes from an empty or checking snapshot
        // straight to done, which isn't news.
        guard let handle = model.handle,
              model.oldSnapshot.state == .downloading,
              model.oldSnapshot.friendlyState != .paused,
              model.oldSnapshot.progressWanted < 1,
              handle.snapshot.progressWanted >= 1
        else { return }

        if PreferencesStorage.shared.stopSeedingOnFinish {
            handle.pauseDownload()
        }

        guard PreferencesStorage.shared.isDownloadNotificationsEnabled else { return }

        let content = UNMutableNotificationContent()

        let hash = handle.snapshot.infoHashes.best.hex
        content.title = %"notification.done.title"
        content.body = %"notification.done.message_\(handle.snapshot.name)"
        content.sound = UNNotificationSound.default
        content.userInfo = ["hash": hash]

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        let identifier = hash
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)

        UNUserNotificationCenter.current().add(request)
        DispatchQueue.main.async {
            UIApplication.shared.applicationIconBadgeNumber += 1
        }
    }
}
