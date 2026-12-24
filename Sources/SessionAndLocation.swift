import Foundation
import CoreLocation
import Combine
import FirebaseAuth
import FirebaseFunctions
import MapKit

@MainActor
final class SessionStore: ObservableObject {
    @Published var userID: String?
    @Published var familyConnected = false
    @Published var inviteCode: String?
    @Published var codeInput = ""
    @Published var otherLocation: CLLocationCoordinate2D?
    @Published var otherUpdatedAt: Date?
    @Published var statusMessage: String?
    @Published var isSharing = false

    private let functions = Functions.functions()

    var role: String {
        Bundle.main.object(forInfoDictionaryKey: "BG_ROLE") as? String ?? "unknown"
    }

    func signInIfNeeded() async {
        if let current = Auth.auth().currentUser {
            userID = current.uid
            return
        }
        do {
            let result = try await Auth.auth().signInAnonymously()
            userID = result.user.uid
        } catch {
            statusMessage = "Не удалось войти: \(error.localizedDescription)"
        }
    }

    func createInvite() async {
        do {
            let result = try await functions.httpsCallable("createPair").call()
            guard let data = result.data as? [String: Any],
                  let code = data["code"] as? String else {
                statusMessage = "Сервер вернул неверный ответ."
                return
            }
            inviteCode = code
            statusMessage = "Передайте код второму участнику. Он действует ограниченное время."
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    func joinPair() async {
        let code = codeInput.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !code.isEmpty else {
            statusMessage = "Введите код приглашения."
            return
        }
        do {
            _ = try await functions.httpsCallable("joinPair").call(["code": code])
            familyConnected = true
            statusMessage = "Семейная пара подключена."
            await refresh()
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    func refresh() async {
        do {
            let result = try await functions.httpsCallable("getPairState").call()
            guard let data = result.data as? [String: Any] else { return }
            familyConnected = data["connected"] as? Bool ?? false
            if let lat = data["latitude"] as? CLLocationDegrees,
               let lon = data["longitude"] as? CLLocationDegrees {
                otherLocation = CLLocationCoordinate2D(latitude: lat, longitude: lon)
            }
            if let seconds = data["updatedAt"] as? Double {
                otherUpdatedAt = Date(timeIntervalSince1970: seconds)
            }
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    func publish(_ location: CLLocation) async {
        guard familyConnected else { return }
        do {
            _ = try await functions.httpsCallable("updateLocation").call([
                "latitude": location.coordinate.latitude,
                "longitude": location.coordinate.longitude,
                "accuracy": location.horizontalAccuracy,
                "capturedAt": location.timestamp.timeIntervalSince1970
            ])
        } catch {
            statusMessage = "Не удалось отправить координаты: \(error.localizedDescription)"
        }
    }
}

@MainActor
final class LocationStore: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var latestLocation: CLLocation?
    @Published var authorization = CLLocationManager.authorizationStatus()
    @Published var sharingEnabled = false
    @Published var explanation = "Передача местоположения выключена."

    private let manager = CLLocationManager()
    var onLocation: ((CLLocation) -> Void)?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        manager.distanceFilter = 50
        manager.pausesLocationUpdatesAutomatically = true
    }

    func requestPermission() {
        manager.requestWhenInUseAuthorization()
        explanation = "Сначала разрешите доступ при использовании. Для фоновой передачи отдельно выберите постоянный доступ в настройках iPhone."
    }

    func enableSharing() {
        guard CLLocationManager.locationServicesEnabled() else {
            explanation = "Службы геолокации выключены в настройках iPhone."
            return
        }
        switch manager.authorizationStatus {
        case .authorizedAlways:
            startUpdates()
        case .authorizedWhenInUse:
            explanation = "Для фоновой передачи откройте Настройки → BlackGuard → Геопозиция → Всегда. Запуск фонового режима зависит от iOS."
            manager.requestAlwaysAuthorization()
        case .notDetermined:
            requestPermission()
        case .denied, .restricted:
            explanation = "Разрешите геолокацию в Настройках iPhone."
        @unknown default:
            explanation = "Неизвестный статус разрешения."
        }
    }

    func disableSharing() {
        sharingEnabled = false
        manager.stopUpdatingLocation()
        explanation = "Передача местоположения остановлена."
    }

    private func startUpdates() {
        sharingEnabled = true
        manager.allowsBackgroundLocationUpdates = true
        manager.showsBackgroundLocationIndicator = true
        manager.startUpdatingLocation()
        explanation = "Передача включена. iOS может менять частоту обновлений."
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        authorization = manager.authorizationStatus
        if sharingEnabled && manager.authorizationStatus == .authorizedAlways {
            startUpdates()
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard sharingEnabled, let location = locations.last,
              location.horizontalAccuracy >= 0 else { return }
        latestLocation = location
        onLocation?(location)
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        explanation = "Ошибка геолокации: \(error.localizedDescription)"
    }
}
