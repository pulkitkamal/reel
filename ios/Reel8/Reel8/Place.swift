import CoreLocation
import ImageIO

/// (7 Dec, quality of life) Where a photo was taken, only when "Location on photos" is on in the Lab.
/// Asks once, keeps the last place it heard, and writes nothing anywhere but the photo's own details.
final class Place: NSObject, CLLocationManagerDelegate {
    static let shared = Place()
    private let m = CLLocationManager()
    private(set) var last: CLLocation?
    override init() { super.init(); m.delegate = self; m.desiredAccuracy = kCLLocationAccuracyHundredMeters }
    var on: Bool { UserDefaults.standard.bool(forKey: "placeOn") }
    func start() {
        guard on else { return }
        if m.authorizationStatus == .notDetermined { m.requestWhenInUseAuthorization() }
        m.startUpdatingLocation()
    }
    func stop() { m.stopUpdatingLocation(); last = nil }
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) { last = locations.last }
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        if on, manager.authorizationStatus == .authorizedWhenInUse || manager.authorizationStatus == .authorizedAlways { manager.startUpdatingLocation() }
    }
    /// the photo's GPS details, when there is a place less than ten minutes old
    var gps: [CFString: Any]? {
        guard on, let l = last, -l.timestamp.timeIntervalSinceNow < 600 else { return nil }
        let c = l.coordinate
        return [kCGImagePropertyGPSLatitude: abs(c.latitude), kCGImagePropertyGPSLatitudeRef: c.latitude >= 0 ? "N" : "S",
                kCGImagePropertyGPSLongitude: abs(c.longitude), kCGImagePropertyGPSLongitudeRef: c.longitude >= 0 ? "E" : "W",
                kCGImagePropertyGPSAltitude: max(0, l.altitude)]
    }
}
