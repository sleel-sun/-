import Foundation
import CoreLocation

// MARK: - 天气模型

struct WeatherNow: Codable, Equatable {
    var temperature: Int
    var feelsLike: Int
    var humidity: Int
    var windSpeed: Double
    var code: Int
    var isDay: Bool
    var description: String
    var symbol: String
}

struct WeatherDay: Codable, Equatable, Identifiable {
    var date: String
    var max: Int
    var min: Int
    var precip: Int
    var code: Int
    var description: String
    var symbol: String

    var id: String { date }
    var weekday: String { DateUtils.weekdayShort(date) }
}

struct WeatherForecast: Codable, Equatable {
    var placeKey: String
    var placeName: String
    var latitude: Double
    var longitude: Double
    var fetchedAt: Int64
    var current: WeatherNow
    var days: [WeatherDay]
}

struct WeatherFailure: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

// MARK: - 天气代码表（照抄 src/weather.js 的 CODE_TABLE）

enum WeatherCode {
    struct Info {
        let text: String
        let symbol: String
    }

    private static let table: [Int: (String, String)] = [
        0: ("晴", "sun.max.fill"),
        1: ("大部晴朗", "cloud.sun.fill"),
        2: ("多云", "cloud.sun.fill"),
        3: ("阴", "cloud.fill"),
        45: ("雾", "cloud.fog.fill"),
        48: ("冻雾", "cloud.fog.fill"),
        51: ("小毛毛雨", "cloud.drizzle.fill"),
        53: ("毛毛雨", "cloud.drizzle.fill"),
        55: ("大毛毛雨", "cloud.drizzle.fill"),
        56: ("冻毛毛雨", "cloud.sleet.fill"),
        57: ("强冻毛毛雨", "cloud.sleet.fill"),
        61: ("小雨", "cloud.rain.fill"),
        63: ("中雨", "cloud.rain.fill"),
        65: ("大雨", "cloud.rain.fill"),
        66: ("冻雨", "cloud.sleet.fill"),
        67: ("强冻雨", "cloud.sleet.fill"),
        71: ("小雪", "cloud.snow.fill"),
        73: ("中雪", "cloud.snow.fill"),
        75: ("大雪", "cloud.snow.fill"),
        77: ("米雪", "cloud.snow.fill"),
        80: ("小阵雨", "cloud.rain.fill"),
        81: ("阵雨", "cloud.rain.fill"),
        82: ("强阵雨", "cloud.rain.fill"),
        85: ("小阵雪", "cloud.snow.fill"),
        86: ("强阵雪", "cloud.snow.fill"),
        95: ("雷阵雨", "cloud.bolt.rain.fill"),
        96: ("雷阵雨伴冰雹", "cloud.bolt.rain.fill"),
        99: ("强雷阵雨伴冰雹", "cloud.bolt.rain.fill"),
    ]

    static func describe(_ code: Int, isDay: Bool) -> Info {
        let item = table[code] ?? ("天气", "cloud.fill")
        var symbol = item.1
        if !isDay {
            switch symbol {
            case "sun.max.fill":
                symbol = "moon.stars.fill"
            case "cloud.sun.fill":
                symbol = "cloud.moon.fill"
            default:
                break
            }
        }
        return Info(text: item.0, symbol: symbol)
    }
}

// MARK: - 天气服务（Open-Meteo，无密钥）

final class WeatherService {
    static let cacheTTL: Int64 = 30 * 60 * 1000

    private let urlSession: URLSession
    private let cacheURL: URL

    init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 9
        config.timeoutIntervalForResource = 15
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        self.urlSession = URLSession(configuration: config)
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let dir = base.appendingPathComponent("Shiji", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        self.cacheURL = dir.appendingPathComponent("weather-cache.json")
    }

    static func placeKey(_ place: Place) -> String {
        String(format: "%.4f,%.4f", place.latitude, place.longitude)
    }

    /// 同一城市判定：经纬度相差不到 0.01 度（约 1 公里），容忍定位抖动。
    static func samePlace(latitude: Double, longitude: Double, _ place: Place) -> Bool {
        abs(latitude - place.latitude) < 0.01 && abs(longitude - place.longitude) < 0.01
    }

