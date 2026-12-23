package com.shiji.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.MenuBook
import androidx.compose.material.icons.rounded.PushPin
import androidx.compose.material.icons.rounded.SearchOff
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.shiji.app.AppState
import com.shiji.app.AppStore
import com.shiji.app.Note
import com.shiji.app.Project
import com.shiji.app.noteCollectionLabel
import com.shiji.app.noteExcerpt
import com.shiji.app.noteWordCount
import com.shiji.app.shijiColors
import java.text.Collator
import java.util.Locale

/**
 * 知识：搜索 + 栏目 chips + 标签 chips + 排序（最近更新 / 最近创建 / 标题），置顶优先。
 * 栏目与标签互斥筛选；点卡片进详情，底部的置顶/编辑/删除直接生效。
 */
@Composable
fun KnowledgeScreen(
    state: AppState,
    store: AppStore,
    onNewNote: () -> Unit,
    onOpenNote: (String) -> Unit,
    onEditNote: (String) -> Unit,
) {
    val context = LocalContext.current
    val c = shijiColors()
    val notes = state.notes
    val collator = remember { Collator.getInstance(Locale.CHINA) }

    var query by remember { mutableStateOf("") }
    var collection by remember { mutableStateOf("all") }
    var tag by remember { mutableStateOf("") }
    var sort by remember { mutableStateOf("updated") }
    var pendingDelete by remember { mutableStateOf<Note?>(null) }

    val collections = remember(notes) {
        notes.groupingBy { noteCollectionLabel(it) }.eachCount().toList()
            .sortedWith(
                compareByDescending<Pair<String, Int>> { it.second }
                    .thenComparator { a, b -> collator.compare(a.first, b.first) },
            )
    }
    val tags = remember(notes) {
        notes.flatMap { it.tags }.groupingBy { it }.eachCount().toList()
            .sortedWith(
                compareByDescending<Pair<String, Int>> { it.second }
                    .thenComparator { a, b -> collator.compare(a.first, b.first) },
            )
    }

    // 删除/改栏目后，若当前筛选值已不存在就回落到「全部」
    LaunchedEffect(collections, tags) {
        if (collection != "all" && collections.none { it.first == collection }) collection = "all"
        if (tag.isNotEmpty() && tags.none { it.first == tag }) tag = ""
    }

    val queryNorm = query.trim().lowercase(Locale.getDefault())
    val filtered = remember(notes, queryNorm, collection, tag) {
        notes.filter { note ->
            val hitCollection = collection == "all" || noteCollectionLabel(note) == collection
            val hitTag = tag.isEmpty() || note.tags.contains(tag)
            val haystack = buildString {
                append(note.title).append('\n')
                append(note.content).append('\n')
                append(noteCollectionLabel(note)).append('\n')
                note.tags.forEach { append('#').append(it).append(' ') }
            }.lowercase(Locale.getDefault())
            hitCollection && hitTag && (queryNorm.isEmpty() || haystack.contains(queryNorm))
        }
    }
    val visible = remember(filtered, sort) {
        when (sort) {
            "created" -> filtered.sortedWith(
                compareByDescending<Note> { it.pinned }
                    .thenByDescending { it.createdAt }
                    .thenByDescending { it.updatedAt },
            )

            "title" -> filtered.sortedWith(
                compareByDescending<Note> { it.pinned }
                    .thenComparator { a, b -> collator.compare(a.title, b.title) },
            )

            else -> filtered.sortedWith(
                compareByDescending<Note> { it.pinned }
                    .thenByDescending { it.updatedAt }
                    .thenByDescending { it.createdAt },
            )
        }
    }
    val hasFilter = query.isNotBlank() || collection != "all" || tag.isNotEmpty()
    val projectById = remember(state.projects) { state.projects.associateBy { it.id } }

    fun clearFilters() {
        query = ""
        collection = "all"
        tag = ""
    }

    LazyColumn(contentPadding = ContentPadding()) {
        item("header") {
            ScreenHeader(
                kicker = "知识库 · ${notes.size} 篇笔记",
                title = "知识",
                subtitle = if (notes.isEmpty()) {
                    "把想法、摘录和复盘收进同一个地方，慢慢长成自己的方法。"
                } else {
                    "已写下 ${noteWordCountTotal(notes)} 字，最近更新于 ${latestNoteLabel(notes)}。"
                },
                trailing = {
                    CircleIconButton(
                        icon = Icons.Rounded.Add,
                        contentDescription = "新建笔记",
                        onClick = onNewNote,
                        tint = c.primaryInk,
                        background = c.primary,
                    )
                },
            )
        }
        item("search") {
            ShijiSearchField(
                value = query,
                onValueChange = { query = it },
                placeholder = "搜索标题、正文、栏目或标签",
            )
            Spacer(Modifier.height(12.dp))
        }
        item("collections") {
            ChipFlow {
                ChoiceChip(
                    text = "全部",
                    selected = collection == "all",
                    onClick = { collection = "all" },
                    count = notes.size,
                )
                collections.forEach { (name, count) ->
                    ChoiceChip(
                        text = name,
                        selected = collection == name,
                        onClick = {
                            if (collection == name) {
                                collection = "all"
                            } else {
                                collection = name
                                tag = ""
                            }
                        },
                        count = count,
                    )
                }
            }
            if (tags.isNotEmpty()) {
                Spacer(Modifier.height(8.dp))
                Row(verticalAlignment = Alignment.Top) {
                    Text(
                        "标签",
                        fontSize = 11.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = c.muted2,
                        modifier = Modifier.padding(top = 9.dp, end = 8.dp),
                    )
                    ChipFlow(Modifier.weight(1f)) {
                        ChoiceChip(
                            text = "全部标签",
                            selected = tag.isEmpty(),
                            onClick = { tag = "" },
                            tonal = true,
                        )
                        tags.forEach { (name, count) ->
                            ChoiceChip(
                                text = "#$name",
                                selected = tag == name,
                                onClick = {
                                    if (tag == name) {
                                        tag = ""
                                    } else {
                                        tag = name
                                        collection = "all"
                                    }
                                },
                                count = count,
                                tonal = true,
                            )
                        }
                    }
                }
            }
            Spacer(Modifier.height(14.dp))
        }
        item("sort") {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    text = if (hasFilter) "筛出 ${visible.size} 篇" else "共 ${notes.size} 篇",
                    fontSize = 12.5.sp,
                    color = c.muted,
                    fontWeight = FontWeight.Medium,
                )
                Spacer(Modifier.weight(1f))
                if (hasFilter) {
                    TextAction(text = "清除筛选", onClick = { clearFilters() })
                }
            }
            Spacer(Modifier.height(8.dp))
            SegmentedControl(
                options = listOf("updated" to "最近更新", "created" to "最近创建", "title" to "标题排序"),
                selected = sort,
                onSelect = { sort = it },
            )
            Spacer(Modifier.height(14.dp))
        }

        if (notes.isEmpty()) {
            item("empty") {
                SectionCard(Modifier.fillMaxWidth()) {
                    EmptyState(
                        icon = Icons.Rounded.MenuBook,
                        title = "知识库还是空的",
                        text = "先写一篇笔记：可以是一个想法、一段摘录，或者一份清单。",
                    )
                    PrimaryButton(
                        text = "写第一篇笔记",
                        onClick = onNewNote,
                        icon = Icons.Rounded.Add,
                        modifier = Modifier.fillMaxWidth(),
                    )
                }
            }
        } else if (visible.isEmpty()) {
            item("empty-filtered") {
                SectionCard(Modifier.fillMaxWidth()) {
                    EmptyState(
                        icon = Icons.Rounded.SearchOff,
                        title = "没有匹配的笔记",
                        text = if (collection != "all" || tag.isNotEmpty()) {
                            "当前栏目或标签下还没有内容，换个筛选，或清除后再看看。"
                        } else {
                            "换个关键词，或清除筛选后再看看。"
                        },
                    )
                    if (hasFilter) {
                        GhostButton(
                            text = "清除筛选",
                            onClick = { clearFilters() },
                            modifier = Modifier.fillMaxWidth(),
                        )
                    }
                }
            }
        } else {
            items(visible, key = { it.id }) { note ->
                NoteCard(
                    note = note,
                    project = note.projectId.takeIf { it.isNotBlank() }?.let { projectById[it] },
                    activeTag = tag,
                    onOpen = { onOpenNote(note.id) },
                    onEdit = { onEditNote(note.id) },
                    onTagClick = { picked ->
                        if (tag == picked) {
                            tag = ""
                        } else {
                            tag = picked
                            collection = "all"
                        }
                    },
                    onTogglePin = {
                        store.update { current ->
                            current.copy(
                                notes = current.notes.map { item ->
                                    if (item.id == note.id) item.copy(pinned = !note.pinned) else item
                                },
                            )
                        }
                        toast(context, if (note.pinned) "已取消置顶「${note.title}」" else "已置顶「${note.title}」")
                    },
                    onDelete = { pendingDelete = note },
                )
                Spacer(Modifier.height(12.dp))
            }
            item("list-end") { Spacer(Modifier.height(4.dp)) }
        }
    }

    val target = pendingDelete
    if (target != null) {
        ConfirmDialog(
            title = "删除笔记？",
            text = "「${target.title}」将被永久删除，操作无法撤销。",
            confirmText = "删除",
            onConfirm = {
                pendingDelete = null
                store.deleteNote(target.id)
                toast(context, "笔记已删除")
            },
            onDismiss = { pendingDelete = null },
        )
    }
}

