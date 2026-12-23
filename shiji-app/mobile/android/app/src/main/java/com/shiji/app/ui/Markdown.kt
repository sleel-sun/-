package com.shiji.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.shiji.app.ShijiType
import com.shiji.app.shijiColors

private sealed interface MdBlock {
    data class Heading(val level: Int, val text: String) : MdBlock
    data class Paragraph(val text: String) : MdBlock
    data class Bullet(val ordered: Boolean, val index: Int, val text: String) : MdBlock
    data class Quote(val text: String) : MdBlock
    data class Code(val language: String, val text: String) : MdBlock
    object Rule : MdBlock
    object Blank : MdBlock
}

private val orderedRe = Regex("^\\s*(\\d+)[.)、]\\s+(.*)$")
private val bulletRe = Regex("^\\s*[-*+•]\\s+(.*)$")
private val headingRe = Regex("^(#{1,4})\\s+(.*)$")
private val fenceRe = Regex("^```(.*)$")

private fun parseMarkdown(source: String): List<MdBlock> {
    val lines = source.replace("\r\n", "\n").replace('\r', '\n').split('\n')
    val blocks = mutableListOf<MdBlock>()
    val para = StringBuilder()
    fun flushPara() {
        if (para.isNotBlank()) blocks.add(MdBlock.Paragraph(para.toString().trim()))
        para.clear()
    }
    var i = 0
    while (i < lines.size) {
        val raw = lines[i]
        val line = raw.trimEnd()
        if (line.trim().startsWith("```")) {
            flushPara()
            val lang = line.trim().removePrefix("```").trim()
            val code = StringBuilder()
            i++
            while (i < lines.size && !lines[i].trim().startsWith("```")) {
                if (code.isNotEmpty()) code.append('\n')
                code.append(lines[i])
                i++
            }
            blocks.add(MdBlock.Code(lang, code.toString()))
            i++
            continue
        }
        if (line.isBlank()) {
            flushPara()
            if (blocks.lastOrNull() !is MdBlock.Blank) blocks.add(MdBlock.Blank)
            i++
            continue
        }
        val heading = headingRe.matchEntire(line.trim())
        if (heading != null) {
            flushPara()
            blocks.add(MdBlock.Heading(heading.groupValues[1].length, heading.groupValues[2].trim()))
            i++
            continue
        }
        if (Regex("^\\s*([-*_])\\s*\\1\\s*\\1[\\s\\1]*$").matches(line)) {
            flushPara()
            blocks.add(MdBlock.Rule)
            i++
            continue
        }
        if (line.trimStart().startsWith(">")) {
            flushPara()
            val quote = StringBuilder()
            while (i < lines.size && lines[i].trimStart().startsWith(">")) {
                if (quote.isNotEmpty()) quote.append('\n')
                quote.append(lines[i].trimStart().removePrefix(">").trimStart())
                i++
            }
            blocks.add(MdBlock.Quote(quote.toString().trim()))
            continue
        }
        val bullet = bulletRe.matchEntire(line)
        if (bullet != null) {
            flushPara()
            blocks.add(MdBlock.Bullet(false, 0, bullet.groupValues[1].trim()))
            i++
            continue
        }
        val ordered = orderedRe.matchEntire(line)
        if (ordered != null) {
            flushPara()
            blocks.add(MdBlock.Bullet(true, ordered.groupValues[1].toIntOrNull() ?: 1, ordered.groupValues[2].trim()))
            i++
            continue
        }
        if (para.isNotEmpty()) para.append('\n')
        para.append(line.trim())
        i++
    }
    flushPara()
    return blocks
}

