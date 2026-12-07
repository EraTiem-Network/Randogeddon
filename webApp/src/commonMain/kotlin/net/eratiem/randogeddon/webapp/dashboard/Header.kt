package net.eratiem.randogeddon.webapp.dashboard

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.selection.DisableSelection
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Popup
import net.eratiem.randogeddon.shared.LogicStatus
import net.eratiem.randogeddon.shared.SessionEntry
import net.eratiem.randogeddon.shared.Summary
import net.eratiem.randogeddon.shared.ThemeMode
import net.eratiem.randogeddon.shared.i18n.Texts
import net.eratiem.randogeddon.shared.i18n.decimal
import net.eratiem.randogeddon.shared.i18n.number
import net.eratiem.randogeddon.webapp.app.LocalFontChange
import net.eratiem.randogeddon.webapp.app.LocalFonts
import net.eratiem.randogeddon.webapp.app.LocalTexts
import net.eratiem.randogeddon.webapp.app.inChange
import net.eratiem.randogeddon.webapp.ui.Dot
import net.eratiem.randogeddon.webapp.ui.Icon
import net.eratiem.randogeddon.webapp.ui.IconButton
import net.eratiem.randogeddon.webapp.ui.LocalFocusColor
import net.eratiem.randogeddon.webapp.ui.LocalPalette
import net.eratiem.randogeddon.webapp.ui.Logo
import net.eratiem.randogeddon.webapp.ui.SearchableSelect
import net.eratiem.randogeddon.webapp.ui.Selectable
import net.eratiem.randogeddon.webapp.ui.Themes
import net.eratiem.randogeddon.webapp.ui.Tip
import net.eratiem.randogeddon.webapp.ui.Txt
import net.eratiem.randogeddon.webapp.ui.Working
import net.eratiem.randogeddon.webapp.ui.card
import net.eratiem.randogeddon.webapp.ui.focusRing
import net.eratiem.randogeddon.webapp.ui.hand

/**
 * Randogeddon's mark ([Logo]) and "RANDOGEDDON" in the brand's gradient beside it, one row centred above the top card;
 * the mark about as tall as the letters' line (both grow with the heading font's scale). Where the row is wider than
 * the page (a phone), the mark and the word shrink together until it fits ([ShrinkToFit]). [onHome]: a click (or
 * Enter) on either goes to the main page.
 */
@Composable
internal fun Headline(onHome: (() -> Unit)? = null) {
  val p = LocalPalette.current
  val fonts = LocalFonts.current
  Box(Modifier.fillMaxWidth().padding(top = 4.dp), contentAlignment = Alignment.Center) {
    val change = LocalFontChange.current
    val interaction = remember { MutableInteractionSource() }
    // The click and the focus ring take the mark and the word together; the word is what is read
    ShrinkToFit(
      if (onHome != null) {
        Modifier.focusRing(RoundedCornerShape(10.dp)).hand()
          .clickable(interaction, indication = null, role = Role.Button, onClick = onHome)
      } else Modifier,
    ) {
      Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Logo(44.dp * fonts.headingScale)
        BasicText(
          // Its letters change with the page's when the font does
          AnnotatedString("RANDOGEDDON").let { if (change != null) it.inChange(change, heading = true, 34.sp) else it },
          style = TextStyle(
            brush = Brush.linearGradient(listOf(p.brandStart, p.brandEnd)),
            fontSize = 34.sp * fonts.headingScale, fontWeight = FontWeight.Black, letterSpacing = 6.sp,
            textAlign = TextAlign.Center, fontFamily = fonts.heading,
            shadow = Shadow(p.brandEnd.copy(alpha = if (p.dark) 0.55f else 0.3f), Offset(0f, 4f), blurRadius = 18f),
          ),
          softWrap = false, maxLines = 1,
        )
      }
    }
  }
}

/**
 * [content] (one element) at its own size where it fits the width it is given; where it doesn't, drawn smaller as a
 * whole (letters, spacing and pictures alike, still sharp: only the drawing is scaled) until it does, and taking only
 * that smaller space. What [modifier] adds (a click, a focus ring) covers the shrunk size.
 */
