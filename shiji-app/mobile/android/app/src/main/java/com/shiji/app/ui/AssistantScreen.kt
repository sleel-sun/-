package com.shiji.app.ui

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.ArrowUpward
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.DeleteSweep
import androidx.compose.material.icons.rounded.ErrorOutline
import androidx.compose.material.icons.rounded.Settings
import androidx.compose.material.icons.rounded.WarningAmber
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.shiji.app.AiClient
import com.shiji.app.ApiException
import com.shiji.app.AppState
import com.shiji.app.AppStore
import com.shiji.app.ChatMessage
import com.shiji.app.Note
import com.shiji.app.ShijiType
import com.shiji.app.actionSummary
import com.shiji.app.parseAssistantActions
import com.shiji.app.shijiColors
import com.shiji.app.stripActionBlocks
import com.shiji.app.todayStr
import com.shiji.app.uid
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/**
 * AI 助手：本机保存对话（最多 60 条），非流式请求；未配置时引导去设置。
 * 回复用 Markdown 渲染，可复制、可存为笔记。
 */
@Composable
fun AssistantScreen(
    state: AppState,
    store: AppStore,
    onBack: () -> Unit,
    onOpenSettings: () -> Unit,
) {
    val c = shijiColors()
    val context = LocalContext.current
    val clipboard = LocalClipboardManager.current
    val chat by store.chat.collectAsState()
    val ai = state.settings.ai
    val configured = ai.configured
    val scope = rememberCoroutineScope()
    val listState = rememberLazyListState()

    var input by rememberSaveable { mutableStateOf("") }
    var sending by remember { mutableStateOf(false) }
    var showClear by remember { mutableStateOf(false) }
    var includeWorkspace by rememberSaveable { mutableStateOf(true) }
    var showNotes by remember { mutableStateOf(false) }
    var selectedNoteIds by remember { mutableStateOf(setOf<String>()) }
    val selectedNotes = state.notes.filter { it.id in selectedNoteIds }

    fun saveReplyAsNote(reply: String) {
        val text = reply.trim()
        if (text.isEmpty()) return
        val now = System.currentTimeMillis()
        val note = Note(
            id = uid("n"),
            title = assistantTitle(text),
            content = text,
            collection = "AI 助手",
            createdAt = now,
            updatedAt = now,
        )
        store.update { s -> s.copy(notes = listOf(note) + s.notes) }
        toast(context, "已存为笔记")
    }

    fun send(raw: String) {
        val text = raw.trim()
        if (text.isEmpty() || sending || !configured) return
        input = ""
        store.appendChat("user", text)
        val history = store.chat.value
        val noteIds = selectedNotes.map { it.id }
        val useWorkspace = includeWorkspace
        sending = true
        scope.launch {
            try {
                val messages = AiClient.buildAssistantMessages(
                    state = state,
                    history = history,
                    noteIds = noteIds,
                    includeWorkspace = useWorkspace,
                )
                val reply = AiClient.complete(ai.baseUrl, ai.apiKey, ai.model, messages)
                val parsed = parseAssistantActions(reply, todayStr())
                store.appendChat(
                    "assistant",
                    parsed.content,
                    actions = parsed.actions,
                    actionsError = parsed.error,
                )
            } catch (e: ApiException) {
                store.appendChat(
                    "assistant",
                    "",
                    e.message?.takeIf { it.isNotBlank() } ?: "AI 请求失败，请稍后再试。",
                )
            } catch (_: Exception) {
                store.appendChat("assistant", "", "AI 请求失败，请检查网络后重试；对话已保存在本机。")
            } finally {
                sending = false
            }
        }
    }

    // 新消息、发送状态变化时，滚到最新一条。
    LaunchedEffect(chat.size, sending) {
        delay(70)
        val last = listState.layoutInfo.totalItemsCount - 1
        if (last >= 0) listState.animateScrollToItem(last)
    }
    LaunchedEffect(state.notes.isEmpty()) {
        if (state.notes.isEmpty()) showNotes = false
    }

    PaperBackdrop {
        Column(
            modifier = Modifier
                .fillMaxSize()
                .statusBarsPadding()
                .navigationBarsPadding()
                .imePadding(),
        ) {
            OverlayTopBar(
                title = "助手",
                kicker = "ASSISTANT",
                onBack = onBack,
                actions = {
                    if (chat.isNotEmpty() && !sending) {
                        CircleIconButton(
                            icon = Icons.Rounded.DeleteSweep,
                            contentDescription = "清除对话",
                            onClick = { showClear = true },
                        )
                    }
                },
            )

            LazyColumn(
                state = listState,
                modifier = Modifier.fillMaxWidth().weight(1f),
                contentPadding = PaddingValues(start = 20.dp, end = 20.dp, top = 4.dp, bottom = 12.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                if (configured) {
                    item(key = "context") {
                        AssistantContextCard(
                            state = state,
                            includeWorkspace = includeWorkspace,
                            onToggleWorkspace = { includeWorkspace = !includeWorkspace },
                            showNotes = showNotes,
                            onToggleNotes = {
                                if (state.notes.isNotEmpty()) showNotes = !showNotes
                            },
                            selectedIds = selectedNoteIds,
                            onToggleNote = { id ->
                                selectedNoteIds = if (id in selectedNoteIds) selectedNoteIds - id else selectedNoteIds + id
                            },
                        )
                    }
                }

                if (chat.isEmpty()) {
                    item(key = "welcome") { AssistantWelcome() }
                    if (!configured) {
                        item(key = "setup") { AssistantSetupCard(onOpenSettings = onOpenSettings) }
                    }
                } else if (!configured) {
                    item(key = "setup") { AssistantSetupCard(onOpenSettings = onOpenSettings) }
                }

                if (configured) {
                    item(key = "prompts") {
                        QuickPromptArea(
                            compact = chat.isNotEmpty(),
                            enabled = !sending,
                            onPick = { prompt -> send(prompt) },
                        )
                    }
                }

                items(chat, key = { it.id }) { msg ->
                    if (msg.role == "user") {
                        UserBubble(msg)
                    } else {
                        AssistantBubble(
                            msg = msg,
                            enabled = !sending,
                            onCopy = {
                                clipboard.setText(AnnotatedString(stripActionBlocks(msg.content)))
                                toast(context, "已复制回复")
                            },
                            onSave = { saveReplyAsNote(stripActionBlocks(msg.content)) },
                            onApply = {
                                val result = store.applyAssistantActions(msg.id)
                                toast(context, result.message)
                            },
                            onDismiss = {
                                val result = store.dismissAssistantActions(msg.id)
                                toast(context, result.message)
                            },
                        )
                    }
                }

                if (sending) {
                    item(key = "typing") { TypingBubble() }
                }
            }

            if (configured) {
                AssistantComposer(
                    input = input,
                    onInputChange = { input = it },
                    sending = sending,
                    onSend = { send(input) },
                )
            } else {
                Row(
                    modifier = Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 10.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Icon(
                        Icons.Rounded.AutoAwesome,
                        contentDescription = null,
                        tint = c.muted2,
                        modifier = Modifier.size(14.dp),
                    )
                    Spacer(Modifier.width(6.dp))
                    Text(
                        "连接 AI 后，就可以在这里对话、整理笔记和规划日程。",
                        fontSize = 11.5.sp,
                        color = c.muted2,
                        lineHeight = 17.sp,
                    )
                }
            }
        }
    }

    if (showClear) {
        ConfirmDialog(
            title = "清除全部对话？",
            text = "本机保存的 ${chat.size} 条对话记录将被清空，无法恢复。笔记、日程等其他数据不受影响。",
            confirmText = "清除",
            onConfirm = {
                store.clearChat()
                showNotes = false
                showClear = false
                toast(context, "对话已清除")
            },
            onDismiss = { showClear = false },
        )
    }
}

/** 回复存为笔记时的标题：取首行，去掉 Markdown 记号，最多 20 字。 */
private fun assistantTitle(reply: String): String {
    val first = reply.lineSequence().map { it.trim() }.firstOrNull { it.isNotBlank() } ?: return "助手回复"
    val cleaned = first
        .replace(Regex("^\\s*(?:#{1,6}\\s+|>\\s*|[-*+]\\s+|\\d+[.)、]\\s*)"), "")
        .replace(Regex("[*_`~]+"), "")
        .trim()
    return cleaned.take(20).ifBlank { "助手回复" }
}

@Composable
private fun AssistantWelcome() {
    val c = shijiColors()
    Surface(
        shape = RoundedCornerShape(24.dp),
        color = c.primary,
        modifier = Modifier.fillMaxWidth(),
    ) {
        Box(Modifier.fillMaxWidth()) {
            Canvas(Modifier.matchParentSize()) {
                val ink = c.primaryInk
                drawCircle(
                    color = ink.copy(alpha = 0.07f),
                    radius = size.height * 0.92f,
                    center = Offset(size.width * 0.94f, size.height * 0.08f),
                    style = Stroke(width = 1.2.dp.toPx()),
                )
                drawCircle(
                    color = ink.copy(alpha = 0.06f),
                    radius = size.height * 0.66f,
                    center = Offset(size.width * 0.94f, size.height * 0.08f),
                    style = Stroke(width = 1.2.dp.toPx()),
                )
                drawCircle(
                    color = ink.copy(alpha = 0.07f),
                    radius = size.height * 0.12f,
                    center = Offset(size.width * 0.94f, size.height * 0.08f),
                )
            }
            Column(Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 20.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Box(
                        Modifier
                            .size(28.dp)
                            .clip(RoundedCornerShape(9.dp))
                            .background(c.primaryInk.copy(alpha = 0.14f)),
                        contentAlignment = Alignment.Center,
                    ) {
                        Icon(
                            Icons.Rounded.AutoAwesome,
                            contentDescription = null,
                            tint = c.primaryInk,
                            modifier = Modifier.size(15.dp),
                        )
                    }
                    Spacer(Modifier.width(9.dp))
                    Text(
                        "时迹 AI · 本机对话",
                        fontSize = 10.5.sp,
                        fontWeight = FontWeight.SemiBold,
                        letterSpacing = 1.1.sp,
                        color = c.primaryInk.copy(alpha = 0.76f),
                    )
                }
                Spacer(Modifier.height(16.dp))
                Text(
                    text = "把散落的念头，\n理成今天的下一步。",
                    fontFamily = ShijiType.serif,
                    fontWeight = FontWeight.Bold,
                    fontSize = 24.sp,
                    lineHeight = 33.sp,
                    color = c.primaryInk,
                    letterSpacing = 0.4.sp,
                )
                Spacer(Modifier.height(10.dp))
                Text(
                    text = "我可以帮你安排时间、整理笔记，\n也能新增日程和提醒、新建项目、记一笔账，确认后才写入。",
                    fontSize = 12.5.sp,
                    lineHeight = 21.sp,
                    color = c.primaryInk.copy(alpha = 0.8f),
                )
            }
        }
    }
}

