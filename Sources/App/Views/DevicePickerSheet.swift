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
                Color(.systemGroupedBackground)
                    .ignoresSafeArea()

                List {
                    if let boundName = controller.boundDeviceName {
                        Section("当前绑定") {
                            HStack {
                                Text(boundName)
                                    .foregroundStyle(.primary)
                                Spacer()
                                Button("解绑", role: .destructive) {
                                    controller.unbindDevice()
                                }
                                .font(.subheadline)
                            }
                            .listRowBackground(Color(.secondarySystemGroupedBackground))
                        }
                    }

                    Section("附近蓝牙设备") {
                        ForEach(controller.discoveredDevices) { device in
                            Button {
                                controller.selectDevice(device)
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: device.isPreferred ? "fanblades.fill" : "antenna.radiowaves.left.and.right")
                                        .font(.system(size: 20, weight: .medium))
                                        .foregroundStyle(device.isPreferred ? Color.blue : Color.secondary)
                                        .frame(width: 34, height: 34)
                                        .background(Color(.tertiarySystemFill))
                                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                                    Text(device.name)
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    Spacer()
                                    Text("\(device.rssi) dBm")
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                }
                                .padding(.vertical, 4)
                            }
                            .listRowBackground(Color(.secondarySystemGroupedBackground))
                        }
                    }
                }
                .listStyle(.insetGrouped)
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
    }
}
