package com.shiji.app

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.io.IOException
import java.net.HttpURLConnection
import java.net.SocketTimeoutException
import java.net.URI
import java.net.URL

/** 同步/AI 接口错误，携带 HTTP 状态码便于处理 401。 */
class ApiException(
    message: String,
    val status: Int = 0,
    val code: String = "",
) : Exception(message)

data class AccountValidation(
    val ok: Boolean,
    val username: String = "",
    val password: String = "",
    val message: String = "",
)

private val SYNC_USERNAME_PATTERN = Regex("^[\\p{L}\\p{N}_-]{2,24}$")
private const val SYNC_PASSWORD_MIN = 8
private const val SYNC_PASSWORD_MAX = 128

/**
 * 归一化同步服务器地址：只接受 http/https、必须有主机名；去掉 query/hash/尾部斜杠。
 * 空输入返回 ""；格式不合法返回 null。
 */
fun normalizeServerUrl(input: String?): String? {
    val raw = input?.trim().orEmpty()
    if (raw.isEmpty()) return ""
    return try {
        val uri = URI(raw)
        val scheme = uri.scheme?.lowercase() ?: return null
        if (scheme != "http" && scheme != "https") return null
        val host = uri.host?.lowercase()
        if (host.isNullOrBlank()) return null
        val portPart = if (uri.port != -1) ":${uri.port}" else ""
        val path = (uri.rawPath ?: "").trimEnd('/')
        "$scheme://$host$portPart$path"
    } catch (_: Exception) {
        null
    }
}

fun validateAccountInput(username: String?, password: String?): AccountValidation {
    val name = (username ?: "").trim()
    if (!SYNC_USERNAME_PATTERN.matches(name)) {
        return AccountValidation(false, message = "用户名需为 2–24 位中文、字母、数字、下划线或短横线。")
    }
    val pass = password ?: ""
    if (pass.length < SYNC_PASSWORD_MIN) {
        return AccountValidation(false, message = "密码至少 $SYNC_PASSWORD_MIN 位。")
    }
    if (pass.length > SYNC_PASSWORD_MAX) {
        return AccountValidation(false, message = "密码最多 $SYNC_PASSWORD_MAX 位。")
    }
    return AccountValidation(true, username = name, password = pass)
}

/** Web 同步协议的原生实现：HttpURLConnection + org.json。 */
object SyncClient {
    private const val CONNECT_TIMEOUT_MS = 30_000
    private const val READ_TIMEOUT_MS = 30_000

    suspend fun register(base: String, username: String, password: String): JSONObject = withContext(Dispatchers.IO) {
        val body = JSONObject().put("username", username).put("password", password)
        requestJson(base, "/api/auth/register", method = "POST", body = body)
    }

    suspend fun login(base: String, username: String, password: String): JSONObject = withContext(Dispatchers.IO) {
        val body = JSONObject().put("username", username).put("password", password)
        requestJson(base, "/api/auth/login", method = "POST", body = body)
    }

    suspend fun logout(base: String, token: String): JSONObject = withContext(Dispatchers.IO) {
        requestJson(base, "/api/auth/logout", method = "POST", token = token, body = JSONObject())
    }

    suspend fun fetchSync(base: String, token: String): JSONObject = withContext(Dispatchers.IO) {
        requestJson(base, "/api/sync", method = "GET", token = token)
    }

    suspend fun pushSync(base: String, token: String, state: AppState): JSONObject = withContext(Dispatchers.IO) {
        val payload = JSONObject()
            .put("state", stateToSyncPayload(state))
            .put("files", JSONObject())
        requestJson(base, "/api/sync", method = "POST", token = token, body = payload)
    }

    private fun requestJson(
        base: String,
        path: String,
        method: String,
        token: String = "",
        body: JSONObject? = null,
    ): JSONObject {
        val url = URL(base.trimEnd('/') + path)
        var connection: HttpURLConnection? = null
        try {
            connection = (url.openConnection() as HttpURLConnection).apply {
                requestMethod = method
                connectTimeout = CONNECT_TIMEOUT_MS
                readTimeout = READ_TIMEOUT_MS
                useCaches = false
                setRequestProperty("Accept", "application/json")
                if (token.isNotBlank()) setRequestProperty("Authorization", "Bearer $token")
                if (body != null) {
                    doOutput = true
                    setRequestProperty("Content-Type", "application/json; charset=utf-8")
                    outputStream.use { it.write(body.toString().toByteArray(Charsets.UTF_8)) }
                }
            }
            val status = connection.responseCode
            val stream = if (status in 200..299) connection.inputStream else connection.errorStream
            val text = stream?.bufferedReader(Charsets.UTF_8)?.use { it.readText() }.orEmpty()
            if (status !in 200..299) {
                var payload: JSONObject? = null
                try {
                    payload = JSONObject(text)
                } catch (_: Exception) {
                    // 非 JSON 错误响应。
                }
                val serverMsg = payload?.optString("error")?.trim().orEmpty()
                val message = serverMsg.ifBlank {
                    if (status == 401) "登录已失效，请重新登录。" else "同步服务返回错误（$status）。"
                }
                val code = payload?.optString("code")?.trim().orEmpty()
                throw ApiException(message, status, code)
            }
            return try {
                if (text.isBlank()) JSONObject() else JSONObject(text)
            } catch (_: Exception) {
                throw ApiException("同步服务返回了无法解析的数据。", status)
            }
        } catch (e: ApiException) {
            throw e
        } catch (_: SocketTimeoutException) {
            throw ApiException("连接同步服务器超时，请稍后再试。")
        } catch (_: IOException) {
            throw ApiException("无法连接同步服务器，请检查地址和网络。")
        } finally {
            connection?.disconnect()
        }
    }
}
