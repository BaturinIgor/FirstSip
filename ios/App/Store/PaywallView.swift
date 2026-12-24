import StoreKit
import SwiftUI

/// Opens only when the user taps a Plus feature or the Plus row in Plan. Never at launch or in onboarding.
struct PaywallView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var store = PlusStore.shared
    @State private var plan: Plus.Plan = .yearly
    @State private var busy = false

    private var selected: Product? { store.product(for: plan) }

    private var trial: Bool {
        plan == .yearly && store.trialEligible && selected?.subscription?.introductoryOffer?.paymentMode == .freeTrial
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Morgentakt Plus").headline()
                    Text("Reminders, timers, widgets, doses, blood tests and your backup stay free. Plus adds the long view:")
                        .foregroundStyle(Palette.soft)
                    VStack(alignment: .leading, spacing: 16) {
                        benefit("chart.xyaxis.line", Text("Everything on one timeline"),
                                Text("Your notes on how you felt, your dose and your blood tests since the first day, one above the other."))
                        benefit("doc.richtext", Text("Report with charts"),
                                Text("A clear PDF for the appointment: dose changes, lab values with the lab's own range, your notes."))
                        benefit("calendar", Text("Week at a glance"),
                                Text("How the last seven days went, as plain counts."))
                    }
                    .panel()

                    if store.products.isEmpty {
                        if store.loadFailed {
                            Text("The plans could not be loaded. Check your connection and try again.").font(.footnote).foregroundStyle(Palette.soft)
                            Button("Try again") { Task { await store.load() } }.buttonStyle(QuietButton())
                        } else {
                            ProgressView().frame(maxWidth: .infinity, minHeight: 44)
                        }
                    } else {
                        ForEach(Plus.Plan.allCases, id: \.self) { p in
                            if let product = store.product(for: p) { row(product, p) }
                        }
                    }

                    if trial, let p = selected {
                        Note(symbol: "calendar.badge.clock") {
                            Text("Today: 14 days free.")
                            Text("From day 15: \(p.displayPrice) a year, unless you cancel before.")
                            Text("You can cancel any time in the App Store settings.")
                        }
                    }

                    Button {
                        guard let p = selected else { return }
                        busy = true
                        Task {
                            if await store.buy(p) { dismiss() }
                            busy = false
                        }
                    } label: {
                        buyLabel
                    }
                    .buttonStyle(PrimaryButton())
                    .disabled(selected == nil || busy)
                    .accessibilityIdentifier("buy")

                    Group {
                        if plan == .lifetime {
                            Text("One payment. Nothing renews.")
                        } else {
                            Text("The subscription renews automatically until you cancel it. Cancel at least 24 hours before the period ends, in the App Store settings.")
                        }
                    }
                    .font(.footnote).foregroundStyle(Palette.soft)

                    VStack(alignment: .leading, spacing: 0) {
                        Button("Restore purchases") {
                            Task {
                                await store.restore()
                                if store.isPlus { dismiss() }
                            }
                        }
                        Link("Terms of Use", destination: Links.terms).frame(minHeight: 44)
                        Link("Privacy Policy", destination: Links.privacy).frame(minHeight: 44)
                    }
                    .buttonStyle(QuietButton())
                    .font(.subheadline.weight(.semibold))
                }
                .padding(16)
            }
            .background(Palette.page)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
            }
            .task { await store.load() }
        }
    }

    @ViewBuilder private var buyLabel: some View {
        if busy {
            ProgressView()
        } else if trial {
            Text("Start 14 days free")
        } else if plan == .lifetime {
            Text("Buy once")
        } else {
            Text("Subscribe")
        }
    }

    private func benefit(_ symbol: String, _ title: Text, _ text: Text) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: symbol).font(.headline).foregroundStyle(Palette.action).frame(width: 28).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                title.font(.headline).foregroundStyle(Palette.text)
                text.font(.subheadline).foregroundStyle(Palette.soft)
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func planTitle(_ p: Plus.Plan) -> some View {
        switch p {
        case .yearly: Text("One year")
        case .monthly: Text("One month")
        case .lifetime: Text("One-time purchase")
        }
    }

    @ViewBuilder
    private func planPrice(_ p: Plus.Plan, _ price: String) -> some View {
        switch p {
        case .yearly: Text("\(price) a year")
        case .monthly: Text("\(price) a month")
        case .lifetime: Text("\(price) once, no subscription")
        }
    }

    private func row(_ product: Product, _ p: Plus.Plan) -> some View {
        let on = plan == p
        return Button { plan = p } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    planTitle(p).font(.headline).foregroundStyle(Palette.text)
                    planPrice(p, product.displayPrice).font(.subheadline).foregroundStyle(Palette.text)
                    if p == .yearly, store.trialEligible, product.subscription?.introductoryOffer?.paymentMode == .freeTrial {
                        Text("First 14 days free").font(.footnote.weight(.semibold)).foregroundStyle(Palette.onNote)
                    }
                }
                Spacer()
                Image(systemName: on ? "largecircle.fill.circle" : "circle").font(.title2)
                    .foregroundStyle(on ? Palette.action : Palette.outline).accessibilityHidden(true)
            }
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(on ? Palette.action : Palette.outline.opacity(0.4), lineWidth: on ? 2 : 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Wraps a Plus feature: shows it, or opens the paywall on tap.
struct PlusGate<Label: View, Destination: View>: View {
    @State private var plus = PlusStore.shared
    @State private var paywall = false
    @ViewBuilder var destination: Destination
    @ViewBuilder var label: Label

    var body: some View {
        if plus.isPlus {
            NavigationLink { destination } label: { label }
        } else {
            Button { paywall = true } label: {
                HStack {
                    label
                    Spacer()
                    Text("Plus").font(.footnote.weight(.semibold)).foregroundStyle(Palette.onNote)
                        .padding(.horizontal, 8).padding(.vertical, 4).background(Palette.note, in: Capsule())
                }
            }
            .sheet(isPresented: $paywall) { PaywallView() }
        }
    }
}