@Composable
private fun AssistantSetupCard(onOpenSettings: () -> Unit) {
    val c = shijiColors()
    SectionCard(color = c.primarySoft, padding = PaddingValues(horizontal = 16.dp, vertical = 16.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Rounded.AutoAwesome, contentDescription = null, tint = c.primary, modifier = Modifier.size(16.dp))
            Spacer(Modifier.width(7.dp))
            Text("还没有连接 AI 助手", fontSize = 14.5.sp, fontWeight = FontWeight.SemiBold, color = c.ink)
        }
        Spacer(Modifier.height(7.dp))
        Text(
            text = "在设置里填写接口地址、模型和可选的 API Key，就能开始对话。接口地址与密钥只保存在这台手机上，不会随同步上传。",
            fontSize = 12.5.sp,
            lineHeight = 20.sp,
            color = c.inkSoft,
        )
        Spacer(Modifier.height(13.dp))
        PrimaryButton(
            text = "去设置里配置",
            onClick = onOpenSettings,
            icon = Icons.Rounded.Settings,
            modifier = Modifier.fillMaxWidth(),
        )
    }
}

@Composable
private fun AssistantContextCard(
    state: AppState,
    includeWorkspace: Boolean,
    onToggleWorkspace: () -> Unit,
    showNotes: Boolean,
    onToggleNotes: () -> Unit,
    selectedIds: Set<String>,
    onToggleNote: (String) -> Unit,
) {
    val c = shijiColors()
    val selectedValid = state.notes.filter { it.id in selectedIds }
    SectionCard(padding = PaddingValues(horizontal = 12.dp, vertical = 10.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Rounded.AutoAwesome, contentDescription = null, tint = c.primary, modifier = Modifier.size(14.dp))
            Spacer(Modifier.width(6.dp))
            Text(
                text = "回答参考",
                fontSize = 11.sp,
                color = c.muted,
                modifier = Modifier.weight(1f),
            )
            ContextToggleChip(
                label = "工作区",
                selected = includeWorkspace,
                onClick = onToggleWorkspace,
            )
            Spacer(Modifier.width(6.dp))
            ContextToggleChip(
                label = if (selectedValid.isEmpty()) "引用笔记" else "引用笔记 ${selectedValid.size}",
                selected = selectedValid.isNotEmpty(),
                enabled = state.notes.isNotEmpty(),
                onClick = onToggleNotes,
            )
        }
        if (showNotes && state.notes.isNotEmpty()) {
            Spacer(Modifier.height(8.dp))
            RowDivider()
            Spacer(Modifier.height(6.dp))
            Text(
                text = "选择要一起发给助手的笔记",
                fontSize = 10.5.sp,
                color = c.muted2,
                modifier = Modifier.padding(start = 2.dp, bottom = 3.dp),
            )
            state.notes.take(8).forEach { note ->
                val checked = note.id in selectedIds
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(10.dp))
                        .clickable { onToggleNote(note.id) }
                        .padding(horizontal = 2.dp, vertical = 6.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Box(
                        modifier = Modifier
                            .size(18.dp)
                            .clip(CircleShape)
                            .background(if (checked) c.primary else Color.Transparent)
                            .border(1.2.dp, if (checked) c.primary else c.lineStrong, CircleShape),
                        contentAlignment = Alignment.Center,
                    ) {
                        if (checked) {
                            Icon(
                                Icons.Rounded.Check,
                                contentDescription = null,
                                tint = c.primaryInk,
                                modifier = Modifier.size(12.dp),
                            )
                        }
                    }
                    Spacer(Modifier.width(8.dp))
                    Column(Modifier.weight(1f)) {
                        Text(
                            text = note.title,
                            fontSize = 12.5.sp,
                            color = c.ink,
                            fontWeight = FontWeight.Medium,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                        Text(
                            text = "${note.collection.ifBlank { "未分类" }} · ${wordCountText(note.content)} 字",
                            fontSize = 10.5.sp,
                            color = c.muted2,
                        )
                    }
                }
            }
            if (state.notes.size > 8) {
                Text(
                    text = "只列出最近 8 篇，更多笔记可在「知识」里查看。",
                    fontSize = 10.5.sp,
                    color = c.muted2,
                    modifier = Modifier.padding(top = 2.dp, start = 2.dp),
                )
            }
        }
    }
}

