import CoreLocation
import Foundation
import UIKit

// MARK: - 地图导航

/// 可选的地图 App（项目位置「选择导航」用）。
enum MapProvider: String, CaseIterable, Identifiable {
    case apple
    case amap
    case baidu
    case tencent
    case google

    var id: String { rawValue }

    var title: String {
        switch self {
        case .apple: return "Apple 地图"
        case .amap: return "高德地图"
        case .baidu: return "百度地图"
        case .tencent: return "腾讯地图"
        case .google: return "Google 地图"
        }
    }
}

/// 项目定位失败原因。
enum ProjectGeoFailure: Error, Equatable {
    /// 权限被拒 / 受限。
    case denied
    /// 超时内没拿到实时位置。
    case timeout
    /// 其他定位失败。
    case failed
}

/// 项目定位与导航的纯函数工具（坐标校验、展示文案、导航 URL、地址拼接），便于单测复用。
enum ProjectGeo {
    /// 位置名称为空时的导航目的地名称。
    static let defaultDestinationName = "项目位置"

    // MARK: 坐标与展示

    static func validCoordinate(latitude: Double, longitude: Double) -> Bool {
        latitude.isFinite && longitude.isFinite
            && latitude >= -90 && latitude <= 90
            && longitude >= -180 && longitude <= 180
    }

    /// 6 位小数坐标文本：`39.904200, 116.407400`。
    static func coordinateText(latitude: Double, longitude: Double) -> String {
        String(format: "%.6f, %.6f", latitude, longitude)
    }

    /// 记录时间（MM-dd HH:mm，本地时区）；capturedAt ≤ 0 时返回空串。
    static func timeText(capturedAt: Int64) -> String {
        guard capturedAt > 0 else { return "" }
        let full = DateUtils.dateTimeLabel(capturedAt) // yyyy-MM-dd HH:mm
        return full.count > 5 ? String(full.dropFirst(5)) : full
    }

    /// 导航目的地名称：优先用户填写的位置名称，空则回退「项目位置」。
    static func destinationName(for location: ProjectLocation) -> String {
        let name = location.address.trimmed
        return name.isEmpty ? defaultDestinationName : name
    }

    // MARK: 导航 URL（WGS84）

    /// 查询参数值编码：`urlQueryAllowed` 不转义 `| & + = #`，这里补上，保证百度 `|` 变 `%7C`。
    static func encodeQueryValue(_ value: String) -> String {
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "|&+=#")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }

    /// 地图导航 URL；坐标非法时返回 nil。
    static func navigationURL(provider: MapProvider, location: ProjectLocation) -> URL? {
        guard validCoordinate(latitude: location.latitude, longitude: location.longitude) else { return nil }
        let lat = String(format: "%.6f", location.latitude)
        let lng = String(format: "%.6f", location.longitude)
        let coord = "\(lat),\(lng)"
        let name = encodeQueryValue(destinationName(for: location))
        let raw: String
        switch provider {
        case .apple:
            raw = "https://maps.apple.com/?daddr=\(coord)&dirflg=d"
        case .amap:
            raw = "https://uri.amap.com/navigation?to=\(lng),\(lat),\(name)&mode=car&policy=1&coordinate=wgs84&callnative=1&src=shiji"
        case .baidu:
            raw = "https://api.map.baidu.com/direction?destination=latlng:\(coord)%7Cname:\(name)&mode=driving&coord_type=wgs84&output=html&src=webapp.shiji"
        case .tencent:
            raw = "https://apis.map.qq.com/uri/v1/routeplan?type=drive&to=\(name)&tocoord=\(coord)&coord_type=1&policy=0&referer=shiji"
        case .google:
            raw = "https://www.google.com/maps/dir/?api=1&destination=\(coord)&travelmode=driving"
        }
        return URL(string: raw)
    }

    /// 用系统打开导航 App / 网页；构造或打开失败时静默返回。
    @MainActor
    static func openNavigation(provider: MapProvider, location: ProjectLocation) {
        guard let url = navigationURL(provider: provider, location: location) else { return }
        UIApplication.shared.open(url)
    }

    // MARK: 逆地理编码

    /// 从 CLPlacemark 拼出简洁地址：优先 name，否则 locality / subLocality / thoroughfare（去重）。
    static func addressText(from placemark: CLPlacemark?) -> String {
        guard let placemark = placemark else { return "" }
        let name = (placemark.name ?? "").trimmed
        if !name.isEmpty { return name.truncated(120) }
        var parts: [String] = []
        for raw in [placemark.locality, placemark.subLocality, placemark.thoroughfare] {
            let text = (raw ?? "").trimmed
            if !text.isEmpty, !parts.contains(text) { parts.append(text) }
        }
        return parts.joined(separator: " ").trimmed.truncated(120)
    }

    // MARK: 文案

    enum Message {
        static let permissionDenied = "定位权限未开启，请在系统设置里允许时迹使用位置"
        static let timeout = "定位超时，请稍后重试"
        static let failed = "暂时无法获取位置，请检查系统定位服务"

        static func text(for failure: ProjectGeoFailure) -> String {
            switch failure {
            case .denied: return permissionDenied
            case .timeout: return timeout
            case .failed: return failed
            }
        }
    }
}

