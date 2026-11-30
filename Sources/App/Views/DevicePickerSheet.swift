import SwiftUI

/**
 * 扫描并绑定誉风土豆蓝牙控制盒的弹窗页面
 */
struct DevicePickerSheet: View {
    @ObservedObject var controller: MonitorController
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                YufengTheme.backgroundGradient
                    .ignoresSafeArea()

                List {
                    if let boundName = controller.boundDeviceName {
                        Section("当前绑定") {
                            HStack {
                                Text(boundName)
                                    .foregroundStyle(YufengTheme.textPrimary)
                                Spacer()
                                Button("解绑", role: .destructive) {
                                    controller.unbindDevice()
                                }
                                .font(.subheadline)
                            }
                            .listRowBackground(YufengTheme.glassFill)
                        }
                    }

                    Section("附近蓝牙设备") {
                        ForEach(controller.discoveredDevices) { device in
                            Button {
                                controller.selectDevice(device)
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: device.isPreferred ? "fanblades.fill" : "antenna.radiowaves.left.and.right")
                                        .foregroundStyle(device.isPreferred ? YufengTheme.tempNormal : YufengTheme.textSecondary)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(device.name)
                                            .font(.system(size: 15, weight: .semibold))
                                            .foregroundStyle(YufengTheme.textPrimary)
                                        if device.isPreferred {
                                            Text("誉风设备")
                                                .font(.caption2)
                                                .foregroundStyle(YufengTheme.tempNormal)
                                        }
                                    }
                                    Spacer()
                                    Text("\(device.rssi) dBm")
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(YufengTheme.textSecondary)
                                }
                                .padding(.vertical, 4)
                            }
                            .listRowBackground(YufengTheme.glassFill)
                        }
                    }
                }
                .scrollContentBackground(.hidden)
            }
            .navigationTitle("选择设备")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("关闭") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(controller.isScanning ? "停止" : "重扫") {
                        if controller.isScanning {
                            controller.stopDeviceScan()
                        } else {
                            controller.startDeviceScan()
                        }
                    }
                }
            }
            .onAppear {
                controller.startDeviceScan()
            }
            .onDisappear {
                controller.stopDeviceScan()
            }
        }
        .preferredColorScheme(.dark)
    }
}