@Composable
private fun ContextToggleChip(
    label: String,
    selected: Boolean,
    onClick: () -> Unit,
    enabled: Boolean = true,
) {
    val c = shijiColors()
    Surface(
        onClick = onClick,
        enabled = enabled,
        shape = RoundedCornerShape(50),
        color = if (selected) c.primary else c.bgSoft,
        border = BorderStroke(1.dp, if (selected) c.primary else c.line),
    ) {
        Row(
            modifier = Modifier.padding(horizontal = 9.dp, vertical = 5.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Box(
                Modifier
                    .size(5.dp)
                    .clip(CircleShape)
                    .background(
                        when {
                            !enabled -> c.muted2.copy(alpha = 0.4f)
                            selected -> c.primaryInk
                            else -> c.muted2
                        },
                    ),
            )
            Spacer(Modifier.width(5.dp))
            Text(
                text = label,
                fontSize = 11.sp,
                fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal,
                color = when {
                    !enabled -> c.muted2.copy(alpha = 0.6f)
                    selected -> c.primaryInk
                    else -> c.inkSoft
                },
                maxLines = 1,
            )
        }
    }
}

@Composable
private fun QuickPromptArea(
    compact: Boolean,
    enabled: Boolean,
    onPick: (String) -> Unit,
) {
    val c = shijiColors()
    if (!compact) {
        Column(Modifier.fillMaxWidth()) {
            Text(
                text = "试试这样问",
                fontSize = 11.sp,
                fontWeight = FontWeight.SemiBold,
                letterSpacing = 0.9.sp,
                color = c.muted,
                modifier = Modifier.padding(start = 2.dp, bottom = 8.dp),
            )
            AiClient.QUICK_PROMPTS.forEach { prompt ->
                Surface(
                    onClick = { if (enabled) onPick(prompt) },
                    enabled = enabled,
                    shape = RoundedCornerShape(14.dp),
                    color = c.surface,
                    border = BorderStroke(1.dp, c.line),
                    modifier = Modifier.fillMaxWidth().padding(bottom = 8.dp),
                ) {
                    Row(
                        modifier = Modifier.padding(horizontal = 13.dp, vertical = 12.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Box(
                            Modifier
                                .size(6.dp)
                                .clip(CircleShape)
                                .background(if (enabled) c.accent else c.muted2.copy(alpha = 0.5f)),
                        )
                        Spacer(Modifier.width(10.dp))
                        Text(
                            text = prompt,
                            fontSize = 13.sp,
                            color = if (enabled) c.ink else c.muted2,
                            modifier = Modifier.weight(1f),
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                        Spacer(Modifier.width(6.dp))
                        Icon(
                            Icons.Rounded.ChevronRight,
                            contentDescription = null,
                            tint = c.muted2,
                            modifier = Modifier.size(17.dp),
                        )
                    }
                }
            }
        }
    } else {
        Row(
            modifier = Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            AiClient.QUICK_PROMPTS.forEach { prompt ->
                Surface(
                    onClick = { if (enabled) onPick(prompt) },
                    enabled = enabled,
                    shape = RoundedCornerShape(50),
                    color = c.surface.copy(alpha = 0.94f),
                    border = BorderStroke(1.dp, c.line),
                ) {
                    Row(
                        modifier = Modifier.padding(horizontal = 11.dp, vertical = 7.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Icon(
                            Icons.Rounded.AutoAwesome,
                            contentDescription = null,
                            tint = if (enabled) c.accent else c.muted2,
                            modifier = Modifier.size(11.dp),
                        )
                        Spacer(Modifier.width(5.dp))
                        Text(
                            text = prompt,
                            fontSize = 11.5.sp,
                            color = if (enabled) c.inkSoft else c.muted2,
                            maxLines = 1,
                        )
                    }
                }
            }
            Spacer(Modifier.width(4.dp))
        }
    }
}

@Composable
private fun UserBubble(msg: ChatMessage) {
    val c = shijiColors()
    Row(
        modifier = Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.End,
    ) {
        Column(horizontalAlignment = Alignment.End) {
            Box(
                modifier = Modifier
                    .widthIn(max = 300.dp)
                    .clip(RoundedCornerShape(topStart = 18.dp, topEnd = 18.dp, bottomStart = 18.dp, bottomEnd = 6.dp))
                    .background(c.primary)
                    .padding(horizontal = 14.dp, vertical = 10.dp),
            ) {
                Text(
                    text = msg.content,
                    fontSize = 14.sp,
                    lineHeight = 22.sp,
                    color = c.primaryInk,
                )
            }
            Spacer(Modifier.height(3.dp))
            Text(
                text = "你 · ${clockOf(msg.createdAt)}",
                fontSize = 10.sp,
                color = c.muted2,
                modifier = Modifier.padding(end = 4.dp),
            )
        }
    }
}

@Composable
private fun AssistantBubble(
    msg: ChatMessage,
    enabled: Boolean,
    onCopy: () -> Unit,
    onSave: () -> Unit,
    onApply: () -> Unit,
    onDismiss: () -> Unit,
) {
    val c = shijiColors()
    val displayContent = remember(msg.content) { stripActionBlocks(msg.content) }
    Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.Top) {
        Box(
            modifier = Modifier
                .padding(top = 3.dp)
                .size(25.dp)
                .clip(CircleShape)
                .background(c.primarySoft)
                .border(1.dp, c.primary.copy(alpha = 0.16f), CircleShape),
            contentAlignment = Alignment.Center,
        ) {
            Icon(
                Icons.Rounded.AutoAwesome,
                contentDescription = "时迹助手",
                tint = c.primary,
                modifier = Modifier.size(13.dp),
            )
        }
        Spacer(Modifier.width(8.dp))
        Column(Modifier.weight(1f)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    text = "时迹助手",
                    fontSize = 11.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = c.primary,
                )
                Text(
                    text = " · ${clockOf(msg.createdAt)}",
                    fontSize = 10.sp,
                    color = c.muted2,
                )
            }
            Spacer(Modifier.height(5.dp))
            if (displayContent.isNotBlank()) {
                Surface(
                    shape = RoundedCornerShape(topStart = 4.dp, topEnd = 16.dp, bottomStart = 16.dp, bottomEnd = 16.dp),
                    color = c.surface,
                    border = BorderStroke(1.dp, c.line),
                    modifier = Modifier.fillMaxWidth(),
                ) {
                    MarkdownView(
                        text = displayContent,
                        modifier = Modifier.padding(horizontal = 13.dp, vertical = 11.dp),
                        compact = true,
                    )
                }
            }
            if (msg.error.isNotBlank() || msg.status == "error") {
                val err = msg.error.ifBlank { msg.content.ifBlank { "AI 请求失败，请稍后再试。" } }
                Surface(
                    shape = RoundedCornerShape(topStart = 4.dp, topEnd = 16.dp, bottomStart = 16.dp, bottomEnd = 16.dp),
                    color = c.accentSoft,
                    border = BorderStroke(1.dp, c.accent.copy(alpha = 0.22f)),
                    modifier = Modifier.fillMaxWidth(),
                ) {
                    Row(
                        modifier = Modifier.padding(horizontal = 12.dp, vertical = 10.dp),
                        verticalAlignment = Alignment.Top,
                    ) {
                        Icon(
                            Icons.Rounded.ErrorOutline,
                            contentDescription = null,
                            tint = c.accent,
                            modifier = Modifier.padding(top = 1.dp).size(15.dp),
                        )
                        Spacer(Modifier.width(7.dp))
                        Text(
                            text = err,
                            fontSize = 12.5.sp,
                            lineHeight = 19.sp,
                            color = c.ink,
                            modifier = Modifier.weight(1f),
                        )
                    }
                }
            }
            if (msg.actions.isNotEmpty() || msg.actionsError.isNotBlank()) {
                Spacer(Modifier.height(8.dp))
                AssistantActionCard(
                    message = msg,
                    enabled = enabled,
                    onApply = onApply,
                    onDismiss = onDismiss,
                )
            }
            if (displayContent.isNotBlank() && msg.status != "error") {
                Row(
                    modifier = Modifier.padding(top = 3.dp, start = 0.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    TextAction("复制", onClick = onCopy)
                    Spacer(Modifier.width(2.dp))
                    TextAction("存为笔记", onClick = onSave)
                }
            }
        }
    }
}

@Composable
private fun AssistantActionCard(
    message: ChatMessage,
    enabled: Boolean,
    onApply: () -> Unit,
    onDismiss: () -> Unit,
) {
    val c = shijiColors()
    val pending = message.actionsState == "pending"
    val statusLabel = when (message.actionsState) {
        "pending" -> "待确认"
        "applied" -> "已执行"
        "dismissed" -> "已忽略"
        "failed" -> "执行失败"
        else -> ""
    }
    val hasActions = message.actions.isNotEmpty()
    Surface(
        shape = RoundedCornerShape(14.dp),
        color = if (pending) c.green.copy(alpha = 0.08f) else c.surface,
        border = BorderStroke(1.dp, if (pending) c.green.copy(alpha = 0.4f) else c.line),
        modifier = Modifier.fillMaxWidth(),
    ) {
        Column(Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 10.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Icon(
                    Icons.Rounded.AutoAwesome,
                    contentDescription = null,
                    tint = c.green,
                    modifier = Modifier.size(13.dp),
                )
                Spacer(Modifier.width(5.dp))
                Text(
                    text = "可执行操作",
                    fontSize = 12.5.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = c.green,
                    modifier = Modifier.weight(1f),
                )
                if (statusLabel.isNotEmpty()) {
                    Surface(
                        shape = RoundedCornerShape(50),
                        color = c.surface,
                        border = BorderStroke(1.dp, c.line),
                    ) {
                        Text(
                            text = statusLabel,
                            fontSize = 10.5.sp,
                            color = c.muted,
                            modifier = Modifier.padding(horizontal = 8.dp, vertical = 2.dp),
                        )
                    }
                }
            }
            if (hasActions) {
                Spacer(Modifier.height(7.dp))
                message.actions.forEachIndexed { index, action ->
                    val result = message.actionResults.getOrNull(index)
                    Row(
                        modifier = Modifier.fillMaxWidth().padding(bottom = 5.dp),
                        verticalAlignment = Alignment.Top,
                    ) {
                        Icon(
                            Icons.Rounded.AutoAwesome,
                            contentDescription = null,
                            tint = c.green,
                            modifier = Modifier.padding(top = 2.dp).size(12.dp),
                        )
                        Spacer(Modifier.width(6.dp))
                        Column(Modifier.weight(1f)) {
                            Text(
                                text = actionSummary(action),
                                fontSize = 12.5.sp,
                                lineHeight = 19.sp,
                                color = c.ink,
                            )
                            if (result != null) {
                                Row(
                                    verticalAlignment = Alignment.Top,
                                    modifier = Modifier.padding(top = 2.dp),
                                ) {
                                    Icon(
                                        if (result.ok) Icons.Rounded.CheckCircle else Icons.Rounded.WarningAmber,
                                        contentDescription = null,
                                        tint = if (result.ok) c.green else c.red,
                                        modifier = Modifier.padding(top = 2.dp).size(12.dp),
                                    )
                                    Spacer(Modifier.width(4.dp))
                                    Text(
                                        text = result.text,
                                        fontSize = 11.5.sp,
                                        lineHeight = 17.sp,
                                        color = if (result.ok) c.green else c.red,
                                        modifier = Modifier.weight(1f),
                                    )
                                }
                            }
                        }
                    }
                }
            }
            if (message.actionsError.isNotBlank()) {
                Spacer(Modifier.height(2.dp))
                Row(verticalAlignment = Alignment.Top) {
                    Icon(
                        Icons.Rounded.WarningAmber,
                        contentDescription = null,
                        tint = c.red,
                        modifier = Modifier.padding(top = 2.dp).size(13.dp),
                    )
                    Spacer(Modifier.width(5.dp))
                    Text(
                        text = message.actionsError,
                        fontSize = 12.sp,
                        lineHeight = 18.sp,
                        color = c.red,
                        modifier = Modifier.weight(1f),
                    )
                }
            }
            if (pending && hasActions) {
                Spacer(Modifier.height(6.dp))
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Surface(
                        onClick = onApply,
                        enabled = enabled,
                        shape = RoundedCornerShape(10.dp),
                        color = c.primary,
                    ) {
                        Row(
                            modifier = Modifier.padding(horizontal = 12.dp, vertical = 7.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Icon(
                                Icons.Rounded.Check,
                                contentDescription = null,
                                tint = c.primaryInk,
                                modifier = Modifier.size(14.dp),
                            )
                            Spacer(Modifier.width(4.dp))
                            Text(
                                text = "确认执行",
                                fontSize = 12.5.sp,
                                fontWeight = FontWeight.SemiBold,
                                color = c.primaryInk,
                            )
                        }
                    }
                    Spacer(Modifier.width(8.dp))
                    Surface(
                        onClick = onDismiss,
                        enabled = enabled,
                        shape = RoundedCornerShape(10.dp),
                        color = Color.Transparent,
                        border = BorderStroke(1.dp, c.line),
                    ) {
                        Row(
                            modifier = Modifier.padding(horizontal = 12.dp, vertical = 7.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Icon(
                                Icons.Rounded.Close,
                                contentDescription = null,
                                tint = c.inkSoft,
                                modifier = Modifier.size(14.dp),
                            )
                            Spacer(Modifier.width(4.dp))
                            Text(
                                text = "忽略",
                                fontSize = 12.5.sp,
                                fontWeight = FontWeight.SemiBold,
                                color = c.inkSoft,
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun TypingBubble() {
    val c = shijiColors()
    Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Box(
            modifier = Modifier
                .size(25.dp)
                .clip(CircleShape)
                .background(c.primarySoft)
                .border(1.dp, c.primary.copy(alpha = 0.16f), CircleShape),
            contentAlignment = Alignment.Center,
        ) {
            Icon(
                Icons.Rounded.AutoAwesome,
                contentDescription = null,
                tint = c.primary,
                modifier = Modifier.size(13.dp),
            )
        }
        Spacer(Modifier.width(8.dp))
        Surface(
            shape = RoundedCornerShape(topStart = 4.dp, topEnd = 16.dp, bottomStart = 16.dp, bottomEnd = 16.dp),
            color = c.surface,
            border = BorderStroke(1.dp, c.line),
        ) {
            Row(
                modifier = Modifier.padding(horizontal = 13.dp, vertical = 10.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                CircularProgressIndicator(
                    modifier = Modifier.size(13.dp),
                    color = c.primary,
                    strokeWidth = 1.8.dp,
                )
                Spacer(Modifier.width(8.dp))
                Text("正在想一想…", fontSize = 12.5.sp, color = c.muted)
            }
        }
    }
}

@Composable
private fun AssistantComposer(
    input: String,
    onInputChange: (String) -> Unit,
    sending: Boolean,
    onSend: () -> Unit,
) {
    val c = shijiColors()
    val canSend = input.isNotBlank() && !sending
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(start = 16.dp, end = 16.dp, top = 6.dp, bottom = 8.dp),
    ) {
        Row(verticalAlignment = Alignment.Bottom) {
            ShijiInput(
                value = input,
                onValueChange = onInputChange,
                placeholder = "问问助手，或让它帮你整理…",
                modifier = Modifier.weight(1f),
                enabled = !sending,
                singleLine = false,
                maxLines = 4,
                minLines = 1,
            )
            Spacer(Modifier.width(8.dp))
            CircleIconButton(
                icon = Icons.Rounded.ArrowUpward,
                contentDescription = "发送",
                onClick = { if (canSend) onSend() },
                size = 46.dp,
                tint = if (canSend) c.primaryInk else c.muted2,
                background = if (canSend) c.primary else c.bgSoft,
                modifier = Modifier.padding(bottom = 2.dp),
            )
        }
        Spacer(Modifier.height(6.dp))
        Text(
            text = "回复由 AI 生成，请核对重要信息 · 对话只保存在本机",
            fontSize = 10.sp,
            color = c.muted2,
            lineHeight = 14.sp,
            modifier = Modifier.padding(start = 3.dp),
        )
    }
}
