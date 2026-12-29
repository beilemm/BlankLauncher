import SwiftUI
import UIKit

/// Zalith-style account list: player model and Add Account on the left, accounts on the right.
struct AccountsScreen: View {
    @ObservedObject var model: LauncherModel
    @State private var list: [[String: String]] = []
    @State private var adding = false
    @State private var ely = false
    @State private var offline = false
    @State private var name = ""
    @State private var password = ""
    @State private var microsoftAnchor = UIView()
    private let tick = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()

    var body: some View {
        HStack(spacing: M3.Space.m) {
            VStack {
                SkinView(name: model.backend?.skinName() ?? "MHF_Steve")
                Button("Add Account") { withAnimation(M3.Motion.spatialFast) { adding = true } }.buttonStyle(M3ButtonStyle(height: 44))
            }.frame(width: 190)
            .transition(.move(edge: .leading).combined(with: .opacity))
            ScrollView {
                VStack(spacing: M3.Space.s) {
                    ForEach(list, id: \.self) { row($0) }
                    if list.isEmpty { Text("No accounts").padding(M3.Space.xl) }
                }.padding(M3.Space.m)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: M3.Shape.extraLarge).fill(M3.Color.card))
            .transition(.move(edge: .trailing).combined(with: .opacity))
        }
        .padding(M3.Space.m)
        .onAppear { reload() }
        .onReceive(tick) { _ in reload() }
        .overlay { if adding { addDialog } }
        .background(MicrosoftAnchor(view: microsoftAnchor))
        .alert("Sign in with Ely.by", isPresented: $ely) {
            TextField("Username or email", text: $name).textInputAutocapitalization(.never).autocorrectionDisabled()
            SecureField("Password", text: $password)
            Button("Sign in") { if !password.isEmpty { add() } }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Offline account", isPresented: $offline) {
            TextField("Username (3-16 characters)", text: $name).textInputAutocapitalization(.never).autocorrectionDisabled()
            Button("Add") { password = ""; add() }
            Button("Cancel", role: .cancel) {}
        }
    }

    private var addDialog: some View {
        ZStack {
            SwiftUI.Color.black.opacity(0.45).ignoresSafeArea().onTapGesture { close() }
            VStack(spacing: M3.Space.s) {
                HStack(spacing: M3.Space.s) {
                    card("Microsoft", "arrow.right.to.line") { model.backend?.showAccounts(microsoftAnchor) }
                    card("Add Auth (Ely.by)", "arrowtriangle.right.fill") { name = ""; password = ""; ely = true }
                }
                HStack(spacing: M3.Space.s) {
                    card("Offline", "arrow.right.to.line") { name = ""; password = ""; offline = true }
                    SwiftUI.Color.clear.frame(height: 44)
                }
                Button("Close") { close() }.buttonStyle(M3ButtonStyle(height: 36))
            }
            .padding(M3.Space.m).frame(width: 360)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(M3.Color.surfaceContainer))
            .transition(.scale(scale: 0.85).combined(with: .opacity))
        }
    }

    private func close() { withAnimation(M3.Motion.spatialFast) { adding = false } }

    private func card(_ title: String, _ icon: String, _ action: @escaping () -> Void) -> some View {
        Button { close(); action() } label: {
            HStack { Text(title).font(.system(size: 13)); Spacer(); Image(systemName: icon).font(.system(size: 12)) }
                .padding(.horizontal, M3.Space.m).frame(height: 44)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(M3.Color.card))
        }.buttonStyle(PressStyle())
    }

    private func add() {
        let ok = !password.isEmpty || name.range(of: "^[A-Za-z0-9_]{3,16}$", options: .regularExpression) != nil
        if ok { model.backend?.addAccount(name, password: password) }
    }

    private func reload() {
        let new = model.backend?.accounts() ?? []
        if new != list { withAnimation(M3.Motion.spatialDefault) { list = new } }
    }

    private func row(_ a: [String: String]) -> some View {
        let id = a["name"] ?? ""
        let kind = a["kind"] ?? ""
        return HStack(spacing: M3.Space.m) {
            Image(systemName: a["selected"] == "1" ? "largecircle.fill.circle" : "circle")
                .foregroundColor(M3.Color.primary)
            SkinHead(name: kind == "Ely.by" ? "ely:" + id : kind == "Offline" ? "MHF_Steve" : id)
                .frame(width: 34, height: 34)
            VStack(alignment: .leading) {
                Text(id).font(.system(size: 14))
                Text(kind).font(.system(size: 11)).foregroundColor(M3.Color.onSurfaceVariant)
            }
            Spacer()
            Menu {
                Button("Delete", role: .destructive) { model.backend?.removeAccount(id); reload() }
            } label: { Image(systemName: "ellipsis").frame(width: 40, height: 40) }
        }
        .padding(.horizontal, M3.Space.m).padding(.vertical, M3.Space.s)
        .background(RoundedRectangle(cornerRadius: M3.Shape.large).fill(M3.Color.surfaceContainer))
        .contentShape(Rectangle())
        .onTapGesture { model.backend?.useAccount(id) }
        .transition(.move(edge: .trailing).combined(with: .opacity))
    }
}

private struct MicrosoftAnchor: UIViewRepresentable {
    let view: UIView
    func makeUIView(context: Context) -> UIView { view }
    func updateUIView(_ uiView: UIView, context: Context) {}
}