@Composable
private fun ShrinkToFit(modifier: Modifier = Modifier, content: @Composable () -> Unit) {
  Layout(content, modifier) { measurables, constraints ->
    // At its own width, however wide that is
    val placeable = measurables.first().measure(constraints.copy(minWidth = 0, maxWidth = Constraints.Infinity, minHeight = 0))
    val fit = if (constraints.hasBoundedWidth && placeable.width > constraints.maxWidth) {
      constraints.maxWidth.toFloat() / placeable.width
    } else 1f
    layout(
      (placeable.width * fit).toInt().coerceIn(constraints.minWidth, constraints.maxWidth),
      (placeable.height * fit).toInt().coerceIn(constraints.minHeight, constraints.maxHeight),
    ) {
      if (fit < 1f) placeable.placeWithLayer(0, 0) {
        scaleX = fit
        scaleY = fit
        transformOrigin = TransformOrigin(0f, 0f)
      } else placeable.place(0, 0)
    }
  }
}

/**
 * The gradient card on top: the session (its ID, a switch to the user's others), seed, overall progress and the
 * connection state. [stacked] (a phone): the session, its info, the pill and buttons, and the bar each on their own
 * line.
 */
@Composable
internal fun Hero(
  summary: Summary?,
  streamOpen: Boolean,
  /** For the switch in the heading: the sessions, the one shown ([shown]; `null`: none), and the sessions' page. */
  sessions: List<SessionEntry>,
  shown: String?,
  onSession: (String) -> Unit,
  onAllSessions: () -> Unit,
  onToggleTheme: () -> Unit,
  feedVisible: Boolean,
  /** `null`: no feed on this page, no button. */
  onToggleFeed: (() -> Unit)?,
  onLogout: () -> Unit,
  /** The user's account; [settingsOpen] while it is shown. */
  onSettings: () -> Unit,
  settingsOpen: Boolean,
  /** The panel: the sessions the user manages (Administrators: every session), a new session. */
  onAdmin: (() -> Unit)?,
  adminOpen: Boolean,
  /** A bubble at the panel's button: a new session starts there. */
  newSessionHint: Boolean,
  stacked: Boolean,
) {
  val p = LocalPalette.current
  val t = LocalTexts.current
  // Light: on the full gradient; dark: on a dark card with the gradient's glow
  val onHero = if (p.dark) p.text else p.onBrand
  val live = streamOpen && summary?.connected == true
  // Light: the full gradient. Dark: a dark card with a gradient glow, so the page stays dark
  val heroBackground = if (p.dark) {
    Brush.linearGradient(listOf(p.brandStart.copy(alpha = 0.30f), p.brandEnd.copy(alpha = 0.34f)))
  } else {
    Brush.linearGradient(listOf(p.brandStart, p.brandEnd))
  }
  // A text selection begun in it stays in it; the focus ring in the colour of its texts: the accent is its background
  Selectable(Modifier.fillMaxWidth()) {
    CompositionLocalProvider(LocalFocusColor provides onHero) {
    Column(
      Modifier.fillMaxWidth().card(p, RoundedCornerShape(20.dp), color = if (p.dark) p.panel else Color.Transparent)
        .background(heroBackground)
        .padding(horizontal = 20.dp, vertical = 18.dp)
    ) {
      val heading: @Composable (Modifier) -> Unit = { modifier ->
        Column(modifier) {
          when {
            // The session's ID is the heading and its switch; "All sessions" goes to the sessions' page. Someone with
            // a single session of their own (besides one an Administrator only watches) has none: its ID alone
            sessions.count { it.myRole != null } > 1 -> SearchableSelect(
              listOf(Triple<String?, String, String>(null, t.frame.allSessions, "")) +
                sessions.map { Triple<String?, String, String>(it.id, it.id, sessionLine(t, it)) },
              shown, { id -> if (id == null) onAllSessions() else onSession(id) },
              chip = false, heading = 24.sp, headingColor = onHero, placeholder = t.frame.pickASession,
            )
            sessions.isNotEmpty() -> Txt(shown ?: t.frame.pickASession, size = 24.sp, weight = FontWeight.Bold, color = onHero)
            else -> Txt(shown ?: t.frame.noSession, size = 24.sp, weight = FontWeight.Bold, color = onHero)
          }
          val meta = listOfNotNull(
            summary?.seedName?.let { t.frame.seed(it) },
            summary?.serverVersion?.let { t.frame.archipelago(it) },
            summary?.let { t.frame.hintMode(it.hintSettings.pointHints, it.hintSettings.costPercent, it.hintSettings.autoHints) },
          ).ifEmpty {
            when {
              shown != null -> listOf(t.frame.connecting)
              // No session at all: the heading says it, nothing more
              sessions.isEmpty() -> emptyList()
              else -> listOf(t.frame.pickOneOfYourSessions)
            }
          }
          // A phone: one line each
          (if (stacked) meta else listOf(meta.joinToString("  ·  "))).forEach {
            Txt(it, size = 12.5.sp, color = onHero.copy(alpha = 0.85f))
          }
        }
      }
      val controls: @Composable () -> Unit = {
        // Its spoiler log still being completed after the seed: a pill with a working symbol, what that means on hover
        if (summary != null && summary.finishedAt == null && summary.spoilerCompleting) Tip(t.frame.spoilerCompletingTip) {
          Row(
            Modifier.height(34.dp).clip(CircleShape).background(onHero.copy(alpha = 0.2f)).padding(horizontal = 12.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp),
          ) {
            Working(onHero)
            Txt(t.frame.spoilerCompleting, size = 12.5.sp, color = onHero, weight = FontWeight.SemiBold, maxLines = 1)
          }
        }
        // The game server's state, as tall as the buttons next to it: only with a session that has one (not finished)
        if (summary != null && summary.finishedAt == null) Row(
          Modifier.height(34.dp).clip(CircleShape).background(onHero.copy(alpha = 0.2f)).padding(horizontal = 12.dp),
          verticalAlignment = Alignment.CenterVertically,
          horizontalArrangement = Arrangement.spacedBy(6.dp),
        ) {
          Dot(if (live) p.liveDot else p.offlineDot)
          // What it is and its state: the dot alone doesn't say which of the two pills this is
          val state = when {
            !streamOpen -> t.dashboard.pillReconnecting
            summary.connected -> t.dashboard.pillLive
            summary.serverAsleep -> t.dashboard.pillAsleep
            else -> t.dashboard.pillOffline
          }
          Txt(t.dashboard.statusPill(t.dashboard.gameServer, state), size = 12.5.sp, color = onHero, weight = FontWeight.SemiBold, maxLines = 1)
        }
        // Its logic (the available checks), beside it: its state as a dot (a working symbol while it is built)
        val logic = summary?.logic
        if (summary != null && summary.finishedAt == null && logic != null) Tip(t.dashboard.logicTip(logic.status)) {
          Row(
            Modifier.height(34.dp).clip(CircleShape).background(onHero.copy(alpha = 0.2f)).padding(horizontal = 12.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp),
          ) {
            when (logic.status) {
              LogicStatus.STARTING -> Working(onHero)
              LogicStatus.RUNNING -> Dot(p.liveDot)
              LogicStatus.STOPPED -> Dot(p.offlineDot)
              LogicStatus.FAILED -> Dot(p.trap)
            }
            Txt(
              t.dashboard.statusPill(t.dashboard.logic, t.dashboard.logicShort(logic.status)),
              size = 12.5.sp, color = onHero, weight = FontWeight.SemiBold, maxLines = 1,
            )
          }
        }
        // Shows / hides the live feed; brighter while it is shown
        if (onToggleFeed != null) IconButton(onToggleFeed, Icon.FEED, tint = onHero,
          background = onHero.copy(alpha = if (feedVisible) 0.32f else 0.12f), label = if (feedVisible) t.feed.hide else t.feed.show)
        // The mode it is in: light, dark, automatic
        val modeIcon = when (Themes.mode) {
          ThemeMode.LIGHT -> Icon.SUN
          ThemeMode.DARK -> Icon.MOON
          ThemeMode.AUTO -> Icon.THEME
        }
        IconButton(onToggleTheme, modeIcon, tint = onHero, background = onHero.copy(alpha = 0.2f),
          label = "${t.account.modeLabel}: ${t.account.mode(Themes.mode)}")
        // Brighter while the admin panel is open
        if (onAdmin != null) Box {
          IconButton(onAdmin, Icon.ADMIN, tint = onHero, background = onHero.copy(alpha = if (adminOpen) 0.32f else 0.12f),
            label = t.panel.title)
          // Below the card, pointing up at the button; a window of its own, so it lies over the page there
          if (newSessionHint) Popup(
            alignment = Alignment.TopCenter, offset = IntOffset(0, with(LocalDensity.current) { 56.dp.roundToPx() }),
          ) {
            DisableSelection { Bubble(t.frame.newSessionQuestion, onAdmin) }
          }
        }
        // The user's account; brighter while it is open
        IconButton(onSettings, Icon.USER, tint = onHero,
          background = onHero.copy(alpha = if (settingsOpen) 0.32f else 0.12f), label = t.account.yourAccount)
        IconButton(onLogout, Icon.LOGOUT, tint = onHero, background = onHero.copy(alpha = 0.2f), label = t.common.logOut)
      }
      if (stacked) {
        heading(Modifier)
        Spacer(Modifier.height(12.dp))
        // Onto a second line where they don't fit (a phone)
        FlowRow(
          horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp),
          itemVerticalAlignment = Alignment.CenterVertically,
        ) { controls() }
      } else {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
          heading(Modifier.weight(1f))
          controls()
        }
      }
      if (summary != null) {
        val totals = summary.totals
        Spacer(Modifier.height(16.dp))
        Row(verticalAlignment = Alignment.Bottom) {
          Txt("${t.decimal(totals.percent)}%", size = 34.sp, weight = FontWeight.Bold, color = onHero)
          Txt(
            "  " + t.frame.ofChecksDone(t.number(totals.checked), t.number(totals.total)), size = 13.sp, color = onHero.copy(alpha = 0.85f),
            modifier = Modifier.padding(bottom = 7.dp),
          )
        }
        Box(Modifier.fillMaxWidth().height(10.dp).clip(CircleShape).background(onHero.copy(alpha = 0.25f))) {
          if (totals.percent > 0) {
            Box(
              Modifier.fillMaxWidth((totals.percent / 100).toFloat()).height(10.dp).clip(CircleShape)
                .background(if (p.dark) p.brand else SolidColor(onHero))
            )
          }
        }
      }
    }
    }
  }
}