// MARK: - 取一次实时位置

/// 项目详情「获取当前位置」用的高精度单次定位。
/// 与天气栏的 `LocationProvider` 相互独立：这里要求最高精度、15 秒超时、丢弃缓存位置，并区分拒绝 / 超时 / 失败。
@MainActor
final class ProjectLocationProvider: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var continuation: CheckedContinuation<Result<CLLocation, ProjectGeoFailure>, Never>?
    private var timeoutTask: Task<Void, Never>?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = kCLDistanceFilterNone
        manager.activityType = .otherNavigation
    }

    /// 请求一次实时位置；尚未决定权限时会触发系统弹窗。拒绝 / 超时 / 失败分别返回对应错误。
    func requestOnce(timeout: TimeInterval = 15) async -> Result<CLLocation, ProjectGeoFailure> {
        guard continuation == nil else { return .failure(.failed) }
        let status = manager.authorizationStatus
        if status == .denied || status == .restricted { return .failure(.denied) }
        return await withCheckedContinuation { (cont: CheckedContinuation<Result<CLLocation, ProjectGeoFailure>, Never>) in
            continuation = cont
            timeoutTask = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                guard !Task.isCancelled, let self = self else { return }
                let current = self.manager.authorizationStatus
                if current == .denied || current == .restricted {
                    self.finish(.failure(.denied))
                } else {
                    self.finish(.failure(.timeout))
                }
            }
            if status == .notDetermined {
                manager.requestWhenInUseAuthorization()
            } else {
                manager.requestLocation()
            }
        }
    }

    private func finish(_ result: Result<CLLocation, ProjectGeoFailure>) {
        timeoutTask?.cancel()
        timeoutTask = nil
        continuation?.resume(returning: result)
        continuation = nil
    }

    // MARK: CLLocationManagerDelegate

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard continuation != nil else { return }
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways:
            manager.requestLocation()
        case .denied, .restricted:
            finish(.failure(.denied))
        default:
            break // notDetermined：等用户对弹窗作出选择
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let now = Date()
        // 不使用缓存位置：只接受 10 秒内的时间戳；过旧的定位继续等待，直到超时。
        guard let fresh = locations.last(where: { abs(now.timeIntervalSince($0.timestamp)) <= 10 }) else { return }
        finish(.success(fresh))
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        if let clError = error as? CLError, clError.code == .denied {
            finish(.failure(.denied))
        } else {
            finish(.failure(.failed))
        }
    }
}

// MARK: - 逆地理编码

/// 把坐标换成可读地址；失败 / 超时 / 空结果都只返回空串，不影响已经拿到的定位结果。
@MainActor
final class ProjectReverseGeocoder: NSObject {
    private let geocoder = CLGeocoder()
    private var continuation: CheckedContinuation<String, Never>?
    private var timeoutTask: Task<Void, Never>?
    private var requestId = 0

    func address(for location: CLLocation, timeout: TimeInterval = 8) async -> String {
        guard continuation == nil else { return "" }
        requestId += 1
        let id = requestId
        return await withCheckedContinuation { (cont: CheckedContinuation<String, Never>) in
            continuation = cont
            timeoutTask = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                guard !Task.isCancelled, let self = self, self.requestId == id else { return }
                self.finish("")
            }
            geocoder.reverseGeocodeLocation(location) { [weak self] placemarks, _ in
                let text = ProjectGeo.addressText(from: placemarks?.first)
                Task { @MainActor in
                    guard let self = self, self.requestId == id else { return }
                    self.finish(text)
                }
            }
        }
    }

    private func finish(_ text: String) {
        timeoutTask?.cancel()
        timeoutTask = nil
        continuation?.resume(returning: text)
        continuation = nil
    }
}
