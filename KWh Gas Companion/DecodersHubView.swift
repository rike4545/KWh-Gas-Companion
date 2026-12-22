//
//  DecodersHubView.swift
//  KWh Gas Companion
//
//

// DecodersHubView.swift
import SwiftUI

struct DecodersHubView: View {
    var body: some View {
        List {
            Section {
                NavigationLink {
                    TeslaVINDecoderView()
                } label: {
                    Label("Tesla VIN Decoder", systemImage: "car.fill")
                }

                NavigationLink {
                    RivianVINDecoderView()
                } label: {
                    Label("Rivian VIN Decoder", systemImage: "leaf.fill")
                }
            } header: {
                Text("VIN Tools")
            }

            Section {
                NavigationLink {
                    RivianOrderTrackerView()
                } label: {
                    Label("Rivian Order Tracker", systemImage: "shippingbox")
                }

                NavigationLink {
                    RivianTireLogView()
                } label: {
                    Label("Tire Efficiency Log", systemImage: "circle.circle")
                }
            } header: {
                Text("Rivian Owner Tools")
            } footer: {
                Text("Entered by hand and stored on this device. No Rivian account needed.")
            }

            Section {
                NavigationLink {
                    TeslaServiceAlertScannerView()
                } label: {
                    Label("Tesla Service Alerts", systemImage: "exclamationmark.bubble")
                }
            } header: {
                Text("Error Plan English DeCoder")
            } footer: {
                Text("Photo scan Tesla alert screenshots, then translate common firmware codes into severity, impact, and owner action.")
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.automatic)
        .navigationTitle("Decoders")
    }
}

#Preview {
    NavigationStack { DecodersHubView() }
}
