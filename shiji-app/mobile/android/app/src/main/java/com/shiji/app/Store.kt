package com.shiji.app

import android.content.Context
import android.content.SharedPreferences
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.nio.file.Files
import java.nio.file.StandardCopyOption
import java.time.Instant

/* ---------- 同步会话（单独存 SharedPreferences，不进 state 文件） ---------- */

data class SyncSession(
    val serverUrl: String = "",
    val token: String = "",
    val username: String = "",
    val lastSyncAt: Long = 0L,
    val version: Long = 0L,
) {
    val loggedIn: Boolean get() = token.isNotBlank()
}

data class OpResult(val ok: Boolean, val message: String)

data class ChatMessage(
    val id: String,
    val role: String,
    val content: String,
    val error: String = "",
    val status: String = "done",
    val createdAt: Long = System.currentTimeMillis(),
)

/**
 * 应用状态仓库：持有不可变 AppState，变更即 stamp 修订号/墓碑并写盘；
 * 同时管理同步会话、AI 对话记录等本机数据。
 */
class AppStore(context: Context) {
    private val appContext = context.applicationContext
    private val filesDir: File = appContext.filesDir
    private val stateFile = File(filesDir, "state.json")
    private val prefs: SharedPreferences = appContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
    private val lock = Any()
    private val writeScope = CoroutineScope(SupervisorJob() + Dispatchers.IO.limitedParallelism(1))

    private val initialState: AppState = loadInitialState()
    private var snapshot: SyncSnapshot = captureSyncSnapshot(initialState)

    private val _state = MutableStateFlow(initialState)
    val state: StateFlow<AppState> = _state.asStateFlow()

    private val _session = MutableStateFlow(loadSession())
    val session: StateFlow<SyncSession> = _session.asStateFlow()

    private val _chat = MutableStateFlow(loadChat())
    val chat: StateFlow<List<ChatMessage>> = _chat.asStateFlow()

    init {
        if (!stateFile.exists()) enqueueWrite(initialState)
    }

    /* ---------- 状态修改与持久化 ---------- */

    private fun loadInitialState(): AppState {
        if (!stateFile.exists()) return seedState()
        return try {
            val raw = JSONObject(stateFile.readText(Charsets.UTF_8))
            ensureSyncState(normalizeState(raw))
        } catch (_: Exception) {
            seedState()
        }
    }

    /** 所有本地编辑走这里：transform 后对比基线快照，自动刷新 revision / tombstone / settingsUpdatedAt。 */
    fun update(transform: (AppState) -> AppState) {
        val next: AppState
        synchronized(lock) {
            val prevState = _state.value
            val (stamped, newSnapshot) = stampStateChanges(transform(prevState), snapshot, System.currentTimeMillis())
            _state.value = stamped
            snapshot = newSnapshot
            enqueueWrite(stamped)
            next = stamped
        }
        Reminders.reschedule(appContext, next)
        ShijiWidgets.update(appContext, next)
    }

    /** 同步合并结果落盘：重置指纹基线，不 stamp。 */
    fun applyCloudState(mergedRaw: JSONObject) {
        val next: AppState
        synchronized(lock) {
            val prev = _state.value
            val merged = applyMergedState(prev, mergedRaw, System.currentTimeMillis())
            val ensured = ensureSyncState(merged)
            _state.value = ensured
            snapshot = captureSyncSnapshot(ensured)
            enqueueWrite(ensured)
            next = ensured
        }
        Reminders.reschedule(appContext, next)
        ShijiWidgets.update(appContext, next)
    }

    private fun enqueueWrite(appState: AppState) {
        val text = stateToJson(appState).toString()
        writeScope.launch {
            try {
                val tmp = File(filesDir, "state.json.tmp")
                tmp.writeText(text, Charsets.UTF_8)
                try {
                    Files.move(
                        tmp.toPath(),
                        stateFile.toPath(),
                        StandardCopyOption.REPLACE_EXISTING,
                        StandardCopyOption.ATOMIC_MOVE,
                    )
                } catch (_: Exception) {
                    tmp.copyTo(stateFile, overwrite = true)
                    tmp.delete()
                }
            } catch (_: Exception) {
                // 写盘失败时保留内存状态；下次修改再尝试。
            }
        }
    }

    /* ---------- 同步会话 ---------- */

    private fun loadSession(): SyncSession {
        val raw = prefs.getString(KEY_SESSION, null) ?: return SyncSession()
        return try {
            val o = JSONObject(raw)
            val server = normalizeServerUrl(o.optString("serverUrl")) ?: ""
            SyncSession(
                serverUrl = server,
                token = o.optString("token").take(128),
                username = o.optString("username").take(40),
                lastSyncAt = o.optLong("lastSyncAt").coerceAtLeast(0L),
                version = o.optLong("version").coerceAtLeast(0L),
            )
        } catch (_: Exception) {
            SyncSession()
        }
    }

