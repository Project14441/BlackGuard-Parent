import SwiftUI
import MapKit
import Combine

struct RootView: View {
    @EnvironmentObject private var session: SessionStore
    @StateObject private var location = LocationStore()
    @State private var region = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 39.5, longitude: -98.35),
        span: MKCoordinateSpan(latitudeDelta: 35, longitudeDelta: 35)
    )

    private var isChild: Bool { session.role == "child" }

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        header
                        pairingCard
                        mapCard
                        sharingCard
                        if let message = session.statusMessage {
                            Text(message).font(.footnote).foregroundStyle(.orange)
                        }
                        Text("Геолокация передаётся только после разрешения участника. На заблокированном экране обновления могут продолжаться, но iOS не гарантирует непрерывную частоту.").font(.caption).foregroundStyle(.gray)
                    }
                    .padding()
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .task {
                location.onLocation = { newLocation in
                    Task { await session.publish(newLocation) }
                }
                await session.signInIfNeeded()
                await session.refresh()
            }
            .onReceive(Timer.publish(every: 20, on: .main, in: .common).autoconnect()) { _ in
                Task { await session.refresh() }
            }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "location.circle.fill").font(.system(size: 30))
            VStack(alignment: .leading, spacing: 2) {
                Text("BLACKGUARD").font(.headline.bold()).tracking(1.5)
                Text(isChild ? "CHILD DEVICE" : "PARENT CONTROL").font(.caption2).foregroundStyle(.gray)
            }
            Spacer()
            Circle().fill(session.familyConnected ? .green : .gray).frame(width: 9, height: 9)
        }
        .foregroundStyle(.white)
    }

    private var pairingCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionLabel("СЕМЕЙНОЕ ПОДКЛЮЧЕНИЕ")
            if session.familyConnected {
                Label("Устройство подключено", systemImage: "checkmark.shield.fill")
                    .foregroundStyle(.green).font(.headline)
            } else if isChild {
                TextField("Код приглашения", text: $session.codeInput)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .padding(13)
                    .background(Color.white.opacity(0.07))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                Button("Подключиться") { Task { await session.joinPair() } }
                    .buttonStyle(PrimaryButton())
            } else {
                Button("Создать приглашение") { Task { await session.createInvite() } }
                    .buttonStyle(PrimaryButton())
                if let code = session.inviteCode {
                    Text("Код для второго участника").font(.caption).foregroundStyle(.gray)
                    Text(code).font(.system(size: 28, weight: .bold, design: .rounded)).tracking(4).textSelection(.enabled)
                }
            }
        }
        .panel()
    }

    private var mapCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionLabel("СЕМЕЙНАЯ КАРТА")
            Map {
                if let own = location.latestLocation {
                    Annotation("Это устройство", coordinate: own.coordinate) {
                        mapPin(symbol: "location.fill", color: .blue)
                    }
                }
                if let other = session.otherLocation {
                    Annotation("Участник семьи", coordinate: other) {
                        mapPin(symbol: "person.fill", color: .white)
                    }
                }
            }
            .mapStyle(.standard(elevation: .flat))
            .frame(height: 280)
            .clipShape(RoundedRectangle(cornerRadius: 15))
            if let updated = session.otherUpdatedAt {
                Text("Последнее обновление другого устройства: \(updated.formatted(date: .abbreviated, time: .shortened))")
                    .font(.caption).foregroundStyle(.gray)
            } else {
                Text("Местоположение второго устройства пока не получено.")
                    .font(.caption).foregroundStyle(.gray)
            }
        }
        .panel()
    }

    private var sharingCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionLabel("ПЕРЕДАЧА ГЕОЛОКАЦИИ")
            Text(location.explanation).font(.footnote).foregroundStyle(.gray)
            if location.authorization == .notDetermined {
                Button("Запросить разрешение") { location.requestPermission() }
                    .buttonStyle(PrimaryButton())
            } else if location.sharingEnabled {
                Button("Остановить передачу") { location.disableSharing() }
                    .buttonStyle(SecondaryButton())
            } else {
                Button("Включить передачу") { location.enableSharing() }
                    .buttonStyle(PrimaryButton())
            }
            if let current = location.latestLocation {
                Text("Точность последней координаты: ±\(Int(current.horizontalAccuracy)) м")
                    .font(.caption).foregroundStyle(.gray)
            }
        }
        .panel()
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text).font(.caption2.bold()).tracking(1.2).foregroundStyle(.gray)
    }

    private func mapPin(symbol: String, color: Color) -> some View {
        Image(systemName: symbol).font(.headline).foregroundStyle(.black)
            .padding(10).background(color).clipShape(Circle())
    }
}

struct Panel: ViewModifier {
    func body(content: Content) -> some View {
        content.padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(white: 0.085))
            .clipShape(RoundedRectangle(cornerRadius: 18))
    }
}
extension View {
    func panel() -> some View { modifier(Panel()) }
}
struct PrimaryButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.headline).foregroundStyle(.black)
            .frame(maxWidth: .infinity).padding(.vertical, 14)
            .background(Color.white.opacity(configuration.isPressed ? 0.75 : 1))
            .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}
struct SecondaryButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.headline).foregroundStyle(.white)
            .frame(maxWidth: .infinity).padding(.vertical, 14)
            .background(Color.white.opacity(configuration.isPressed ? 0.2 : 0.1))
            .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}