    static func samePlace(_ a: Place, _ b: Place) -> Bool {
        samePlace(latitude: a.latitude, longitude: a.longitude, b)
    }

    /// 「北京市」→「北京」；只去掉末尾的「市」，其余保持原样。
    static func cleanCityName(_ raw: String) -> String {
        var name = raw.trimmed
        if name.count > 2, name.hasSuffix("市") { name.removeLast() }
        return String(name.prefix(40))
    }

    /// 设备坐标 → 城市名；逆地理编码失败返回 nil，调用方保留「当前位置」兜底。
    static func cityName(for location: CLLocation) async -> String? {
        let placemarks = try? await CLGeocoder().reverseGeocodeLocation(
            location,
            preferredLocale: Locale(identifier: "zh_CN")
        )
        guard let placemark = placemarks?.first else { return nil }
        let raw = placemark.locality
            ?? placemark.administrativeArea
            ?? placemark.subAdministrativeArea
            ?? ""
        let name = cleanCityName(raw)
        return name.isEmpty ? nil : name
    }

    /// 设备定位保存的天气地点名称；恢复默认 Beijing 时按名区分「用户自己选的城市」。
    static let currentPlaceName = "当前位置"

    static func defaultPlace() -> Place {
        ShijiConst.defaultWeatherPlace
    }

    // MARK: 缓存

    func loadCache() -> WeatherForecast? {
        guard let data = try? Data(contentsOf: cacheURL) else { return nil }
        return try? JSONDecoder().decode(WeatherForecast.self, from: data)
    }

    func saveCache(_ forecast: WeatherForecast) {
        guard let data = try? JSONEncoder().encode(forecast) else { return }
        try? data.write(to: cacheURL, options: .atomic)
    }

    // MARK: 地理编码

    func geocode(city: String) async throws -> Place {
        let name = city.trimmed
        guard !name.isEmpty else { throw WeatherFailure("请输入城市名称。") }
        guard name.count <= 40 else { throw WeatherFailure("城市名称过长，请精简后再试。") }
        var comps = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")
        comps?.queryItems = [
            URLQueryItem(name: "name", value: name),
            URLQueryItem(name: "count", value: "1"),
            URLQueryItem(name: "language", value: "zh"),
            URLQueryItem(name: "format", value: "json"),
        ]
        guard let url = comps?.url else { throw WeatherFailure("城市查询地址无效。") }
        let data = try await request(url: url)
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let results = obj["results"] as? [[String: Any]],
              let first = results.first,
              let lat = (first["latitude"] as? NSNumber)?.doubleValue,
              let lon = (first["longitude"] as? NSNumber)?.doubleValue else {
            throw WeatherFailure("没有找到城市「\(name)」，换个更常见的名字试试。")
        }
        let display = (first["name"] as? String)?.trimmed ?? name
        let id = String(format: "geo-%.4f-%.4f", lat, lon)
        return Place(id: id, name: display.isEmpty ? name : display, latitude: lat, longitude: lon)
    }

    // MARK: 实时 + 5 天

