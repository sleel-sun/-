package com.shiji.app

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.location.Geocoder
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.CancellationSignal
import android.os.Looper
import androidx.core.content.ContextCompat
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import java.net.URLEncoder
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.coroutines.resume

/** 项目位置：定位超时（毫秒）与位置名称/地址长度上限，与三端共享设计保持一致。 */
const val PROJECT_LOCATION_TIMEOUT_MS = 15_000L
const val PROJECT_LOCATION_NAME_MAX = 120
const val PROJECT_LOCATION_DEFAULT_NAME = "项目位置"
const val PROJECT_LOCATION_RECORDED_LABEL = "已记录位置"

/** 定位失败/权限提示文案（中文，三端统一）。 */
object ProjectLocationMessages {
    const val PERMISSION_DENIED = "定位权限未开启，请在系统设置里允许时迹使用位置"
    const val TIMEOUT = "定位超时，请稍后重试"
    const val FAILED = "暂时无法获取位置，请检查系统定位服务"
    const val NO_MAP_APP = "未找到可打开的地图应用"
}

/** 导航目标地图。 */
enum class NaviApp(val label: String) {
    AMAP("高德地图"),
    BAIDU("百度地图"),
    TENCENT("腾讯地图"),
    GOOGLE("Google 地图"),
    SYSTEM("系统地图"),
}

/* ---------- 位置展示 ---------- */

/** 地址为空时回退为「项目位置」。 */
fun ProjectLocation.displayName(): String =
    address.trim().take(PROJECT_LOCATION_NAME_MAX).ifBlank { PROJECT_LOCATION_DEFAULT_NAME }

/** 界面展示标题：地址为空时显示「已记录位置」；导航目标名仍用 displayName（回退「项目位置」）。 */
fun ProjectLocation.displayTitle(): String =
    address.trim().take(PROJECT_LOCATION_NAME_MAX).ifBlank { PROJECT_LOCATION_RECORDED_LABEL }

/** 坐标文本：保留 6 位小数，与导航 URL 精度一致。 */
fun ProjectLocation.coordinateText(): String =
    String.format(Locale.US, "%.6f, %.6f", latitude, longitude)

/** 定位时间文本：MM-DD HH:mm；capturedAt 为 0 时返回空串。 */
fun ProjectLocation.capturedTimeText(): String {
    if (capturedAt <= 0L) return ""
    return try {
        Instant.ofEpochMilli(capturedAt)
            .atZone(ZoneId.systemDefault())
            .format(DateTimeFormatter.ofPattern("MM-dd HH:mm", Locale.US))
    } catch (_: Exception) {
        ""
    }
}

/* ---------- 导航 URL ---------- */

private fun encodedName(location: ProjectLocation): String {
    val raw = location.displayName()
    return try {
        URLEncoder.encode(raw, "UTF-8").replace("+", "%20")
    } catch (_: Exception) {
        raw
    }
}

private fun latText(location: ProjectLocation): String = String.format(Locale.US, "%.6f", location.latitude)

private fun lngText(location: ProjectLocation): String = String.format(Locale.US, "%.6f", location.longitude)

/**
 * 按共享设计构造导航 URL（WGS84 坐标，6 位小数，name 为地址或「项目位置」，URL 编码）。
 * 百度 destination 里的 `|` 编码为 %7C。
 */
fun navigationUrl(app: NaviApp, location: ProjectLocation): String {
    val lat = latText(location)
    val lng = lngText(location)
    val name = encodedName(location)
    return when (app) {
        NaviApp.AMAP ->
            "https://uri.amap.com/navigation?to=$lng,$lat,$name&mode=car&policy=1&coordinate=wgs84&callnative=1&src=shiji"
        NaviApp.BAIDU ->
            "https://api.map.baidu.com/direction?destination=latlng:$lat,$lng%7Cname:$name&mode=driving&coord_type=wgs84&output=html&src=webapp.shiji"
        NaviApp.TENCENT ->
            "https://apis.map.qq.com/uri/v1/routeplan?type=drive&to=$name&tocoord=$lat,$lng&coord_type=1&policy=0&referer=shiji"
        NaviApp.GOOGLE ->
            "https://www.google.com/maps/dir/?api=1&destination=$lat,$lng&travelmode=driving"
        NaviApp.SYSTEM ->
            "geo:$lat,$lng?q=$lat,$lng($name)"
    }
}

