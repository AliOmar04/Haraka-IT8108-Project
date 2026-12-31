import Foundation

/// The weather Home and Haraka AI use to warn about the heat (Features 2 and 3).
protocol WeatherService {
    /// The "feels like" temperature in °C now, or nil when it can't be loaded.
    func feelsLikeCelsius(at date: Date) async -> Double?
}

/// Live weather from Open-Meteo (open-meteo.com), which is free for non-commercial apps and needs
/// no key. It always asks for Bahrain, so the app doesn't need the member's location and sends
/// nothing about them.
final class OpenMeteoWeatherService: WeatherService {
    private let session: URLSession
    private var latest: (celsius: Double, loadedAt: Date)?

    /// The weather is asked for again after this long.
    static let maximumAge: TimeInterval = 30 * 60
    /// Home waits for the weather, so a slow connection gives up quickly.
    private static let timeout: TimeInterval = 3

    static let url = URL(string: "https://api.open-meteo.com/v1/forecast?latitude=26.23&longitude=50.58&current=apparent_temperature")!

    init(session: URLSession = .shared) {
        self.session = session
    }

    func feelsLikeCelsius(at date: Date) async -> Double? {
        if let latest, Self.isFresh(latest.loadedAt, at: date) { return latest.celsius }
        let request = URLRequest(url: Self.url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: Self.timeout)
        guard let (data, response) = try? await session.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let celsius = Self.feelsLike(from: data) else { return nil }
        latest = (celsius, date)
        return celsius
    }

    static func isFresh(_ loadedAt: Date, at date: Date) -> Bool {
        (0..<maximumAge).contains(date.timeIntervalSince(loadedAt))
    }

    /// Reads the temperature from the answer. Nil when it is missing or not a possible temperature.
    static func feelsLike(from data: Data) -> Double? {
        guard let celsius = try? JSONDecoder().decode(Answer.self, from: data).current.apparentTemperature,
              (-30...70).contains(celsius) else { return nil }
        return celsius
    }

    private struct Answer: Decodable {
        struct Current: Decodable {
            var apparentTemperature: Double

            enum CodingKeys: String, CodingKey {
                case apparentTemperature = "apparent_temperature"
            }
        }

        var current: Current
    }
}