@Composable
private fun NoteCard(
    note: Note,
    project: Project?,
    activeTag: String,
    onOpen: () -> Unit,
    onEdit: () -> Unit,
    onTagClick: (String) -> Unit,
    onTogglePin: () -> Unit,
    onDelete: () -> Unit,
) {
    val c = shijiColors()
    val excerpt = noteExcerpt(note, 120).ifBlank { "还没有正文" }
    SectionCard(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(18.dp))
            .clickable(onClick = onOpen),
        padding = PaddingValues(16.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                text = noteCollectionLabel(note),
                fontSize = 11.sp,
                fontWeight = FontWeight.SemiBold,
                color = c.accent,
                letterSpacing = 0.6.sp,
                maxLines = 1,
            )
            if (note.pinned) {
                Spacer(Modifier.width(8.dp))
                Icon(
                    Icons.Rounded.PushPin,
                    contentDescription = null,
                    tint = c.accent,
                    modifier = Modifier.size(13.dp),
                )
                Spacer(Modifier.width(3.dp))
                Text("置顶", fontSize = 11.sp, fontWeight = FontWeight.SemiBold, color = c.accent)
            }
            Spacer(Modifier.weight(1f))
            if (project != null) {
                Box(Modifier.size(7.dp).clip(CircleShape).background(projectColor(project.color)))
                Spacer(Modifier.width(5.dp))
                Text(
                    project.name,
                    fontSize = 11.sp,
                    color = c.muted,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.padding(start = 0.dp),
                )
            } else if (note.projectId.isNotBlank()) {
                Text("原项目已移除", fontSize = 11.sp, color = c.muted2)
            }
        }
        Spacer(Modifier.height(9.dp))
        Text(
            text = note.title,
            fontFamily = com.shiji.app.ShijiType.serif,
            fontSize = 19.sp,
            lineHeight = 27.sp,
            fontWeight = FontWeight.SemiBold,
            color = c.ink,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis,
        )
        Spacer(Modifier.height(6.dp))
        Text(
            text = excerpt,
            fontSize = 13.5.sp,
            lineHeight = 21.sp,
            color = if (note.content.isBlank()) c.muted2 else c.inkSoft,
            maxLines = 3,
            overflow = TextOverflow.Ellipsis,
        )
        if (note.tags.isNotEmpty()) {
            Spacer(Modifier.height(10.dp))
            ChipFlow {
                note.tags.take(6).forEach { item ->
                    ChoiceChip(
                        text = "#$item",
                        selected = activeTag == item,
                        onClick = { onTagClick(item) },
                        tonal = true,
                    )
                }
                if (note.tags.size > 6) {
                    Text(
                        "+${note.tags.size - 6}",
                        fontSize = 11.sp,
                        color = c.muted2,
                        modifier = Modifier.padding(top = 7.dp, start = 2.dp),
                    )
                }
            }
        }
        Spacer(Modifier.height(12.dp))
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                text = "${noteWordCount(note)} 字 · 更新于 ${noteTimeLabel(note.updatedAt)}",
                fontSize = 11.sp,
                color = c.muted2,
                modifier = Modifier.weight(1f),
            )
            TextAction(
                text = if (note.pinned) "取消置顶" else "置顶",
                onClick = onTogglePin,
            )
            Spacer(Modifier.width(13.dp))
            TextAction(text = "编辑", onClick = onEdit)
            Spacer(Modifier.width(13.dp))
            TextAction(text = "删除", onClick = onDelete, color = c.red)
        }
    }
}

private fun noteWordCountTotal(notes: List<Note>): Int = notes.sumOf { noteWordCount(it) }

private fun latestNoteLabel(notes: List<Note>): String {
    val latest = notes.maxOfOrNull { it.updatedAt } ?: return "刚刚"
    return noteTimeLabel(latest).removePrefix("更新于 ")
}
