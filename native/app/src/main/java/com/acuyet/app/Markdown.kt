package com.acuyet.app

import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

private fun inline(s: String, codeBg: Color): AnnotatedString = buildAnnotatedString {
    var i = 0
    while (i < s.length) {
        if (s.startsWith("**", i)) {
            val end = s.indexOf("**", i + 2)
            if (end > 0) {
                withStyle(SpanStyle(fontWeight = FontWeight.Bold)) { append(s.substring(i + 2, end)) }
                i = end + 2
                continue
            }
        }
        if (s[i] == '`') {
            val end = s.indexOf('`', i + 1)
            if (end > 0) {
                withStyle(SpanStyle(fontFamily = FontFamily.Monospace, background = codeBg)) {
                    append(s.substring(i + 1, end))
                }
                i = end + 1
                continue
            }
        }
        append(s[i])
        i++
    }
}

/** Small markdown subset: code blocks, headings, bullets, **bold**, `code`. */
@Composable
fun Markdown(text: String) {
    val codeBg = MaterialTheme.colorScheme.surfaceVariant
    val parts = remember(text) { text.split("```") }
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        parts.forEachIndexed { idx, part ->
            if (idx % 2 == 1) {
                val code = part.substringAfter('\n', part).trimEnd()
                Box(
                    Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(10.dp))
                        .background(codeBg)
                        .horizontalScroll(rememberScrollState())
                        .padding(12.dp)
                ) {
                    Text(code, fontFamily = FontFamily.Monospace, fontSize = 13.sp)
                }
            } else {
                part.lines().forEach { raw ->
                    val line = raw.trimEnd()
                    when {
                        line.isBlank() -> {}
                        line.startsWith("#") -> Text(
                            inline(line.trimStart('#').trim(), codeBg),
                            fontWeight = FontWeight.SemiBold,
                            fontSize = 18.sp,
                            modifier = Modifier.padding(top = 6.dp)
                        )
                        line.trimStart().startsWith("- ") || line.trimStart().startsWith("* ") ->
                            Text(
                                inline("\u2022 " + line.trimStart().drop(2), codeBg),
                                style = MaterialTheme.typography.bodyLarge
                            )
                        else -> Text(inline(line, codeBg), style = MaterialTheme.typography.bodyLarge)
                    }
                }
            }
        }
    }
}