    func fetch(place: Place) async throws -> WeatherForecast {
        guard place.latitude.isFinite, place.longitude.isFinite,
              place.latitude >= -90, place.latitude <= 90,
              place.longitude >= -180, place.longitude <= 180 else {
            throw WeatherFailure("天气位置无效，请在设置里重新选择城市。")
        }
        var comps = URLComponents(string: "https://api.open-meteo.com/v1/forecast")
        comps?.queryItems = [
            URLQueryItem(name: "latitude", value: String(format: "%.4f", place.latitude)),
            URLQueryItem(name: "longitude", value: String(format: "%.4f", place.longitude)),
            URLQueryItem(name: "current", value: "temperature_2m,relative_humidity_2m,apparent_temperature,is_day,weather_code,wind_speed_10m"),
            URLQueryItem(name: "daily", value: "weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max"),
            URLQueryItem(name: "timezone", value: "auto"),
            URLQueryItem(name: "forecast_days", value: "5"),
        ]
        guard let url = comps?.url else { throw WeatherFailure("天气请求地址无效。") }
        let data = try await request(url: url)
        guard let response = try? JSONDecoder().decode(OpenMeteoResponse.self, from: data) else {
            throw WeatherFailure("天气数据格式不正确。")
        }
        guard let current = response.current,
              let temp = current.temperature_2m,
              let code = current.weather_code else {
            throw WeatherFailure("天气数据缺少当前天气。")
        }
        guard let daily = response.daily,
              let times = daily.time, !times.isEmpty,
              let codes = daily.weather_code,
              let maxs = daily.temperature_2m_max,
              let mins = daily.temperature_2m_min else {
            throw WeatherFailure("天气数据缺少每日预报。")
        }
        let precips = daily.precipitation_probability_max ?? []
        var days: [WeatherDay] = []
        for i in 0..<min(5, times.count) {
            guard i < codes.count, i < maxs.count, i < mins.count else { break }
            let dayCode = codes[i] ?? 0
            let info = WeatherCode.describe(dayCode, isDay: true)
            let precip = i < precips.count ? (precips[i] ?? 0) : 0
            days.append(WeatherDay(
                date: times[i],
                max: Int(maxs[i].rounded()),
                min: Int(mins[i].rounded()),
                precip: Int(precip.rounded()),
                code: dayCode,
                description: info.text,
                symbol: info.symbol
            ))
        }
        guard !days.isEmpty else { throw WeatherFailure("天气数据缺少每日预报。") }

        let isDay = (current.is_day ?? 1) != 0
        let nowInfo = WeatherCode.describe(code, isDay: isDay)
        let feels = current.apparent_temperature ?? temp
        let humidity = current.relative_humidity_2m ?? 0
        let wind = current.wind_speed_10m ?? 0
        let now = WeatherNow(
            temperature: Int(temp.rounded()),
            feelsLike: Int(feels.rounded()),
            humidity: Int(humidity.rounded()),
            windSpeed: wind,
            code: code,
            isDay: isDay,
            description: nowInfo.text,
            symbol: nowInfo.symbol
        )
        return WeatherForecast(
            placeKey: Self.placeKey(place),
            placeName: place.name,
            latitude: place.latitude,
            longitude: place.longitude,
            fetchedAt: DateUtils.nowMs(),
            current: now,
            days: days
        )
    }

    // MARK: 网络

    private func request(url: URL) async throws -> Data {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 9
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        do {
            let (data, response) = try await urlSession.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard (200..<300).contains(status) else {
                throw WeatherFailure("天气服务返回错误（\(status)），请稍后再试。")
            }
            return data
        } catch let error as WeatherFailure {
            throw error
        } catch let error as URLError {
            if error.code == .timedOut { throw WeatherFailure("天气请求超时，请稍后再试。") }
            throw WeatherFailure("无法连接天气服务，请检查网络。")
        } catch {
            throw WeatherFailure("无法连接天气服务，请检查网络。")
        }
    }
}

private struct OpenMeteoResponse: Decodable {
    var current: Current?
    var daily: Daily?

    struct Current: Decodable {
        var temperature_2m: Double?
        var relative_humidity_2m: Double?
        var apparent_temperature: Double?
        var is_day: Int?
        var weather_code: Int?
        var wind_speed_10m: Double?

        enum CodingKeys: String, CodingKey {
            case temperature_2m, relative_humidity_2m, apparent_temperature, is_day, weather_code, wind_speed_10m
        }
    }

    struct Daily: Decodable {
        var time: [String]?
        var weather_code: [Int?]?
        var temperature_2m_max: [Double]?
        var temperature_2m_min: [Double]?
        var precipitation_probability_max: [Double?]?

        enum CodingKeys: String, CodingKey {
            case time, weather_code, temperature_2m_max, temperature_2m_min, precipitation_probability_max
        }
    }

    enum CodingKeys: String, CodingKey { case current, daily }
}