fun navigationUri(app: NaviApp, location: ProjectLocation): Uri = Uri.parse(navigationUrl(app, location))

/** 打开对应地图导航；无可用应用或打开失败返回 false（界面据此 Toast「未找到可打开的地图应用」）。 */
fun openNavigation(context: Context, app: NaviApp, location: ProjectLocation): Boolean {
    return try {
        val intent = Intent(Intent.ACTION_VIEW, navigationUri(app, location))
        context.startActivity(intent)
        true
    } catch (_: Exception) {
        false
    }
}

/* ---------- 定位 ---------- */

fun hasProjectLocationPermission(context: Context): Boolean {
    val fine = ContextCompat.checkSelfPermission(
        context,
        Manifest.permission.ACCESS_FINE_LOCATION,
    ) == PackageManager.PERMISSION_GRANTED
    val coarse = ContextCompat.checkSelfPermission(
        context,
        Manifest.permission.ACCESS_COARSE_LOCATION,
    ) == PackageManager.PERMISSION_GRANTED
    return fine || coarse
}

/** 定位结果：成功给出 WGS84 坐标，失败给出可直接展示的中文文案。 */
sealed class ProjectLocateResult {
    data class Success(val latitude: Double, val longitude: Double) : ProjectLocateResult()
    data class Failure(val message: String) : ProjectLocateResult()
}

/**
 * 获取一次当前实时位置：高精度（GPS/网络）、15 秒超时、不读取缓存位置。
 * 需在主线程调用；无权限时返回 PERMISSION_DENIED，不弹权限框（由界面层发起请求）。
 */
suspend fun locateCurrentProjectPosition(
    context: Context,
    timeoutMs: Long = PROJECT_LOCATION_TIMEOUT_MS,
): ProjectLocateResult = withContext(Dispatchers.Main.immediate) {
    if (!hasProjectLocationPermission(context)) {
        return@withContext ProjectLocateResult.Failure(ProjectLocationMessages.PERMISSION_DENIED)
    }
    val appContext = context.applicationContext
    val manager = appContext.getSystemService(Context.LOCATION_SERVICE) as? LocationManager
        ?: return@withContext ProjectLocateResult.Failure(ProjectLocationMessages.FAILED)
    val providers = listOf(LocationManager.GPS_PROVIDER, LocationManager.NETWORK_PROVIDER)
        .filter { provider -> runCatching { manager.isProviderEnabled(provider) }.getOrDefault(false) }
    if (providers.isEmpty()) {
        return@withContext ProjectLocateResult.Failure(ProjectLocationMessages.FAILED)
    }
    val location = withTimeoutOrNull(timeoutMs) {
        awaitFreshLocation(appContext, manager, providers)
    }
    if (location != null) {
        val latitude = location.latitude
        val longitude = location.longitude
        val valid = latitude.isFinite() && longitude.isFinite() &&
            latitude >= -90.0 && latitude <= 90.0 &&
            longitude >= -180.0 && longitude <= 180.0
        return@withContext if (valid) {
            ProjectLocateResult.Success(latitude, longitude)
        } else {
            ProjectLocateResult.Failure(ProjectLocationMessages.FAILED)
        }
    }
    // 超时与「定位服务不可用」区分：provider 仍在启用中则归为超时。
    val stillEnabled = providers.any { provider ->
        runCatching { manager.isProviderEnabled(provider) }.getOrDefault(false)
    }
    ProjectLocateResult.Failure(
        if (stillEnabled) ProjectLocationMessages.TIMEOUT else ProjectLocationMessages.FAILED,
    )
}