    private fun saveSession(session: SyncSession) {
        _session.value = session
        val o = JSONObject()
            .put("serverUrl", session.serverUrl)
            .put("token", session.token)
            .put("username", session.username)
            .put("lastSyncAt", session.lastSyncAt)
            .put("version", session.version)
        prefs.edit().putString(KEY_SESSION, o.toString()).apply()
    }

    private fun clearStoredSession() = saveSession(SyncSession())

    /** 注册或登录成功后，立即用本地状态推送合并。 */
    suspend fun authenticate(
        register: Boolean,
        serverInput: String,
        usernameInput: String,
        passwordInput: String,
    ): OpResult {
        val base = normalizeServerUrl(serverInput)
        if (base == null) return OpResult(false, "服务器地址格式不正确，请填写 http:// 或 https:// 开头的地址。")
        if (base.isEmpty()) return OpResult(false, "请填写同步服务器地址。")
        val validation = validateAccountInput(usernameInput, passwordInput)
        if (!validation.ok) return OpResult(false, validation.message)
        val resp = try {
            if (register) SyncClient.register(base, validation.username, validation.password)
            else SyncClient.login(base, validation.username, validation.password)
        } catch (e: ApiException) {
            return OpResult(false, e.message ?: "请求失败，请稍后再试。")
        } catch (_: Exception) {
            return OpResult(false, "请求失败，请检查网络后再试。")
        }
        val token = resp.optString("token")
        if (token.isBlank()) return OpResult(false, "服务器未返回登录凭证，请稍后再试。")
        val userName = resp.optJSONObject("user")?.optString("username")?.takeIf { it.isNotBlank() } ?: validation.username
        saveSession(SyncSession(serverUrl = base, token = token, username = userName))
        val synced = performSync()
        if (!synced.ok) {
            return OpResult(false, "已登录，但首次同步失败：${synced.message}")
        }
        return OpResult(true, "已${if (register) "注册" else "登录"}并同步")
    }

    suspend fun syncNow(): OpResult {
        val current = _session.value
        if (!current.loggedIn) return OpResult(false, "请先登录或注册同步账号。")
        return performSync()
    }

    private suspend fun performSync(): OpResult {
        val current = _session.value
        val base = normalizeServerUrl(current.serverUrl)
        if (base.isNullOrEmpty()) return OpResult(false, "请先填写并保存同步服务器地址。")
        if (current.token.isBlank()) return OpResult(false, "请先登录或注册同步账号。")

        val pushResp: JSONObject = try {
            SyncClient.pushSync(base, current.token, _state.value)
        } catch (e: ApiException) {
            return handleApiFailure(e)
        } catch (_: Exception) {
            return OpResult(false, "同步失败，请稍后再试。")
        }
        var stateObj = extractState(pushResp)
        var version = pushResp.optLong("version", current.version)
        if (stateObj == null) {
            // 服务器未返回 state 时先 GET；仍无数据再尝试推送一次。
            val getResp = try {
                SyncClient.fetchSync(base, current.token)
            } catch (e: ApiException) {
                return handleApiFailure(e)
            } catch (_: Exception) {
                return OpResult(false, "同步失败，请稍后再试。")
            }
            stateObj = extractState(getResp)
            version = maxOf(version, getResp.optLong("version", 0L))
            if (stateObj == null) {
                val retry = try {
                    SyncClient.pushSync(base, current.token, _state.value)
                } catch (e: ApiException) {
                    return handleApiFailure(e)
                } catch (_: Exception) {
                    return OpResult(false, "同步失败，请稍后再试。")
                }
                stateObj = extractState(retry)
                version = maxOf(version, retry.optLong("version", 0L))
            }
        }
        if (stateObj == null) return OpResult(false, "同步服务未返回有效的云端数据。")
        applyCloudState(stateObj)
        val updated = _session.value.copy(lastSyncAt = System.currentTimeMillis(), version = version)
        saveSession(updated)
        return OpResult(true, "已同步")
    }

    private fun handleApiFailure(e: ApiException): OpResult {
        if (e.status == 401) {
            val current = _session.value
            saveSession(current.copy(token = ""))
            return OpResult(false, e.message?.takeIf { it.isNotBlank() } ?: "登录已失效，请重新登录。")
        }
        return OpResult(false, e.message?.takeIf { it.isNotBlank() } ?: "同步失败，请稍后再试。")
    }

    private fun extractState(resp: JSONObject): JSONObject? {
        val raw = resp.opt("state") ?: return null
        return when (raw) {
            is JSONObject -> raw
            is String -> if (raw.isBlank()) null else try { JSONObject(raw) } catch (_: Exception) { null }
            else -> null
        }
    }