/** 行内格式：**粗体**、*斜体*、`代码`，以及裸露的 markdown 链接收敛为「文字 (地址)」。 */
@Composable
fun inlineMarkdown(text: String, color: Color, baseStyle: TextStyle): AnnotatedString {
    val c = shijiColors()
    val linkRe = Regex("\\[([^\\]]+)\\]\\((https?://[^)\\s]+)\\)")
    return remember(text, color, c.isDark) {
        val prepared = linkRe.replace(text) { m -> "${m.groupValues[1]}（${m.groupValues[2]}）" }
        buildAnnotatedString {
            val tokenRe = Regex("(\\*\\*[^*\\n]+\\*\\*|__[^_\\n]+__|`[^`\\n]+`|\\*[^*\\n]+\\*|_[^_\\n]+_)")
            var last = 0
            for (m in tokenRe.findAll(prepared)) {
                if (m.range.first > last) append(prepared.substring(last, m.range.first))
                val token = m.value
                when {
                    token.startsWith("**") || token.startsWith("__") -> withStyle(
                        SpanStyle(fontWeight = FontWeight.Bold, color = color),
                    ) { append(token.drop(2).dropLast(2)) }
                    token.startsWith("`") -> withStyle(
                        SpanStyle(
                            fontFamily = FontFamily.Monospace,
                            fontSize = (baseStyle.fontSize.value * 0.9f).sp,
                            background = c.bgSoft,
                            color = c.ink,
                        ),
                    ) { append(token.drop(1).dropLast(1)) }
                    else -> withStyle(SpanStyle(fontStyle = FontStyle.Italic)) { append(token.drop(1).dropLast(1)) }
                }
                last = m.range.last + 1
            }
            if (last < prepared.length) append(prepared.substring(last))
        }
    }
}

/** 轻量 Markdown 渲染：标题、段落、列表、引用、代码块、分隔线、行内粗体/斜体/行内代码。 */
@Composable
fun MarkdownView(
    text: String,
    modifier: Modifier = Modifier,
    color: Color? = null,
    compact: Boolean = false,
) {
    val c = shijiColors()
    val ink = color ?: c.ink
    val blocks = remember(text) { parseMarkdown(text) }
    val bodySize = if (compact) 13.5f else 14.5f
    val bodyLine = if (compact) 22f else 25f
    val base = MaterialTheme.typography.bodyMedium.copy(fontSize = bodySize.sp, lineHeight = bodyLine.sp)
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(if (compact) 6.dp else 9.dp)) {
        blocks.forEach { block ->
            when (block) {
                is MdBlock.Blank -> Unit
                is MdBlock.Rule -> Box(Modifier.fillMaxWidth().height(1.dp).background(c.line))
                is MdBlock.Heading -> {
                    val size = when (block.level) {
                        1 -> 21f
                        2 -> 18.5f
                        3 -> 16.5f
                        else -> 15f
                    }
                    Text(
                        text = inlineMarkdown(block.text, ink, base),
                        fontFamily = ShijiType.serif,
                        fontWeight = FontWeight.Bold,
                        fontSize = size.sp,
                        lineHeight = (size * 1.35f).sp,
                        color = ink,
                        modifier = Modifier.padding(top = 3.dp),
                    )
                }
                is MdBlock.Paragraph -> Text(
                    text = inlineMarkdown(block.text, ink, base),
                    style = base,
                    color = ink,
                )
                is MdBlock.Bullet -> Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.Top) {
                    Text(
                        text = if (block.ordered) "${block.index}." else "•",
                        style = base,
                        fontWeight = FontWeight.SemiBold,
                        color = c.accent,
                        modifier = Modifier.width(if (block.ordered) 22.dp else 16.dp),
                    )
                    Text(
                        text = inlineMarkdown(block.text, ink, base),
                        style = base,
                        color = ink,
                        modifier = Modifier.weight(1f),
                    )
                }
                is MdBlock.Quote -> Row(Modifier.fillMaxWidth()) {
                    Box(
                        Modifier
                            .width(3.dp)
                            .height(38.dp)
                            .clip(RoundedCornerShape(2.dp))
                            .background(c.accent.copy(alpha = 0.55f)),
                    )
                    Spacer(Modifier.width(10.dp))
                    Text(
                        text = inlineMarkdown(block.text, ink, base),
                        style = base.copy(fontStyle = FontStyle.Italic),
                        color = c.inkSoft,
                        modifier = Modifier.weight(1f),
                    )
                }
                is MdBlock.Code -> Box(
                    Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(12.dp))
                        .background(c.bgSoft)
                        .padding(horizontal = 12.dp, vertical = 10.dp),
                ) {
                    Column {
                        if (block.language.isNotBlank()) {
                            Text(
                                block.language.uppercase(),
                                fontSize = 9.5.sp,
                                letterSpacing = 1.sp,
                                fontWeight = FontWeight.SemiBold,
                                color = c.muted2,
                                modifier = Modifier.padding(bottom = 5.dp),
                            )
                        }
                        Text(
                            text = block.text,
                            fontFamily = FontFamily.Monospace,
                            fontSize = 12.sp,
                            lineHeight = 19.sp,
                            color = c.ink,
                        )
                    }
                }
            }
        }
    }
}
