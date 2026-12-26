package com.shiji.app

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.location.Geocoder
import android.os.Bundle
import android.os.Looper
import androidx.core.content.ContextCompat
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withTimeoutOrNull
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.io.IOException
import java.net.HttpURLConnection
import java.net.SocketTimeoutException
import java.net.URL
import java.net.URLEncoder
import java.util.Locale
import kotlin.coroutines.resume

/* ---------- 天气数据模型（WMO 代码 → 中文描述与图标名） ---------- */

data class WeatherCurrent(
    val time: String? = null,
    val temp: Double? = null,
    val apparent: Double? = null,
    val humidity: Double? = null,
    val wind: Double? = null,
    val code: Int = -1,
    val label: String = "天气",
    val icon: String = "cloud",
    val isDay: Boolean = true,
)

data class WeatherDay(
    val date: String,
    val code: Int,
    val label: String,
    val icon: String,
    val max: Double?,
    val min: Double?,
    val precip: Double?,
)

data class WeatherForecast(
    val current: WeatherCurrent,
    val days: List<WeatherDay>,
    val timezone: String = "",
)

data class WeatherCache(
    val place: Place,
    val forecast: WeatherForecast,
    val fetchedAt: Long,
)

/** 一次加载的结果：cache 可能来自上次缓存；error 非空时显示提示（无新数据则显示空态）。 */
data class WeatherLoad(
    val place: Place,
    val cache: WeatherCache?,
    val error: String? = null,
) {
    val offline: Boolean get() = error != null && cache != null
}

class WeatherException(message: String) : Exception(message)

object WeatherService {
    const val CACHE_KEY = "shiji.weather.v1"
    const val TTL_MS = 30 * 60 * 1000L
    const val FORECAST_DAYS = 5
    private const val TIMEOUT_MS = 9_000
    private const val PREFS_NAME = "shiji_weather"
    private const val GEOCODE_URL = "https://geocoding-api.open-meteo.com/v1/search"
    private const val FORECAST_URL = "https://api.open-meteo.com/v1/forecast"

    val DEFAULT_PLACE = Place("北京", 39.9042, 116.4074)

    private val CODE_TABLE: Map<Int, Pair<String, String>> = mapOf(
        0 to ("晴" to "sun"),
        1 to ("大部晴朗" to "cloud-sun"),
        2 to ("多云" to "cloud-sun"),
        3 to ("阴" to "cloud"),
        45 to ("雾" to "fog"),
        48 to ("冻雾" to "fog"),
        51 to ("小毛毛雨" to "cloud-rain"),
        53 to ("毛毛雨" to "cloud-rain"),
        55 to ("大毛毛雨" to "cloud-rain"),
        56 to ("冻毛毛雨" to "cloud-rain"),
        57 to ("强冻毛毛雨" to "cloud-rain"),
        61 to ("小雨" to "cloud-rain"),
        63 to ("中雨" to "cloud-rain"),
        65 to ("大雨" to "cloud-rain"),
        66 to ("冻雨" to "cloud-rain"),
        67 to ("强冻雨" to "cloud-rain"),
        71 to ("小雪" to "cloud-snow"),
        73 to ("中雪" to "cloud-snow"),
        75 to ("大雪" to "cloud-snow"),
        77 to ("米雪" to "cloud-snow"),
        80 to ("小阵雨" to "cloud-rain"),
        81 to ("阵雨" to "cloud-rain"),
        82 to ("强阵雨" to "cloud-rain"),
        85 to ("小阵雪" to "cloud-snow"),
        86 to ("强阵雪" to "cloud-snow"),
        95 to ("雷阵雨" to "cloud-lightning"),
        96 to ("雷阵雨伴冰雹" to "cloud-lightning"),
        99 to ("强雷阵雨伴冰雹" to "cloud-lightning"),
    )

    data class WeatherDesc(val code: Int, val label: String, val icon: String)

    fun describeWeather(rawCode: Any?): WeatherDesc {
        val numeric = nullableDouble(rawCode)
        val intCode = numeric?.toInt() ?: -1
        val entry = if (numeric != null && numeric == intCode.toDouble()) CODE_TABLE[intCode] else null
        if (entry != null) return WeatherDesc(intCode, entry.first, entry.second)
        return WeatherDesc(if (numeric != null && numeric.isFinite()) intCode else -1, "天气", "cloud")
    }

