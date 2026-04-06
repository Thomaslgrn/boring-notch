//
//  AirPodsLiveActivityView.swift
//  boringNotch
//

import SwiftUI

enum AirPodsLiveActivityMetrics {
    static func iconSize(closedNotchHeight: CGFloat) -> CGFloat {
        max(0, closedNotchHeight - 18)
    }

    static func leftPanelWidth(closedNotchHeight: CGFloat) -> CGFloat {
        iconSize(closedNotchHeight: closedNotchHeight) + 8
    }

    static func rightPanelWidth(
        isConnecting: Bool,
        isDisconnecting: Bool
    ) -> CGFloat {
        if isConnecting { return 80 }
        if isDisconnecting { return 90 }
        return 120
    }

    static func centerOffset(
        closedNotchHeight: CGFloat,
        isConnecting: Bool,
        isDisconnecting: Bool
    ) -> CGFloat {
        let leftWidth = leftPanelWidth(closedNotchHeight: closedNotchHeight)
        let rightWidth = rightPanelWidth(
            isConnecting: isConnecting,
            isDisconnecting: isDisconnecting
        )

        return (rightWidth - leftWidth) / 2
    }

    static func activityWidth(
        closedNotchWidth: CGFloat,
        closedNotchHeight: CGFloat,
        isConnecting: Bool,
        isDisconnecting: Bool
    ) -> CGFloat {
        let leftWidth = leftPanelWidth(closedNotchHeight: closedNotchHeight)
        let rightWidth = rightPanelWidth(
            isConnecting: isConnecting,
            isDisconnecting: isDisconnecting
        )

        return leftWidth + closedNotchWidth + rightWidth
    }
}

struct AirPodsLiveActivityView: View {
    @EnvironmentObject var vm: BoringViewModel
    @ObservedObject var airPodsManager = AirPodsManager.shared

    private var contentHeight: CGFloat {
        max(0, vm.effectiveClosedNotchHeight - 12)
    }

    private var iconSize: CGFloat {
        AirPodsLiveActivityMetrics.iconSize(closedNotchHeight: vm.effectiveClosedNotchHeight)
    }

    private var iconPanelWidth: CGFloat {
        AirPodsLiveActivityMetrics.leftPanelWidth(
            closedNotchHeight: vm.effectiveClosedNotchHeight
        )
    }

    private var rightPanelWidth: CGFloat {
        AirPodsLiveActivityMetrics.rightPanelWidth(
            isConnecting: airPodsManager.isConnecting,
            isDisconnecting: airPodsManager.isDisconnecting
        )
    }

    private var hasAnyBatteryData: Bool {
        airPodsManager.battery.left != nil
            || airPodsManager.battery.right != nil
            || airPodsManager.battery.case != nil
    }

    var body: some View {
        HStack(spacing: 0) {
            Image(systemName: "airpodspro")
                .font(.system(size: iconSize))
                .frame(width: iconPanelWidth, height: contentHeight)
                .foregroundStyle(airPodsManager.isDisconnecting ? Color.secondary : Color.white)
                .modifier(AirPodsIconEffect(
                    isConnecting: airPodsManager.isConnecting,
                    isDisconnecting: airPodsManager.isDisconnecting
                ))

            Rectangle()
                .fill(.black)
                .frame(width: vm.closedNotchSize.width, height: contentHeight)

            HStack {
                rightContent
                Spacer(minLength: 0)
            }
            .frame(width: rightPanelWidth, height: contentHeight)
        }
        .frame(height: vm.effectiveClosedNotchHeight)
        .clipped()
    }

    @ViewBuilder
    private var rightContent: some View {
        if airPodsManager.isConnecting {
            Text("Connecting…")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        } else if airPodsManager.isDisconnecting {
            Text("Disconnected")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        } else if hasAnyBatteryData {
            HStack(spacing: 6) {
                batteryTile(level: airPodsManager.battery.left, label: "L")
                batteryTile(level: airPodsManager.battery.right, label: "R")
                batteryTile(level: airPodsManager.battery.case, label: "Case")
            }
        } else {
            Text(airPodsManager.deviceName)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.white.opacity(0.7))
                .lineLimit(1)
                .truncationMode(.tail)
        }
    }

    private func batteryTile(level: Int?, label: String) -> some View {
        let isLow = isLowBattery(level)

        return VStack(spacing: 1) {
            Text(label)
                .font(.system(size: 8, weight: .medium))
                .foregroundStyle(.secondary)
            Text(level.map { "\($0)%" } ?? "--")
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundStyle(isLow ? .red : (level == nil ? .secondary : .white))
        }
        .frame(width: 36)
    }

    private func isLowBattery(_ level: Int?) -> Bool {
        guard let level else { return false }
        return level < 20
    }
}

// Separate modifier to avoid ViewBuilder issues with symbolEffect
private struct AirPodsIconEffect: ViewModifier {
    let isConnecting: Bool
    let isDisconnecting: Bool

    @State private var rotation: Double = 0

    func body(content: Content) -> some View {
        content
            .rotationEffect(.degrees(rotation))
            .onChange(of: isConnecting) { _, connecting in
                if connecting {
                    rotation = 0
                    withAnimation(.linear(duration: 1.0).repeatForever(autoreverses: false)) {
                        rotation = 360
                    }
                } else {
                    withAnimation(.easeOut(duration: 0.2)) {
                        rotation = 0
                    }
                }
            }
            .onChange(of: isDisconnecting) { _, disconnecting in
                if disconnecting {
                    rotation = 0
                    withAnimation(.easeInOut(duration: 0.5)) {
                        rotation = -360
                    }
                }
            }
    }
}
