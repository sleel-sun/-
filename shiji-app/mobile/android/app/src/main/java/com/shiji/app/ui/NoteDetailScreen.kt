package com.shiji.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.DeleteOutline
import androidx.compose.material.icons.rounded.Edit
import androidx.compose.material.icons.rounded.MenuBook
import androidx.compose.material.icons.rounded.PushPin
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.shiji.app.AppState
import com.shiji.app.AppStore
import com.shiji.app.Note
import com.shiji.app.ShijiType
import com.shiji.app.noteCollectionLabel
import com.shiji.app.noteWordCount
import com.shiji.app.shijiColors

/**
 * 笔记详情：沉浸阅读页。正文按 Markdown 渲染，保留栏目、项目、标签与时间信息；
 * 右上角与底部都可进入编辑，删除前必须确认。笔记被删除后显示空态并引导返回。
 */
@Composable
fun NoteDetailScreen(
    state: AppState,
    noteId: String,
    store: AppStore,
    onBack: () -> Unit,
    onEditNote: (String) -> Unit,
    onDeleted: () -> Unit,
    onOpenProject: (String) -> Unit,
) {
    val context = LocalContext.current
    val c = shijiColors()
    val note = remember(noteId, state.notes) { state.notes.firstOrNull { it.id == noteId } }
    var showDelete by remember { mutableStateOf(false) }

    PaperBackdrop(Modifier.fillMaxSize()) {
        Column(Modifier.fillMaxSize().statusBarsPadding()) {
            OverlayTopBar(
                title = "笔记",
                kicker = note?.let { noteCollectionLabel(it) } ?: "知识",
                onBack = onBack,
                actions = {
                    if (note != null) {
                        CircleIconButton(
                            icon = Icons.Rounded.Edit,
                            contentDescription = "编辑笔记",
                            onClick = { onEditNote(note.id) },
                            size = 38.dp,
                        )
                    }
                },
            )
            if (note == null) {
                EmptyState(
                    icon = Icons.Rounded.MenuBook,
                    title = "笔记不存在",
                    text = "它可能已经被删除，回到知识库看看其他笔记吧。",
                    modifier = Modifier.fillMaxWidth().padding(top = 40.dp),
                )
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.Center) {
                    PrimaryButton(text = "返回知识库", onClick = onBack)
                }
            } else {
                NoteDetailBody(
                    note = note,
                    projectName = note.projectId.takeIf { it.isNotBlank() }?.let { id ->
                        state.projects.firstOrNull { it.id == id }?.name
                    },
                    onEdit = { onEditNote(note.id) },
                    onDelete = { showDelete = true },
                    onOpenProject = note.projectId.takeIf { it.isNotBlank() }?.let {
                        { onOpenProject(it) }
                    },
                )
            }
        }
    }

    if (showDelete && note != null) {
        ConfirmDialog(
            title = "删除笔记？",
            text = "「${note.title}」将被永久删除，操作无法撤销。",
            confirmText = "删除",
            onConfirm = {
                showDelete = false
                store.deleteNote(note.id)
                toast(context, "笔记已删除")
                onDeleted()
            },
            onDismiss = { showDelete = false },
        )
    }
}

@Composable
private fun NoteDetailBody(
    note: Note,
    projectName: String?,
    onEdit: () -> Unit,
    onDelete: () -> Unit,
    onOpenProject: (() -> Unit)?,
) {
    val c = shijiColors()
    Column(
        modifier = Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(horizontal = 20.dp)
            .navigationBarsPadding()
            .padding(bottom = OverlayBottomPadding()),
    ) {
        Spacer(Modifier.height(8.dp))
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                text = noteCollectionLabel(note),
                fontSize = 11.sp,
                letterSpacing = 0.8.sp,
                fontWeight = FontWeight.SemiBold,
                color = c.accent,
            )
            if (note.pinned) {
                Spacer(Modifier.width(8.dp))
                Icon(Icons.Rounded.PushPin, contentDescription = null, tint = c.accent, modifier = Modifier.size(13.dp))
                Spacer(Modifier.width(3.dp))
                Text("置顶", fontSize = 11.sp, fontWeight = FontWeight.SemiBold, color = c.accent)
            }
        }
        Spacer(Modifier.height(10.dp))
        Text(
            text = note.title,
            fontFamily = ShijiType.serif,
            fontSize = 28.sp,
            lineHeight = 37.sp,
            fontWeight = FontWeight.Bold,
            color = c.ink,
        )
        Spacer(Modifier.height(14.dp))

        // 项目与标签：项目可点回项目详情
        val hasProject = projectName != null
        if (hasProject || note.tags.isNotEmpty()) {
            ChipFlow {
                if (hasProject) {
                    androidx.compose.material3.Surface(
                        onClick = { onOpenProject?.invoke() },
                        shape = androidx.compose.foundation.shape.RoundedCornerShape(100.dp),
                        color = c.primarySoft,
                        border = androidx.compose.foundation.BorderStroke(1.dp, c.primary.copy(alpha = 0.16f)),
                    ) {
                        Row(
                            modifier = Modifier.padding(horizontal = 10.dp, vertical = 6.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Box(Modifier.size(7.dp).clip(CircleShape).background(c.primary))
                            Spacer(Modifier.width(6.dp))
                            Text(projectName ?: "", fontSize = 12.sp, fontWeight = FontWeight.Medium, color = c.primary, maxLines = 1)
                        }
                    }
                }
                note.tags.forEach { tag ->
                    TagPill(text = tag, modifier = Modifier)
                }
            }
            Spacer(Modifier.height(14.dp))
        }

        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                text = "创建于 ${noteTimeLabel(note.createdAt)}",
                fontSize = 11.5.sp,
                color = c.muted2,
            )
            Text("  ·  ", fontSize = 11.5.sp, color = c.muted2)
            Text(
                text = "更新于 ${noteTimeLabel(note.updatedAt)}",
                fontSize = 11.5.sp,
                color = c.muted2,
            )
            Text("  ·  ", fontSize = 11.5.sp, color = c.muted2)
            Text(
                text = "${noteWordCount(note)} 字",
                fontSize = 11.5.sp,
                color = c.muted2,
                style = androidx.compose.ui.text.TextStyle(fontFeatureSettings = "tnum"),
            )
        }

        Spacer(Modifier.height(18.dp))
        Box(Modifier.fillMaxWidth().height(1.dp).background(c.line))
        Spacer(Modifier.height(20.dp))

        if (note.content.isBlank()) {
            SectionCard(Modifier.fillMaxWidth()) {
                EmptyState(
                    icon = Icons.Rounded.MenuBook,
                    title = "这篇笔记还没有正文",
                    text = "点右上角的铅笔，或者下面的「编辑笔记」，把想到的先记下来。",
                )
            }
        } else {
            MarkdownView(text = note.content, modifier = Modifier.fillMaxWidth())
        }

        if (note.attachments.isNotEmpty()) {
            Spacer(Modifier.height(18.dp))
            HintText("这篇笔记还有 ${note.attachments.size} 个附件来自旧版本，目前只在备份里保留，不会在这里显示。")
        }

        Spacer(Modifier.height(28.dp))
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            GhostButton(
                text = "删除",
                onClick = onDelete,
                danger = true,
                icon = Icons.Rounded.DeleteOutline,
                modifier = Modifier.weight(1f),
            )
            PrimaryButton(
                text = "编辑笔记",
                onClick = onEdit,
                icon = Icons.Rounded.Edit,
                modifier = Modifier.weight(1f),
            )
        }
        Spacer(Modifier.height(8.dp))
    }
}