    fun weatherIcon(code: Any?, isDay: Boolean = true): String {
        val desc = describeWeather(code)
        if (isDay) return desc.icon
        return when (desc.icon) {
            "sun" -> "moon"
            "cloud-sun" -> "cloud-moon"
            else -> desc.icon
        }
    }

    fun samePlace(a: Place?, b: Place?): Boolean {
        if (a == null || b == null) return false
        return kotlin.math.abs(a.latitude - b.latitude) < 0.01 && kotlin.math.abs(a.longitude - b.longitude) < 0.01
    }

    fun weatherPlace(settings: Settings): Place = settings.weather ?: DEFAULT_PLACE

    /* ---------- 设备定位（天气栏「当前位置」） ---------- */

    const val CURRENT_PLACE_NAME = "当前位置"
    private const val AUTO_ASKED_KEY = "shiji.weather.auto.v1"
    private const val LAST_KNOWN_MAX_AGE_MS = 10 * 60 * 1000L
    private const val LOCATE_TIMEOUT_MS = 8_000L

    fun hasLocationPermission(context: Context): Boolean {
        val fine = ContextCompat.checkSelfPermission(context, Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED
        val coarse = ContextCompat.checkSelfPermission(context, Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED
        return fine || coarse
    }

    /** 首次自动申请定位权限只做一次，避免每次开 App 都弹权限框。 */
    fun autoLocateAsked(context: Context): Boolean = prefs(context).getBoolean(AUTO_ASKED_KEY, false)

    fun markAutoLocateAsked(context: Context) {
        prefs(context).edit().putBoolean(AUTO_ASKED_KEY, true).apply()
    }

    fun placeFromLocation(location: Location?): Place? {
        if (location == null) return null
        val lat = location.latitude
        val lng = location.longitude
        if (lat.isNaN() || lng.isNaN() || kotlin.math.abs(lat) > 90 || kotlin.math.abs(lng) > 180) return null
        return Place(CURRENT_PLACE_NAME, lat, lng, auto = true)
    }

    /** 「北京市」→「北京」；只去掉末尾的「市」，其余保持原样。 */
    fun cleanCityName(raw: String?): String? {
        var name = raw?.replace(Regex("\\s+"), " ")?.trim().orEmpty()
        if (name.isEmpty()) return null
        name = name.take(40)
        if (name.length > 2 && name.endsWith("市")) name = name.dropLast(1)
        return name.ifEmpty { null }
    }

    private fun reverseGeocodeUrl(latitude: Double, longitude: Double): String =
        "https://api.bigdatacloud.net/data/reverse-geocode-client?latitude=$latitude&longitude=$longitude&localityLanguage=zh"

    private fun fetchReverseGeocodeName(latitude: Double, longitude: Double): String? = try {
        val raw = requestJson(reverseGeocodeUrl(latitude, longitude))
        listOf("city", "locality", "principalSubdivision")
            .asSequence()
            .map { cleanCityName(raw.optString(it)) }
            .firstOrNull { it != null }
    } catch (_: Exception) {
        null
    }

    /**
     * 设备坐标 → 城市名。先用系统 Geocoder（多数国产 ROM 内置中文结果），
     * 没有结果再走 BigDataCloud 逆地理编码；都失败返回 null，调用方保留「当前位置」。
     */
    suspend fun reverseGeocodeCity(context: Context, latitude: Double, longitude: Double): String? = withContext(Dispatchers.IO) {
        val systemName = runCatching {
            if (!Geocoder.isPresent()) return@runCatching null
            val geocoder = Geocoder(context.applicationContext, Locale.getDefault())
            @Suppress("DEPRECATION")
            val address = geocoder.getFromLocation(latitude, longitude, 1)?.firstOrNull()
            cleanCityName(address?.locality) ?: cleanCityName(address?.subAdminArea) ?: cleanCityName(address?.adminArea)
        }.getOrNull()
        systemName ?: fetchReverseGeocodeName(latitude, longitude)
    }

    /**
     * 取一次设备位置；无权限、系统定位关闭或超时返回 null。
     * 权限请求由界面层负责（ActivityResultContracts.RequestMultiplePermissions）。
     */
    suspend fun locate(context: Context): Place? = withContext(Dispatchers.IO) {
        if (!hasLocationPermission(context)) return@withContext null
        val manager = context.applicationContext.getSystemService(Context.LOCATION_SERVICE) as? LocationManager
            ?: return@withContext null
        val providers = listOf(LocationManager.GPS_PROVIDER, LocationManager.NETWORK_PROVIDER)
            .filter { p -> runCatching { manager.isProviderEnabled(p) }.getOrDefault(false) }
        if (providers.isEmpty()) return@withContext null
        val lastKnown = providers
            .mapNotNull { p -> runCatching { manager.getLastKnownLocation(p) }.getOrNull() }
            .maxByOrNull { it.time }
        if (lastKnown != null && System.currentTimeMillis() - lastKnown.time <= LAST_KNOWN_MAX_AGE_MS) {
            return@withContext placeFromLocation(lastKnown)
        }
        val fresh = withTimeoutOrNull(LOCATE_TIMEOUT_MS) {
            requestSingleLocation(manager, providers.first())
        }
        placeFromLocation(fresh) ?: placeFromLocation(lastKnown)
    }

    private suspend fun requestSingleLocation(
        manager: LocationManager,
        provider: String,
    ): Location? = suspendCancellableCoroutine { cont ->
        val listener = object : LocationListener {
            override fun onLocationChanged(location: Location) {
                runCatching { manager.removeUpdates(this) }
                if (cont.isActive) cont.resume(location)
            }

            @Deprecated("Deprecated in Java")
            override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) {}

            override fun onProviderEnabled(provider: String) {}

            override fun onProviderDisabled(provider: String) {
                runCatching { manager.removeUpdates(this) }
                if (cont.isActive) cont.resume(null)
            }
        }
        cont.invokeOnCancellation { runCatching { manager.removeUpdates(listener) } }
        try {
            manager.requestLocationUpdates(provider, 0L, 0f, listener, Looper.getMainLooper())
        } catch (_: SecurityException) {
            if (cont.isActive) cont.resume(null)
        } catch (_: Exception) {
            if (cont.isActive) cont.resume(null)
        }
    }

    fun forecastWindow(forecast: WeatherForecast, today: String, count: Int = FORECAST_DAYS): List<WeatherDay> {
        val start = forecast.days.indexOfFirst { it.date >= today }
        if (start < 0) return emptyList()
        return forecast.days.drop(start).take(count)
    }

    fun cacheFresh(cache: WeatherCache?, now: Long = System.currentTimeMillis()): Boolean {
        if (cache == null) return false
        val fetchedAt = cache.fetchedAt
        return now - fetchedAt < TTL_MS && now >= fetchedAt - 60_000L
    }

    /* ---------- 缓存 ---------- */

    private fun prefs(context: Context) =
        context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    fun loadCache(context: Context): WeatherCache? {
        val text = prefs(context).getString(CACHE_KEY, null) ?: return null
        return try {
            val raw = JSONObject(text)
            val place = normalizePlace(raw.optJSONObject("place")) ?: return null
            val forecastObj = raw.optJSONObject("forecast") ?: return null
            val daysArr = forecastObj.optJSONArray("days") ?: return null
            if (daysArr.length() == 0) return null
            val forecast = parseForecast(forecastObj, throwOnEmpty = false) ?: return null
            val fetched = nullableLong(raw.opt("fetchedAt")) ?: return null
            WeatherCache(place, forecast, fetched)
        } catch (_: Exception) {
            null
        }
    }

    fun saveCache(context: Context, cache: WeatherCache) {
        try {
            val o = JSONObject()
                .put(
                    "place",
                    JSONObject()
                        .put("name", cache.place.name)
                        .put("latitude", cache.place.latitude)
                        .put("longitude", cache.place.longitude)
                        .apply { if (cache.place.auto) put("auto", true) },
                )
                .put("forecast", forecastToJson(cache.forecast))
                .put("fetchedAt", cache.fetchedAt)
            prefs(context).edit().putString(CACHE_KEY, o.toString()).apply()
        } catch (_: Exception) {
            // 缓存写失败不影响主流程。
        }
    }

    private fun forecastToJson(forecast: WeatherForecast): JSONObject {
        val c = forecast.current
        val current = JSONObject()
            .put("time", c.time ?: JSONObject.NULL)
            .put("temp", c.temp ?: JSONObject.NULL)
            .put("apparent", c.apparent ?: JSONObject.NULL)
            .put("humidity", c.humidity ?: JSONObject.NULL)
            .put("wind", c.wind ?: JSONObject.NULL)
            .put("code", c.code)
            .put("label", c.label)
            .put("icon", c.icon)
            .put("isDay", c.isDay)
        val days = JSONArray()
        forecast.days.forEach { d ->
            days.put(
                JSONObject()
                    .put("date", d.date)
                    .put("code", d.code)
                    .put("label", d.label)
                    .put("icon", d.icon)
                    .put("max", d.max ?: JSONObject.NULL)
                    .put("min", d.min ?: JSONObject.NULL)
                    .put("precip", d.precip ?: JSONObject.NULL),
            )
        }
        return JSONObject().put("current", current).put("days", days).put("timezone", forecast.timezone)
    }

    private fun parseForecast(raw: JSONObject, throwOnEmpty: Boolean = true): WeatherForecast? {
        val currentRaw = raw.optJSONObject("current") ?: JSONObject()
        val desc = describeWeather(currentRaw.opt("code").takeUnless { it == JSONObject.NULL } ?: currentRaw.opt("weather_code"))
        val isDayRaw = currentRaw.opt("isDay")
        val isDay = when (isDayRaw) {
            null, JSONObject.NULL -> true
            is Boolean -> isDayRaw
            is Number -> isDayRaw.toDouble() != 0.0
            is String -> isDayRaw != "0" && isDayRaw != "false"
            else -> true
        }
        val current = WeatherCurrent(
            time = nullableString(currentRaw.opt("time")),
            temp = nullableDouble(currentRaw.opt("temp")),
            apparent = nullableDouble(currentRaw.opt("apparent")),
            humidity = nullableDouble(currentRaw.opt("humidity")),
            wind = nullableDouble(currentRaw.opt("wind")),
            code = desc.code,
            label = currentRaw.optString("label").ifBlank { desc.label },
            icon = currentRaw.optString("icon").ifBlank { weatherIcon(desc.code, isDay) },
            isDay = isDay,
        )
        val daysArr = raw.optJSONArray("days") ?: JSONArray()
        val days = mutableListOf<WeatherDay>()
        for (i in 0 until daysArr.length()) {
            val d = daysArr.optJSONObject(i) ?: continue
            val date = d.optString("date")
            if (!isValidDate(date)) continue
            val dayDesc = describeWeather(d.opt("code"))
            days.add(
                WeatherDay(
                    date = date,
                    code = dayDesc.code,
                    label = d.optString("label").ifBlank { dayDesc.label },
                    icon = d.optString("icon").ifBlank { dayDesc.icon },
                    max = nullableDouble(d.opt("max")),
                    min = nullableDouble(d.opt("min")),
                    precip = nullableDouble(d.opt("precip")),
                ),
            )
        }
        if (days.isEmpty() && throwOnEmpty) return null
        return WeatherForecast(current, days, raw.optString("timezone"))
    }

    /* ---------- 网络（Open-Meteo） ---------- */

    private fun buildForecastUrl(place: Place): String {
        val params = listOf(
            "latitude" to place.latitude.toString(),
            "longitude" to place.longitude.toString(),
            "current" to "temperature_2m,relative_humidity_2m,apparent_temperature,is_day,weather_code,wind_speed_10m",
            "daily" to "weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max",
            "timezone" to "auto",
            "forecast_days" to FORECAST_DAYS.toString(),
        )
        return "$FORECAST_URL?" + params.joinToString("&") { (k, v) -> "$k=${URLEncoder.encode(v, "UTF-8")}" }
    }

    private fun buildGeocodeUrl(name: String): String {
        val params = listOf("name" to name, "count" to "1", "language" to "zh", "format" to "json")
        return "$GEOCODE_URL?" + params.joinToString("&") { (k, v) -> "$k=${URLEncoder.encode(v, "UTF-8")}" }
    }

    private fun requestJson(url: String): JSONObject {
        var conn: HttpURLConnection? = null
        try {
            conn = (URL(url).openConnection() as HttpURLConnection).apply {
                requestMethod = "GET"
                connectTimeout = TIMEOUT_MS
                readTimeout = TIMEOUT_MS
                useCaches = false
                instanceFollowRedirects = true
                setRequestProperty("Accept", "application/json")
            }
            val status = conn.responseCode
            val stream = if (status in 200..299) conn.inputStream else conn.errorStream
            val text = stream?.bufferedReader(Charsets.UTF_8)?.use { it.readText() }.orEmpty()
            if (status !in 200..299) throw WeatherException("天气服务返回 $status")
            return try {
                JSONObject(text)
            } catch (_: Exception) {
                throw WeatherException("天气数据格式不正确。")
            }
        } catch (e: WeatherException) {
            throw e
        } catch (_: SocketTimeoutException) {
            throw WeatherException("获取超时")
        } catch (_: IOException) {
            throw WeatherException("无法连接天气服务，请检查网络。")
        } finally {
            conn?.disconnect()
        }
    }

    /** 按城市名查坐标；无结果返回 null；网络/解析错误抛 WeatherException。 */
    suspend fun geocodePlace(name: String): Place? = withContext(Dispatchers.IO) {
        val query = name.trim()
        if (query.isEmpty()) return@withContext null
        val raw = requestJson(buildGeocodeUrl(query))
        val results = raw.optJSONArray("results") ?: return@withContext null
        val first = results.optJSONObject(0) ?: return@withContext null
        val obj = JSONObject()
            .put("name", first.optString("name").ifBlank { query })
            .put("latitude", first.opt("latitude") ?: JSONObject.NULL)
            .put("longitude", first.opt("longitude") ?: JSONObject.NULL)
        normalizePlace(obj) ?: throw WeatherException("天气数据格式不正确。")
    }

    fun fetchForecast(place: Place): WeatherForecast {
        val normalized = normalizePlace(
            JSONObject().put("name", place.name).put("latitude", place.latitude).put("longitude", place.longitude),
        ) ?: throw WeatherException("地点信息无效。")
        val raw = requestJson(buildForecastUrl(normalized))
        val result = normalizeForecast(raw)
        return result
    }

    /** Open-Meteo 原始 JSON → 内部结构（对应 Web 的 normalizeForecast）。 */
    fun normalizeForecast(raw: JSONObject): WeatherForecast {
        val daily = raw.optJSONObject("daily")
        val times = daily?.optJSONArray("time")
        if (times == null || times.length() == 0) throw WeatherException("天气数据缺少每日预报。")
        val codes = daily.optJSONArray("weather_code")
        val maxes = daily.optJSONArray("temperature_2m_max")
        val mins = daily.optJSONArray("temperature_2m_min")
        val precs = daily.optJSONArray("precipitation_probability_max")

        val days = mutableListOf<WeatherDay>()
        for (i in 0 until times.length()) {
            val date = nullableString(times.opt(i)) ?: continue
            if (!isValidDate(date)) continue
            val desc = describeWeather(codes?.opt(i))
            days.add(
                WeatherDay(
                    date = date,
                    code = desc.code,
                    label = desc.label,
                    icon = desc.icon,
                    max = nullableDouble(maxes?.opt(i)),
                    min = nullableDouble(mins?.opt(i)),
                    precip = nullableDouble(precs?.opt(i)),
                ),
            )
        }
        if (days.isEmpty()) throw WeatherException("天气数据格式不正确。")

        val currentRaw = raw.optJSONObject("current") ?: JSONObject()
        val codeRaw = currentRaw.opt("weather_code")
        val codeDesc = describeWeather(codeRaw)
        val isDayRaw = currentRaw.opt("is_day")
        val isDay = !(isDayRaw == 0 || isDayRaw == "0" || isDayRaw == 0.0)
        val current = WeatherCurrent(
            time = nullableString(currentRaw.opt("time")),
            temp = nullableDouble(currentRaw.opt("temperature_2m")),
            apparent = nullableDouble(currentRaw.opt("apparent_temperature")),
            humidity = nullableDouble(currentRaw.opt("relative_humidity_2m")),
            wind = nullableDouble(currentRaw.opt("wind_speed_10m")),
            code = codeDesc.code,
            label = codeDesc.label,
            icon = weatherIcon(codeRaw, isDay),
            isDay = isDay,
        )
        return WeatherForecast(current, days, raw.optString("timezone"))
    }

    /**
     * 加载天气：有效缓存（同地点）在 30 分钟内直接返回；
     * force 或过期则请求新数据；失败时保留可用缓存并带中文错误提示。
     */
    suspend fun load(context: Context, state: AppState, force: Boolean = false): WeatherLoad = withContext(Dispatchers.IO) {
        val place = weatherPlace(state.settings)
        val cached = loadCache(context)
        val usable = cached?.takeIf { samePlace(it.place, place) }
        if (!force && usable != null && cacheFresh(usable)) {
            return@withContext WeatherLoad(place, usable, null)
        }
        try {
            val forecast = fetchForecast(place)
            val cache = WeatherCache(place, forecast, System.currentTimeMillis())
            saveCache(context, cache)
            WeatherLoad(place, cache, null)
        } catch (e: WeatherException) {
            WeatherLoad(place, usable, e.message?.takeIf { it.isNotBlank() } ?: "天气获取失败，请稍后再试。")
        } catch (_: Exception) {
            WeatherLoad(place, usable, "天气获取失败，请稍后再试。")
        }
    }
}