    suspend fun logout(): OpResult {
        val current = _session.value
        if (current.token.isNotBlank()) {
            val base = normalizeServerUrl(current.serverUrl)
            if (!base.isNullOrEmpty()) {
                try {
                    SyncClient.logout(base, current.token)
                } catch (_: Exception) {
                    // 退出登录：服务端调用失败也清本地会话。
                }
            }
        }
        clearStoredSession()
        return OpResult(true, "已退出登录")
    }

    /* ---------- AI 对话（本机保存，最多 60 条） ---------- */

    private fun loadChat(): List<ChatMessage> {
        val raw = prefs.getString(KEY_CHAT, null) ?: return emptyList()
        return try {
            val arr = JSONArray(raw)
            (0 until arr.length()).mapNotNull { i ->
                val o = arr.optJSONObject(i) ?: return@mapNotNull null
                val role = o.optString("role")
                if (role != "user" && role != "assistant") return@mapNotNull null
                val content = o.optString("content").take(40000)
                val error = o.optString("error").take(300)
                if (content.isBlank() && error.isBlank()) return@mapNotNull null
                ChatMessage(
                    id = o.optString("id").ifBlank { "c_" + uid("m") },
                    role = role,
                    content = content,
                    error = error,
                    status = if (o.optString("status") == "error") "error" else "done",
                    createdAt = o.optLong("createdAt").takeIf { it > 0 } ?: System.currentTimeMillis(),
                )
            }.takeLast(CHAT_MAX)
        } catch (_: Exception) {
            emptyList()
        }
    }

    private fun saveChat(list: List<ChatMessage>) {
        val trimmed = list.takeLast(CHAT_MAX)
        _chat.value = trimmed
        val arr = JSONArray()
        trimmed.forEach { m ->
            arr.put(
                JSONObject()
                    .put("id", m.id)
                    .put("role", m.role)
                    .put("content", m.content)
                    .put("error", m.error)
                    .put("status", m.status)
                    .put("createdAt", m.createdAt),
            )
        }
        prefs.edit().putString(KEY_CHAT, arr.toString()).apply()
    }

    fun appendChat(role: String, content: String, error: String = ""): ChatMessage? {
        val roleValue = if (role == "assistant") "assistant" else "user"
        val text = content.take(40000)
        val err = error.take(300)
        if (text.isBlank() && err.isBlank()) return null
        val message = ChatMessage(
            id = "c_" + uid("m"),
            role = roleValue,
            content = text,
            error = err,
            status = if (err.isNotBlank() && text.isBlank()) "error" else "done",
            createdAt = System.currentTimeMillis(),
        )
        saveChat(_chat.value + message)
        return message
    }

    fun clearChat() = saveChat(emptyList())

    /* ---------- 数据操作：导入 / 导出 / 示例 / 清空 ---------- */

    fun buildExportJson(): String {
        val root = stateToJson(_state.value)
        val settings = root.optJSONObject("settings")
        val ai = settings?.optJSONObject("ai")
        ai?.put("apiKey", "")
        root.put("exportedAt", Instant.now().toString())
        root.put("files", JSONArray())
        return root.toString(2)
    }

    fun suggestedExportName(): String {
        val today = todayStr()
        return "shiji-backup-$today.json"
    }

    /** 解析导入 JSON，保留本机 API Key（若导入文件未带），然后整库替换（带 tombstone 差异）。返回 null 表示成功，否则为错误文案。 */
    fun importBackupText(text: String): String? {
        val raw: JSONObject = try {
            JSONObject(text)
        } catch (_: Exception) {
            return "文件内容不是有效的备份数据。"
        }
        val imported = try {
            parseImportedState(raw)
        } catch (e: Exception) {
            return e.message?.takeIf { it.isNotBlank() } ?: "文件内容不是有效的备份数据。"
        }
        val localAiKey = _state.value.settings.ai.apiKey
        val nextAi = if (imported.settings.ai.apiKey.isEmpty()) imported.settings.ai.copy(apiKey = localAiKey) else imported.settings.ai
        val next = imported.copy(settings = imported.settings.copy(ai = nextAi))
        update { next }
        clearChat()
        return null
    }

    fun restoreSeed() {
        val theme = _state.value.settings.theme
        update { seedState(System.currentTimeMillis(), theme) }
        clearChat()
    }

    fun clearAll() {
        val theme = _state.value.settings.theme
        update { emptyState(monthlyBudget = 0.0, theme = theme) }
        clearChat()
    }

    fun lastSyncSession(): SyncSession = _session.value

    companion object {
        const val PREFS_NAME = "shiji_prefs"
        private const val KEY_SESSION = "sync_session"
        private const val KEY_CHAT = "ai_chat"
        const val CHAT_MAX = 60
    }
}
