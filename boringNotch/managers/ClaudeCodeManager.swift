//
//  ClaudeCodeManager.swift
//  boringNotch
//
//  Watches /tmp/boring-notch-claude.json for Claude Code activity updates
//  and reflects them in BoringViewCoordinator for display in the notch.
//
//  Claude Code hooks write to this file:
//    {"status":"running","action":"Reading file..."}
//    {"status":"complete"}
//    {"status":"idle"}
//

import Foundation
import SwiftUI

@MainActor
class ClaudeCodeManager: ObservableObject {
    static let shared = ClaudeCodeManager()

    private let statusFilePath = "/tmp/boring-notch-claude.json"
    private var pollingTask: Task<Void, Never>?
    private var completeTask: Task<Void, Never>?
    private var lastModificationDate: Date?

    private init() {
        startPolling()
    }

    private func startPolling() {
        pollingTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.checkStatus()
                try? await Task.sleep(for: .milliseconds(500))
            }
        }
    }

    private func checkStatus() {
        let attrs = try? FileManager.default.attributesOfItem(atPath: statusFilePath)
        guard let modDate = attrs?[.modificationDate] as? Date,
              modDate != lastModificationDate else { return }
        lastModificationDate = modDate

        guard let data = try? Data(contentsOf: URL(fileURLWithPath: statusFilePath)),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: String],
              let status = json["status"] else { return }

        let action = json["action"] ?? "Processing..."
        let coordinator = BoringViewCoordinator.shared

        switch status {
        case "running":
            completeTask?.cancel()
            withAnimation(.smooth) {
                coordinator.claudeCodeActive = true
                coordinator.claudeCodeComplete = false
                coordinator.claudeCodeAction = action
            }

        case "complete":
            withAnimation(.smooth) {
                coordinator.claudeCodeComplete = true
                coordinator.claudeCodeAction = "Done"
            }
            completeTask?.cancel()
            completeTask = Task { [weak coordinator] in
                try? await Task.sleep(for: .seconds(2))
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    withAnimation(.smooth) {
                        coordinator?.claudeCodeActive = false
                        coordinator?.claudeCodeComplete = false
                        coordinator?.claudeCodeAction = ""
                    }
                }
            }

        case "idle":
            completeTask?.cancel()
            withAnimation(.smooth) {
                coordinator.claudeCodeActive = false
                coordinator.claudeCodeComplete = false
                coordinator.claudeCodeAction = ""
            }

        default:
            break
        }
    }

    deinit {
        pollingTask?.cancel()
        completeTask?.cancel()
    }
}