/** A speech bubble pointing up at what is above it; a click does [onClick] (what the thing it points at does). */
@Composable
private fun Bubble(text: String, onClick: () -> Unit) {
  val p = LocalPalette.current
  Column(
    Modifier.focusRing(RoundedCornerShape(10.dp)).hand().clickable(role = Role.Button, onClick = onClick),
    horizontalAlignment = Alignment.CenterHorizontally,
  ) {
    Canvas(Modifier.size(16.dp, 8.dp)) {
      drawPath(
        Path().apply { moveTo(size.width / 2, 0f); lineTo(size.width, size.height); lineTo(0f, size.height); close() },
        p.accent,
      )
    }
    Txt(
      text, size = 13.sp, weight = FontWeight.SemiBold, color = p.onBrand, maxLines = 1,
      modifier = Modifier.clip(RoundedCornerShape(10.dp)).background(p.accent).padding(horizontal = 12.dp, vertical = 7.dp),
    )
  }
}

/** A session in the hero's switch: how it stands, how far it got, the user's slots. */
private fun sessionLine(t: Texts, session: SessionEntry): String = listOfNotNull(
  t.sessions.status(session.status),
  "${t.decimal(session.percent)}%",
  session.mySlots.takeIf { it.isNotEmpty() }?.joinToString(", "),
).joinToString(" · ")

/** A notice under the top card; a text selection begun in it stays in it. */
@Composable
internal fun Banner(text: String) {
  val p = LocalPalette.current
  Selectable(Modifier.fillMaxWidth()) {
    Txt(
      text, size = 13.sp,
      modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).background(p.warn.copy(alpha = 0.15f))
        .padding(horizontal = 14.dp, vertical = 10.dp),
    )
  }
}
