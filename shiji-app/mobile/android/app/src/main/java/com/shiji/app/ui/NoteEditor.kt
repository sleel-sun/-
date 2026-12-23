package com.shiji.app.ui

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.shiji.app.AppState
import com.shiji.app.AppStore
import com.shiji.app.NOTE_COLLECTION_SUGGESTIONS
import com.shiji.app.NOTE_MAX_CONTENT
import com.shiji.app.NOTE_MAX_TITLE
import com.shiji.app.NOTE_TAG_MAX
import com.shiji.app.Note
import com.shiji.app.normalizeNoteTags
import com.shiji.app.shijiColors
import com.shiji.app.uid

/**
 * 新建 / 编辑笔记。
 * 标题必填；正文保留原始换行并统一为 \n；栏目可选建议或自定义；标签支持空格/逗号分隔并实时解析为 chips。
 * 预览切换不会丢失草稿，保存时保留已有附件。
 */
@Composable
fun NoteEditorSheet(
    noteId: String?,
    state: AppState,
    store: AppStore,
    onClose: () -> Unit,
) {
    val context = LocalContext.current
    val c = shijiColors()
    val existing = remember(noteId, state.notes) { noteId?.let { id -> state.notes.firstOrNull { it.id == id } } }

    var title by remember(noteId) { mutableStateOf(existing?.title ?: "") }
    var content by remember(noteId) { mutableStateOf(existing?.content ?: "") }
    var collection by remember(noteId) { mutableStateOf(existing?.collection ?: "") }
    var tagInput by remember(noteId) { mutableStateOf(existing?.tags?.joinToString(" ") ?: "") }
    var projectId by remember(noteId) { mutableStateOf(existing?.projectId ?: "") }
    var pinned by remember(noteId) { mutableStateOf(existing?.pinned ?: false) }
    var mode by remember(noteId) { mutableStateOf("write") }
    var errors by remember { mutableStateOf<Map<String, String>>(emptyMap()) }
    var showDelete by remember { mutableStateOf(false) }

    val parsedTags = remember(tagInput) { normalizeNoteTags(tagInput) }
    val contentForSave = content.replace("\r\n", "\n").replace('\r', '\n')
    val contentLength = contentForSave.length

    fun removeTag(tag: String) {
        val left = parsedTags.filterNot { it == tag }
        tagInput = left.joinToString(" ")
    }

    fun submit() {
        val next = mutableMapOf<String, String>()
        val cleanTitle = title.trim()
        if (cleanTitle.isEmpty()) next["title"] = "请填写笔记标题。"
        else if (cleanTitle.length > NOTE_MAX_TITLE) next["title"] = "标题最多 $NOTE_MAX_TITLE 个字。"
        if (collection.trim().length > 40) next["collection"] = "栏目最多 40 个字。"
        if (contentForSave.length > NOTE_MAX_CONTENT) {
            next["content"] = "正文最多 $NOTE_MAX_CONTENT 个字，当前 ${contentForSave.length} 字。"
        }
        errors = next
        if (next.isNotEmpty()) return

        val now = System.currentTimeMillis()
        val realProject = state.projects.firstOrNull { it.id == projectId }?.id ?: ""
        val cleanCollection = collection.trim().take(40)
        val cleanTags = parsedTags.take(NOTE_TAG_MAX)

        if (existing != null) {
            val changed = existing.title != cleanTitle ||
                existing.content != contentForSave ||
                existing.collection != cleanCollection ||
                existing.projectId != realProject ||
                existing.tags != cleanTags ||
                existing.pinned != pinned
            if (!changed) {
                toast(context, "没有改动")
                onClose()
                return
            }
            val record = Note(
                id = existing.id,
                title = cleanTitle,
                content = contentForSave,
                collection = cleanCollection,
                projectId = realProject,
                tags = cleanTags,
                attachments = existing.attachments,
                pinned = pinned,
                createdAt = existing.createdAt,
                updatedAt = now,
            )
            store.update { current ->
                val idx = current.notes.indexOfFirst { it.id == existing.id }
                if (idx < 0) return@update current
                val list = current.notes.toMutableList()
                list[idx] = record
                current.copy(notes = list)
            }
            toast(context, "笔记已更新")
        } else {
            val record = Note(
                id = uid("n"),
                title = cleanTitle,
                content = contentForSave,
                collection = cleanCollection,
                projectId = realProject,
                tags = cleanTags,
                attachments = emptyList(),
                pinned = pinned,
                createdAt = now,
                updatedAt = now,
            )
            store.update { current -> current.copy(notes = current.notes + record) }
            toast(context, "笔记已保存")
        }
        onClose()
    }

    EditorSheet(
        title = if (existing != null) "编辑笔记" else "新建笔记",
        kicker = "知识",
        onClose = onClose,
        onDelete = if (existing != null) {
            { showDelete = true }
        } else {
            null
        },
        deleteLabel = "删除笔记",
    ) {
        FieldLabel("标题", required = true)
        ShijiInput(
            value = title,
            onValueChange = {
                title = it.take(NOTE_MAX_TITLE + 1)
                if (errors.containsKey("title")) errors = errors - "title"
            },
            placeholder = "给这篇笔记起个标题",
            modifier = Modifier.fillMaxWidth(),
            isError = errors.containsKey("title"),
            singleLine = true,
        )
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            FormError(errors["title"], Modifier.weight(1f))
            Spacer(Modifier.width(8.dp))
            Text("${title.trim().length}/$NOTE_MAX_TITLE", fontSize = 11.sp, color = c.muted2, modifier = Modifier.padding(top = 8.dp))
        }

        Spacer(Modifier.height(14.dp))
        FormSectionTitle("栏目")
        ChipFlow {
            NOTE_COLLECTION_SUGGESTIONS.forEach { name ->
                ChoiceChip(
                    text = name,
                    selected = collection.trim() == name,
                    onClick = { collection = if (collection.trim() == name) "" else name },
                    tonal = true,
                )
            }
        }
        Spacer(Modifier.height(8.dp))
        ShijiInput(
            value = collection,
            onValueChange = {
                collection = it.take(41)
                if (errors.containsKey("collection")) errors = errors - "collection"
            },
            placeholder = "选一个建议栏目，或输入自定义栏目（选填）",
            modifier = Modifier.fillMaxWidth(),
            isError = errors.containsKey("collection"),
            singleLine = true,
        )
        FormError(errors["collection"])

        Spacer(Modifier.height(14.dp))
        FormSectionTitle("标签")
        ShijiInput(
            value = tagInput,
            onValueChange = { tagInput = it.take(240) },
            placeholder = "用空格或逗号分隔，例如：设计 复盘 灵感",
            modifier = Modifier.fillMaxWidth(),
            singleLine = true,
        )
        if (parsedTags.isNotEmpty()) {
            Spacer(Modifier.height(8.dp))
            ChipFlow {
                parsedTags.forEach { tag -> RemovableChip(text = tag, onRemove = { removeTag(tag) }) }
            }
        }
        Spacer(Modifier.height(5.dp))
        HintText("最多 $NOTE_TAG_MAX 个标签，每个不超过 24 个字；点标签可移除。")

        Spacer(Modifier.height(14.dp))
        FormSectionTitle("关联项目")
        if (state.projects.isEmpty()) {
            HintText("还没有项目，这篇笔记会放在「未关联项目」里。")
        } else {
            ChipFlow {
                ChoiceChip(
                    text = "不关联",
                    selected = projectId.isEmpty(),
                    onClick = { projectId = "" },
                    tonal = true,
                )
                state.projects.forEach { project ->
                    ChoiceChip(
                        text = project.name,
                        selected = projectId == project.id,
                        onClick = { projectId = project.id },
                        dotColor = projectColor(project.color),
                        tonal = true,
                    )
                }
            }
        }

        Spacer(Modifier.height(14.dp))
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            FormSectionTitle("正文", Modifier.weight(1f))
            SegmentedControl(
                options = listOf("write" to "编辑", "preview" to "预览"),
                selected = mode,
                onSelect = { mode = it },
                modifier = Modifier.width(132.dp),
            )
        }
        if (mode == "write") {
            ShijiInput(
                value = content,
                onValueChange = {
                    content = it.take(NOTE_MAX_CONTENT + 1)
                    if (errors.containsKey("content")) errors = errors - "content"
                },
                placeholder = "写点什么…… 支持 Markdown：标题、列表、引用、代码块、粗体、链接。",
                modifier = Modifier.fillMaxWidth(),
                isError = errors.containsKey("content"),
                singleLine = false,
                maxLines = 14,
                minLines = 9,
                keyboardType = KeyboardType.Text,
            )
            FormError(errors["content"])
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    HintText("空格与换行会原样保留，保存后可在卡片里预览。")
                }
                Text(
                    "$contentLength/$NOTE_MAX_CONTENT",
                    fontSize = 11.sp,
                    color = if (contentLength > NOTE_MAX_CONTENT) c.red else c.muted2,
                )
            }
        } else {
            if (content.isBlank()) {
                SectionCard(Modifier.fillMaxWidth()) {
                    Text(
                        "还没有正文，切回「编辑」写几句再预览。",
                        fontSize = 13.sp,
                        color = c.muted,
                    )
                }
            } else {
                SectionCard(Modifier.fillMaxWidth()) {
                    MarkdownView(
                        text = contentForSave,
                        modifier = Modifier.fillMaxWidth(),
                    )
                }
            }
            FormError(errors["content"])
            Spacer(Modifier.height(6.dp))
            HintText("预览只是显示效果，正文不会被改动。")
        }

        Spacer(Modifier.height(8.dp))
        SwitchRow(
            title = "置顶这篇笔记",
            subtitle = "置顶后会排在知识列表最前面",
            checked = pinned,
            onCheckedChange = { pinned = it },
        )

        Spacer(Modifier.height(10.dp))
        FormActions(
            onCancel = onClose,
            onSave = { submit() },
            saveLabel = if (existing != null) "保存修改" else "保存笔记",
        )
    }

    if (showDelete && existing != null) {
        ConfirmDialog(
            title = "删除笔记？",
            text = "「${existing.title}」将被永久删除，操作无法撤销。",
            confirmText = "删除",
            onConfirm = {
                showDelete = false
                store.deleteNote(existing.id)
                toast(context, "笔记已删除")
                onClose()
            },
            onDismiss = { showDelete = false },
        )
    }
}