@SuppressLint("MissingPermission")
private suspend fun awaitFreshLocation(
    context: Context,
    manager: LocationManager,
    providers: List<String>,
): Location? = suspendCancellableCoroutine<Location?> { cont ->
    val finished = AtomicBoolean(false)
    val lock = Any()
    val cleanup = mutableListOf<() -> Unit>()

    fun finish(location: Location?) {
        if (!finished.compareAndSet(false, true)) return
        val actions = synchronized(lock) {
            val copy = cleanup.toList()
            cleanup.clear()
            copy
        }
        actions.forEach { action -> runCatching { action() } }
        if (cont.isActive) cont.resume(location)
    }

    cont.invokeOnCancellation {
        if (finished.compareAndSet(false, true)) {
            val actions = synchronized(lock) {
                val copy = cleanup.toList()
                cleanup.clear()
                copy
            }
            actions.forEach { action -> runCatching { action() } }
        }
    }

    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
        // API 30+：getCurrentLocation 每次请求都获取新位置，不返回缓存。
        val mainExecutor = ContextCompat.getMainExecutor(context)
        var pending = providers.size
        val signals = mutableListOf<CancellationSignal>()
        cleanup.add { signals.forEach { signal -> runCatching { signal.cancel() } } }
        providers.forEach { provider ->
            val signal = CancellationSignal()
            signals.add(signal)
            try {
                manager.getCurrentLocation(provider, signal, mainExecutor) { location ->
                    if (location != null) {
                        finish(location)
                    } else {
                        pending -= 1
                        if (pending <= 0) finish(null)
                    }
                }
            } catch (_: SecurityException) {
                pending -= 1
                if (pending <= 0) finish(null)
            } catch (_: Exception) {
                pending -= 1
                if (pending <= 0) finish(null)
            }
        }
    } else {
        // API 26–29：单次位置更新（minInterval/minDistance 均为 0），首个结果即结束。
        val listener = object : LocationListener {
            override fun onLocationChanged(location: Location) {
                finish(location)
            }

            @Deprecated("Deprecated in Java")
            override fun onStatusChanged(provider: String, status: Int, extras: Bundle?) {}

            override fun onProviderEnabled(provider: String) {}

            override fun onProviderDisabled(provider: String) {
                val anyEnabled = providers.any { p ->
                    runCatching { manager.isProviderEnabled(p) }.getOrDefault(false)
                }
                if (!anyEnabled) finish(null)
            }
        }
        cleanup.add { manager.removeUpdates(listener) }
        var requested = 0
        providers.forEach { provider ->
            try {
                manager.requestLocationUpdates(provider, 0L, 0f, listener, Looper.getMainLooper())
                requested += 1
            } catch (_: SecurityException) {
                // 权限被回收：尝试下一个 provider。
            } catch (_: Exception) {
                // 该 provider 不可用：尝试下一个。
            }
        }
        if (requested == 0) finish(null)
    }
}

/* ---------- 逆地理编码 ---------- */

/**
 * 用系统 Geocoder 把坐标转成中文地址（IO 线程，不阻塞定位回调）。
 * 失败、无服务或结果为空时返回空串，界面显示「已记录位置」，不阻塞用户手填。
 */
@Suppress("DEPRECATION")
suspend fun reverseGeocodeProjectLocation(
    context: Context,
    latitude: Double,
    longitude: Double,
): String = withContext(Dispatchers.IO) {
    try {
        if (!Geocoder.isPresent()) return@withContext ""
        val geocoder = Geocoder(context.applicationContext, Locale.getDefault())
        val addresses = geocoder.getFromLocation(latitude, longitude, 1)
        val address = addresses?.firstOrNull() ?: return@withContext ""
        val line = address.getAddressLine(0)?.trim().orEmpty()
        if (line.isNotEmpty()) return@withContext line.take(PROJECT_LOCATION_NAME_MAX)
        listOf(address.adminArea, address.locality, address.subLocality, address.thoroughfare)
            .map { part -> part?.trim().orEmpty() }
            .filter { part -> part.isNotEmpty() }
            .joinToString("")
            .take(PROJECT_LOCATION_NAME_MAX)
    } catch (_: Exception) {
        ""
    }
}
