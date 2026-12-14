package net.eratiem.randogeddon.database

import java.time.Instant
import kotlin.uuid.Uuid
import org.jetbrains.exposed.v1.core.Column
import org.jetbrains.exposed.v1.core.ResultRow
import org.jetbrains.exposed.v1.core.SortOrder
import org.jetbrains.exposed.v1.core.and
import org.jetbrains.exposed.v1.core.eq
import org.jetbrains.exposed.v1.core.inList
import org.jetbrains.exposed.v1.core.isNotNull
import org.jetbrains.exposed.v1.core.isNull
import org.jetbrains.exposed.v1.core.notInList
import org.jetbrains.exposed.v1.core.or
import org.jetbrains.exposed.v1.jdbc.Query
import org.jetbrains.exposed.v1.jdbc.batchInsert
import org.jetbrains.exposed.v1.jdbc.deleteWhere
import org.jetbrains.exposed.v1.jdbc.insert
import org.jetbrains.exposed.v1.jdbc.insertIgnore
import org.jetbrains.exposed.v1.jdbc.select
import org.jetbrains.exposed.v1.jdbc.selectAll
import org.jetbrains.exposed.v1.jdbc.update

/** How long a seed's game server has run: [runTimeMs] up to [countedUntil], which is `null` while it isn't running. */
data class SessionTime(val runTimeMs: Long, val countedUntil: Instant?)

/**
 * The running time of each seed's game server, kept by the gateway: [started] when MultiServer accepts clients,
 * [tick] while it runs, [stopped] when it ends. Times it was stopped don't count.
 */
class SessionTimeStore(private val db: RandogeddonDatabase) {
  /** Nothing for a seed that is no session (any more): a session is made by the admin panel (or the host's CLI). */
  suspend fun started(seedName: String, now: Instant = Instant.now()) = db.query {
    SessionsTable.update({ SessionsTable.seedName eq seedName }) { it[countedUntil] = now }
    Unit
  }

  /**
   * Adds the time since the last count; [running] = false ends the count. With the session's row locked from the read
   * to the write: a tick and the stop at the same moment count one after the other, and the stop is the last word.
   */
  suspend fun tick(seedName: String, now: Instant = Instant.now(), running: Boolean = true) = db.query {
    val row = SessionsTable.select(SessionsTable.runTimeMs, SessionsTable.countedUntil)
      .where { SessionsTable.seedName eq seedName }.forUpdate().singleOrNull() ?: return@query
    val since = row[SessionsTable.countedUntil] ?: return@query
    val added = (now.toEpochMilli() - since.toEpochMilli()).coerceAtLeast(0)
    SessionsTable.update({ SessionsTable.seedName eq seedName }) {
      it[runTimeMs] = row[SessionsTable.runTimeMs] + added
      it[countedUntil] = if (running) now else null
    }
    Unit
  }

  suspend fun stopped(seedName: String, now: Instant = Instant.now()) = tick(seedName, now, running = false)

  /**
   * After the gateway itself ended without counting (killed): what was counted stays, the open stretch is dropped,
   * since nobody knows how long the server really ran after the last count.
   */
  suspend fun dropOpenCounts() = db.query {
    SessionsTable.update({ SessionsTable.countedUntil.isNotNull() }) { it[countedUntil] = null }
    Unit
  }

  suspend fun of(seedName: String): SessionTime? = db.query {
    SessionsTable.select(SessionsTable.runTimeMs, SessionsTable.countedUntil).where { SessionsTable.seedName eq seedName }
      .singleOrNull()?.let(::time)
  }

  /** Every seed's time, by its name, in one read (the tracker's refresh of all sessions). */
  suspend fun all(): Map<String, SessionTime> = db.query {
    SessionsTable.select(SessionsTable.seedName, SessionsTable.runTimeMs, SessionsTable.countedUntil)
      .associate { it[SessionsTable.seedName] to time(it) }
  }

  private fun time(row: ResultRow) = SessionTime(row[SessionsTable.runTimeMs], row[SessionsTable.countedUntil])
}

/**
 * A session as the admin panel set it up: the Archipelago version, the options (JSON), and which users play which
 * world ([worlds]: slot name -> the names they have in this session, both by name; [members]: user
 * ID -> that name; [deleted]: the members whose account is deleted; [roles]: who else has a role in it).
 */
data class SessionSetup(
  val seedName: String,
  val apVersion: String?,
  val options: String?,
  val createdAt: Instant,
  val worlds: Map<String, List<String>>,
  val members: Map<Uuid, String> = emptyMap(),
  val deleted: Set<Uuid> = emptySet(),
  val roles: Map<Uuid, SessionRoleEntry> = emptyMap(),
  /** Its hosted slots: games that run as a server of their own, played by no account. */
  val hosted: Set<String> = emptySet(),
  /** Who created it: it counts towards their limit while it runs. `null`: nobody known. */
  val createdBy: Uuid? = null,
  /** Its game server keeps running without players (else it sleeps when idle). */
  val keepRunning: Boolean = false,
  /** Of its hosted slots, the Minecraft Dig ones whose server Randogeddon runs itself (through the bridge's tunnel). */
  val direct: Set<String> = emptySet(),
  /**
   * Its slots open to all of its players: played by every one of them, or for a hosted one, theirs to join (a hosted
   * slot not open goes to the players [worlds] names for it).
   */
  val open: Set<String> = emptySet(),
)

/**
 * What decides whether a session's game server may sleep: [keepRunning], and its [hosted] slots (they don't count);
 * and of them, the [direct] ones, whose Minecraft server the gateway runs.
 */
data class IdleRules(val keepRunning: Boolean, val hosted: Set<String>, val direct: Set<String> = emptySet())

/** Someone's role in a session besides playing: `manager`, `support` or `watcher`, with their name in it. */
data class SessionRoleEntry(val role: String, val name: String, val deleted: Boolean = false, val block: Block? = null) {
  /** They can't act for the session at [now]: their account is gone, or an Administrator keeps it out. */
  fun unavailable(now: Instant = Instant.now()): Boolean = deleted || block?.holds(now) == true
}

/**
 * What an invited account is called in a session until its person signs up (then their own name, see
 * `nameInRunningSessions`): the name suggested for it, else `Invited-` and its ID's start; nothing of its address.
 */
fun invitedName(id: Uuid, suggested: String?): String =
  suggested?.trim()?.takeIf { it.isNotEmpty() } ?: "Invited-${id.toString().take(4)}"

/** The sessions the admin panel creates and deletes. */
class SessionSetupStore(private val db: RandogeddonDatabase) {
  /**
   * Records [seedName]'s session as [publicId]; [worlds]: slot name -> the users who play it; [hosted]: its hosted
   * slots, of them [direct] the ones whose Minecraft server Randogeddon runs. `false`: the seed is another session's
   * already (set up in the panel), which stays as it is; only the bare row of a seed from before Phase 4 (the host's
   * CLI) is taken over. An ID that is another session's is refused by the database (an exception).
   */
  suspend fun create(
    publicId: String,
    seedName: String,
    apVersion: String,
    options: String,
    worlds: Map<String, List<Uuid>>,
    now: Instant = Instant.now(),
    hosted: Set<String> = emptySet(),
    createdBy: Uuid? = null,
    direct: Set<String> = emptySet(),
    open: Set<String> = emptySet(),
  ): Boolean =
    db.query {
      val existing = SessionsTable.select(SessionsTable.id, SessionsTable.optionsJson)
        .where { SessionsTable.seedName eq seedName }.forUpdate().singleOrNull()
      if (existing != null && existing[SessionsTable.optionsJson] != null) return@query false
      // Two creations of a new seed at once: the seed's unique index refuses the second, whose next try finds it
      val id = existing?.get(SessionsTable.id) ?: insertSession(seedName, now, publicId)
      SessionsTable.update({ SessionsTable.id eq id }) {
        it[SessionsTable.publicId] = publicId
        it[SessionsTable.apVersion] = apVersion
        it[SessionsTable.optionsJson] = options
        it[SessionsTable.createdBy] = createdBy
      }
      val names = names(worlds.values.flatten().distinct())
      for ((slot, users) in worlds) {
        for (user in users.distinct()) {
          SessionWorldsTable.insert {
            it[sessionId] = id
            it[slotName] = slot
            it[userId] = user
            it[userName] = names[user]
          }
        }
      }
      for (slot in hosted) {
        SessionHostedSlotsTable.insert {
          it[sessionId] = id
          it[slotName] = slot
          it[SessionHostedSlotsTable.direct] = slot in direct
        }
      }
      for (slot in open) {
        SessionOpenSlotsTable.insert {
          it[sessionId] = id
          it[slotName] = slot
        }
      }
      true
    }

  /**
   * What [users] are called in a new session: their name, or for an invited user the name the admin suggested (or
   * [invitedName]: never anything of their address, which only Administrators see) until they sign up.
   */
  private fun names(users: List<Uuid>): Map<Uuid, String> {
    if (users.isEmpty()) return emptyMap()
    val suggested = InvitationsTable.select(InvitationsTable.userId, InvitationsTable.suggestedName)
      .where { InvitationsTable.userId inList users }
      .associate { it[InvitationsTable.userId] to it[InvitationsTable.suggestedName] }
    return UsersTable.select(UsersTable.id, UsersTable.name).where { UsersTable.id inList users }.associate { row ->
      val id = row[UsersTable.id]
      id to (row[UsersTable.name] ?: invitedName(id, suggested[id]))
    }
  }

  /**
   * What the gateway starts [seedName]'s game server with: its Archipelago version and its options (JSON); `null`: no
   * such session. From `sessions` alone: the gateway's database role ([GatewayRole]) reads nothing of the accounts.
   */
  suspend fun launchOf(seedName: String): Pair<String?, String?>? = db.query {
    SessionsTable.selectAll().where { SessionsTable.seedName eq seedName }.singleOrNull()
      ?.let { it[SessionsTable.apVersion] to it[SessionsTable.optionsJson] }
  }

  /**
   * Whether [seedName]'s game server may sleep without players, and which of its slots are hosted (their connections
   * don't count as players); `null`: no such session. For the gateway, from `sessions` and `session_hosted_slots`.
   */
  suspend fun idleRules(seedName: String): IdleRules? = db.query {
    val row = SessionsTable.selectAll().where { SessionsTable.seedName eq seedName }.singleOrNull() ?: return@query null
    val rows = SessionHostedSlotsTable.selectAll().where { SessionHostedSlotsTable.sessionId eq row[SessionsTable.id] }.toList()
    IdleRules(
      row[SessionsTable.keepRunning], rows.map { it[SessionHostedSlotsTable.slotName] }.toSet(),
      rows.filter { it[SessionHostedSlotsTable.direct] }.map { it[SessionHostedSlotsTable.slotName] }.toSet(),
    )
  }

  /**
   * Who plays [seedName]'s slot [slot] now (or, hosted, gets it): exactly [users], or every player of the session
   * ([open], nobody named); `false`: no such session.
   */
  suspend fun setSlotPlayers(seedName: String, slot: String, users: List<Uuid>, open: Boolean): Boolean = db.query {
    val id = SessionsTable.selectAll().where { SessionsTable.seedName eq seedName }.singleOrNull()?.get(SessionsTable.id)
      ?: return@query false
    SessionWorldsTable.deleteWhere { (SessionWorldsTable.sessionId eq id) and (SessionWorldsTable.slotName eq slot) }
    val named = if (open) emptyList() else users.distinct()
    val names = names(named)
    for (user in named) {
      SessionWorldsTable.insert {
        it[sessionId] = id
        it[slotName] = slot
        it[userId] = user
        it[userName] = names[user]
      }
    }
    SessionOpenSlotsTable.deleteWhere { (SessionOpenSlotsTable.sessionId eq id) and (SessionOpenSlotsTable.slotName eq slot) }
    if (open) SessionOpenSlotsTable.insert {
      it[sessionId] = id
      it[slotName] = slot
    }
    true
  }

  /**
   * Makes [seedName]'s slot [slot] hosted (its game runs as a server of its own), or no longer: then its direct switch
   * goes with it. `false`: no such session.
   */
  suspend fun setHosted(seedName: String, slot: String, hosted: Boolean): Boolean = db.query {
    val id = SessionsTable.selectAll().where { SessionsTable.seedName eq seedName }.singleOrNull()?.get(SessionsTable.id)
      ?: return@query false
    SessionHostedSlotsTable.deleteWhere { (SessionHostedSlotsTable.sessionId eq id) and (SessionHostedSlotsTable.slotName eq slot) }
    if (hosted) SessionHostedSlotsTable.insert {
      it[sessionId] = id
      it[slotName] = slot
    }
    true
  }

  /** Lets Randogeddon run [seedName]'s hosted slot [slot]'s Minecraft server itself, or not; `false`: no such hosted slot. */
  suspend fun setDirect(seedName: String, slot: String, direct: Boolean): Boolean = db.query {
    val id = SessionsTable.selectAll().where { SessionsTable.seedName eq seedName }.singleOrNull()?.get(SessionsTable.id)
      ?: return@query false
    SessionHostedSlotsTable.update({ (SessionHostedSlotsTable.sessionId eq id) and (SessionHostedSlotsTable.slotName eq slot) }) {
      it[SessionHostedSlotsTable.direct] = direct
    } > 0
  }

  /** Lets [seedName]'s game server keep running without players, or sleep when idle; `false`: no such session. */
  suspend fun setKeepRunning(seedName: String, keep: Boolean): Boolean = db.query {
    SessionsTable.update({ SessionsTable.seedName eq seedName }) { it[keepRunning] = keep } > 0
  }

  /** How many sessions that aren't finished each account created (for the limit per user); none: not in it. */
  suspend fun runningCreated(): Map<Uuid, Int> = db.query {
    SessionsTable.select(SessionsTable.createdBy).where { SessionsTable.finishedAt.isNull() and SessionsTable.createdBy.isNotNull() }
      .groupingBy { it[SessionsTable.createdBy]!! }.eachCount()
  }

  /** How many sessions that aren't finished [userId] created. */
  suspend fun runningCreatedBy(userId: Uuid): Int = db.query {
    SessionsTable.select(SessionsTable.id).where { SessionsTable.finishedAt.isNull() and (SessionsTable.createdBy eq userId) }.count().toInt()
  }

  suspend fun of(seedName: String): SessionSetup? = db.query {
    val row = SessionsTable.selectAll().where { SessionsTable.seedName eq seedName }.singleOrNull() ?: return@query null
    setups(listOf(row), row[SessionsTable.id])[seedName]
  }

  /**
   * Every session's setup, by its seed's name: each table read once for all of them (the tracker's refresh of all
   * sessions), each setup as [of] gives it.
   */
  suspend fun all(): Map<String, SessionSetup> = db.query { setups(SessionsTable.selectAll().toList(), null) }

  /** The setups of the sessions [rows]; [only]: their one session's ID, `null`: they are every session. */
  private fun setups(rows: List<ResultRow>, only: Uuid?): Map<String, SessionSetup> {
    // A table's rows of that one session, or of every session
    fun Query.ofThese(column: Column<Uuid>): List<ResultRow> = (if (only == null) this else where { column eq only }).toList()
    // The name of then; rows from before V7 without one: the current name
    fun name(r: ResultRow) = r[SessionWorldsTable.userName] ?: r[UsersTable.name] ?: r[SessionWorldsTable.userId].toString().take(8)
    // The database gives the rows in no order of its own (it changed from one read to the next, and the dashboard's
    // slots with it): by slot, then by player
    // Of the accounts only what a session shows (never a password's hash or a second factor's secret)
    val worldRows = (SessionWorldsTable innerJoin UsersTable).select(
      SessionWorldsTable.sessionId, SessionWorldsTable.slotName, SessionWorldsTable.userId, SessionWorldsTable.userName,
      UsersTable.name, UsersTable.deletedAt,
    ).ofThese(SessionWorldsTable.sessionId)
      .sortedWith(compareBy({ it[SessionWorldsTable.slotName].lowercase() }, { it[SessionWorldsTable.slotName] }, { name(it).lowercase() }))
      .groupBy { it[SessionWorldsTable.sessionId] }
    val roleRows = (SessionRolesTable innerJoin UsersTable).select(
      SessionRolesTable.sessionId, SessionRolesTable.userId, SessionRolesTable.role, SessionRolesTable.userName,
      UsersTable.name, UsersTable.deletedAt, UsersTable.blockedAt, UsersTable.blockedUntil,
    ).ofThese(SessionRolesTable.sessionId)
      .groupBy { it[SessionRolesTable.sessionId] }
    val hostedRows = SessionHostedSlotsTable.selectAll().ofThese(SessionHostedSlotsTable.sessionId)
      .groupBy { it[SessionHostedSlotsTable.sessionId] }
    val openRows = SessionOpenSlotsTable.selectAll().ofThese(SessionOpenSlotsTable.sessionId)
      .groupBy { it[SessionOpenSlotsTable.sessionId] }
    return rows.associate { row ->
      val id = row[SessionsTable.id]
      val worlds = worldRows[id].orEmpty()
      val roles = roleRows[id].orEmpty().associate {
        val name = it[SessionRolesTable.userName] ?: it[UsersTable.name] ?: it[SessionRolesTable.userId].toString().take(8)
        it[SessionRolesTable.userId] to SessionRoleEntry(
          it[SessionRolesTable.role], name, it[UsersTable.deletedAt] != null,
          it[UsersTable.blockedAt]?.let { at -> Block(at, it[UsersTable.blockedUntil], null, null) },
        )
      }
      val hosted = hostedRows[id].orEmpty()
      row[SessionsTable.seedName] to SessionSetup(
        row[SessionsTable.seedName], row[SessionsTable.apVersion], row[SessionsTable.optionsJson], row[SessionsTable.createdAt],
        worlds.groupBy({ it[SessionWorldsTable.slotName] }, ::name),
        worlds.associate { it[SessionWorldsTable.userId] to name(it) },
        worlds.filter { it[UsersTable.deletedAt] != null }.map { it[SessionWorldsTable.userId] }.toSet(),
        roles, hosted.map { it[SessionHostedSlotsTable.slotName] }.toSet(), row[SessionsTable.createdBy],
        row[SessionsTable.keepRunning],
        direct = hosted.filter { it[SessionHostedSlotsTable.direct] }.map { it[SessionHostedSlotsTable.slotName] }.toSet(),
        open = openRows[id].orEmpty().map { it[SessionOpenSlotsTable.slotName] }.toSet(),
      )
    }
  }

  /**
   * Removes the session with its slot passwords, world assignments, session time, events and snapshot (one statement:
   * the foreign keys take them along); the users stay.
   */
  suspend fun delete(seedName: String): Boolean = db.query {
    SessionsTable.deleteWhere { SessionsTable.seedName eq seedName } > 0
  }
}

/**
 * The ID a session of [seedName] gets when nothing names it otherwise (a seed from before Phase 4): `s-<seed>`, as
 * migration V6 gives them.
 */
fun legacySessionId(seedName: String): String =
  "s-" + seedName.lowercase().replace(Regex("[^a-z0-9]+"), "-").trim('-').take(38)

/** The id of [seedName]'s session; `null`: there is none (inside a transaction). */
internal fun sessionId(seedName: String): Uuid? =
  SessionsTable.select(SessionsTable.id).where { SessionsTable.seedName eq seedName }.singleOrNull()?.get(SessionsTable.id)

/** A new, bare session of [seedName] as [publicId]; its id (inside a transaction). */
private fun insertSession(seedName: String, now: Instant, publicId: String): Uuid = Uuid.random().also { id ->
  SessionsTable.insert {
    it[SessionsTable.id] = id
    it[SessionsTable.publicId] = publicId
    it[SessionsTable.seedName] = seedName
    it[createdAt] = now
  }
}

/** A session by its ID: its seed, when it was created and finished, its Archipelago release. */
data class SessionRecord(
  val id: String,
  val seedName: String,
  val createdAt: Instant,
  val apVersion: String?,
  val finishedAt: Instant?,
)

/** The sessions by their IDs (see `SessionIds` in the shared module). */
class SessionStore(private val db: RandogeddonDatabase) {
  /** Every session, the newest first. */
  suspend fun all(): List<SessionRecord> = db.query {
    // Not the options (the widest text): read every 10 s
    SessionsTable.select(SessionsTable.publicId, SessionsTable.seedName, SessionsTable.createdAt, SessionsTable.apVersion, SessionsTable.finishedAt)
      .orderBy(SessionsTable.createdAt, SortOrder.DESC).map(::record)
  }

  suspend fun byId(id: String): SessionRecord? = db.query {
    SessionsTable.selectAll().where { SessionsTable.publicId eq id }.singleOrNull()?.let(::record)
  }

  /** The ID of [seedName]'s session; `null` if there is none. */
  suspend fun idOf(seedName: String): String? = db.query {
    SessionsTable.selectAll().where { SessionsTable.seedName eq seedName }.singleOrNull()?.get(SessionsTable.publicId)
  }

  private fun record(row: ResultRow) = SessionRecord(
    row[SessionsTable.publicId], row[SessionsTable.seedName], row[SessionsTable.createdAt], row[SessionsTable.apVersion],
    row[SessionsTable.finishedAt],
  )
}

/** The game passwords of each seed's slots. */
class SlotPasswordStore(private val db: RandogeddonDatabase) {
  /**
   * The passwords of [seedName], with a password for every slot of [slots] that has none yet. Slots keep their
   * password across restarts; a new seed gets new ones. Without a session of the seed: empty, or with [create] (the
   * host's CLI, for a seed from before Phase 4) a bare session `s-<seed>` ([legacySessionId]) made for it. Called for
   * the same seed at once, each slot gets one password (the first one made).
   */
  suspend fun ensure(
    seedName: String,
    slots: Collection<String>,
    generate: () -> String,
    now: Instant = Instant.now(),
    create: Boolean = false,
  ): Map<String, String> = db.query {
    val sessionId = sessionId(seedName)
      ?: if (create) insertSession(seedName, now, legacySessionId(seedName)) else return@query emptyMap()
    val existing = passwords(sessionId)
    for (slot in slots - existing.keys) {
      SlotPasswordsTable.insertIgnore {
        it[SlotPasswordsTable.sessionId] = sessionId
        it[slotName] = slot
        it[password] = generate()
      }
    }
    passwords(sessionId)
  }

  /** The slots of [seedName] that are still locked (their key isn't found yet). */
  suspend fun locked(seedName: String): Set<String> = db.query {
    val row = SessionsTable.selectAll().where { SessionsTable.seedName eq seedName }.singleOrNull() ?: return@query emptySet()
    SlotPasswordsTable.selectAll()
      .where { (SlotPasswordsTable.sessionId eq row[SessionsTable.id]) and SlotPasswordsTable.locked }
      .map { it[SlotPasswordsTable.slotName] }.toSet()
  }

  /** Marks exactly [locked] of [seedName]'s slots as locked, the others as open. */
  suspend fun setLocked(seedName: String, locked: Set<String>) = db.query {
    val row = SessionsTable.selectAll().where { SessionsTable.seedName eq seedName }.singleOrNull() ?: return@query
    val id = row[SessionsTable.id]
    SlotPasswordsTable.update({ (SlotPasswordsTable.sessionId eq id) and (SlotPasswordsTable.slotName inList locked) }) {
      it[SlotPasswordsTable.locked] = true
    }
    SlotPasswordsTable.update({ (SlotPasswordsTable.sessionId eq id) and (SlotPasswordsTable.slotName notInList locked) }) {
      it[SlotPasswordsTable.locked] = false
    }
    Unit
  }

  /** [seedName]'s slot [slot] gets [password] in place of its own (someone lost it); `false`: no such slot. */
  suspend fun renew(seedName: String, slot: String, password: String): Boolean = db.query {
    val id = SessionsTable.selectAll().where { SessionsTable.seedName eq seedName }.singleOrNull()?.get(SessionsTable.id)
      ?: return@query false
    SlotPasswordsTable.update({ (SlotPasswordsTable.sessionId eq id) and (SlotPasswordsTable.slotName eq slot) }) {
      it[SlotPasswordsTable.password] = password
    } > 0
  }

  /** Slot name -> password of [seedName]; empty if the seed is unknown. */
  suspend fun passwords(seedName: String): Map<String, String> = db.query {
    SessionsTable.selectAll().where { SessionsTable.seedName eq seedName }.singleOrNull()
      ?.let { passwords(it[SessionsTable.id]) }.orEmpty()
  }

  private fun passwords(sessionId: Uuid): Map<String, String> =
    SlotPasswordsTable.selectAll().where { SlotPasswordsTable.sessionId eq sessionId }
      .associate { it[SlotPasswordsTable.slotName] to it[SlotPasswordsTable.password] }
}

/**
 * Whether a session is finished ([finishedAt], and by whom: `null` by itself), when it finishes by itself ([dueAt]:
 * every slot is done), whether its auto-deletion is disabled ([keep]), and since when its retention counts
 * ([retainedSince], once that was enabled again; `null`: since it finished).
 */
data class FinishState(
  val finishedAt: Instant?,
  val finishedBy: String?,
  val dueAt: Instant?,
  val keep: Boolean,
  val retainedSince: Instant? = null,
)

data class FinishedSession(
  val seedName: String,
  val createdAt: Instant,
  val finishedAt: Instant,
  val finishedBy: String?,
  val keep: Boolean,
  val retainedSince: Instant? = null,
)

/** Finishing and reopening sessions; the tracker decides when, the gateway only asks whether one is finished. */
class SessionFinishStore(private val db: RandogeddonDatabase) {
  suspend fun of(seedName: String): FinishState? = db.query {
    SessionsTable.selectAll().where { SessionsTable.seedName eq seedName }.singleOrNull()?.let(::state)
  }

  /** Every seed's finish state, by its name, in one read (the tracker's refresh of all sessions). */
  suspend fun all(): Map<String, FinishState> = db.query {
    SessionsTable.select(
      SessionsTable.seedName, SessionsTable.finishedAt, SessionsTable.finishedBy, SessionsTable.finishDueAt, SessionsTable.keep,
      SessionsTable.retainedSince,
    ).associate { it[SessionsTable.seedName] to state(it) }
  }

  private fun state(row: ResultRow) = FinishState(
    row[SessionsTable.finishedAt], row[SessionsTable.finishedBy], row[SessionsTable.finishDueAt], row[SessionsTable.keep],
    row[SessionsTable.retainedSince],
  )

  /** The session finishes by itself at [at]; `null`: not (any more). */
  suspend fun setDue(seedName: String, at: Instant?) = db.query {
    SessionsTable.update({ SessionsTable.seedName eq seedName }) { it[finishDueAt] = at }
    Unit
  }

  /**
   * The session is finished (by [by]; `null`: by itself), with its [archive] (the dashboard's JSON, its final snapshot)
   * in the same transaction: a stop in between leaves neither half.
   */
  suspend fun finish(seedName: String, by: String?, now: Instant = Instant.now(), archive: String? = null) = db.query {
    SessionsTable.update({ SessionsTable.seedName eq seedName }) {
      it[finishedAt] = now
      it[finishedBy] = by
      it[finishDueAt] = null
    }
    if (archive != null) publicIdOf(seedName)?.let { writeFinal(it, now.toEpochMilli(), archive) }
    Unit
  }

  /** The session runs again; its archive is its live snapshot from now on (in the same transaction). */
  suspend fun reopen(seedName: String) = db.query {
    SessionsTable.update({ SessionsTable.seedName eq seedName }) {
      it[finishedAt] = null
      it[finishedBy] = null
      it[finishDueAt] = null
    }
    publicIdOf(seedName)?.let { id ->
      SessionSnapshotsTable.update({ SessionSnapshotsTable.session eq id }) { it[SessionSnapshotsTable.final] = false }
    }
    Unit
  }

  private fun publicIdOf(seedName: String): String? =
    SessionsTable.select(SessionsTable.publicId).where { SessionsTable.seedName eq seedName }.singleOrNull()?.get(SessionsTable.publicId)

  /** [keep]: its auto-deletion is disabled. Enabling it again starts its retention anew, at [now]. */
  suspend fun setKeep(seedName: String, keep: Boolean, now: Instant = Instant.now()): Boolean = db.query {
    SessionsTable.update({ SessionsTable.seedName eq seedName }) {
      it[SessionsTable.keep] = keep
      if (!keep) it[retainedSince] = now
    } > 0
  }

  /** Every finished session, the newest first. */
  suspend fun finished(): List<FinishedSession> = db.query {
    SessionsTable.select(
      SessionsTable.seedName, SessionsTable.createdAt, SessionsTable.finishedAt, SessionsTable.finishedBy, SessionsTable.keep,
      SessionsTable.retainedSince,
    ).where { SessionsTable.finishedAt.isNotNull() }
      .orderBy(SessionsTable.finishedAt, SortOrder.DESC)
      .map {
        FinishedSession(
          it[SessionsTable.seedName], it[SessionsTable.createdAt], it[SessionsTable.finishedAt]!!,
          it[SessionsTable.finishedBy], it[SessionsTable.keep], it[SessionsTable.retainedSince],
        )
      }
  }
}

/**
 * One cheat of an admin; [value]: the item or location, if the action has one. A cheat for several items or locations
 * (since 0.24.18): [count] how many it took in all (copies counted; 1 for any other cheat), [values] each of them as it
 * is shown (empty for any other), [value] the first few of those in one line.
 */
data class CheatEntry(
  val at: Instant,
  val admin: String,
  val action: String,
  val slotName: String,
  val value: String?,
  /** `administrator`, `manager` or `support`. */
  val byRole: String = "administrator",
  val count: Int = 1,
  val values: List<String> = emptyList(),
)

/** Every cheat from the admin panel, per session, with the admin's name at the time. */
class CheatLogStore(private val db: RandogeddonDatabase) {
  /**
   * Nothing for a seed that is no session (any more). A cheat for several keeps its count and its values (one a line,
   * without control characters); any other neither (`NULL`, read as 1 and none).
   */
  suspend fun add(seedName: String, entry: CheatEntry) = db.query {
    val id = sessionId(seedName) ?: return@query
    val several = entry.values.isNotEmpty() || entry.count != 1
    CheatLogTable.insert {
      it[sessionId] = id
      it[at] = entry.at
      it[admin] = entry.admin
      it[byRole] = entry.byRole
      it[action] = entry.action
      it[slotName] = entry.slotName.take(255)
      it[value] = entry.value?.take(255)
      it[pickCount] = entry.count.takeIf { several }
      it[pickValues] = entry.values.takeIf { several }?.joinToString("\n") { v -> v.filterNot(Char::isISOControl) }
    }
    Unit
  }

  /** The newest first. */
  suspend fun of(seedName: String, limit: Int = 50): List<CheatEntry> = db.query {
    (CheatLogTable innerJoin SessionsTable).selectAll().where { SessionsTable.seedName eq seedName }
      .orderBy(CheatLogTable.at, SortOrder.DESC).limit(limit)
      .map {
        CheatEntry(
          it[CheatLogTable.at], it[CheatLogTable.admin], it[CheatLogTable.action], it[CheatLogTable.slotName],
          it[CheatLogTable.value], it[CheatLogTable.byRole], it[CheatLogTable.pickCount] ?: 1,
          it[CheatLogTable.pickValues]?.takeIf { v -> v.isNotEmpty() }?.split('\n').orEmpty(),
        )
      }
  }
}

/** What [SessionRoleStore.leave] did: done, the person had no role there, or they are its last Session-Manager. */
enum class RoleLeaving { DONE, NONE, LAST_MANAGER }

/** Who has which role in a session besides the players (Session-Managers, support, watchers). */
class SessionRoleStore(private val db: RandogeddonDatabase) {
  /**
   * Gives [userId] [role] in the session of [publicId] ([name]: what it shows of them); `false` if they have a role
   * there already. Whether they may get it is the caller's to check.
   */
  suspend fun add(publicId: String, userId: Uuid, role: String, name: String?, by: String?, now: Instant = Instant.now()): Boolean =
    db.query {
      val session = SessionsTable.selectAll().where { SessionsTable.publicId eq publicId }.singleOrNull()?.get(SessionsTable.id)
        ?: return@query false
      // The primary key decides (one role per person): two at once give one `true`
      SessionRolesTable.insertIgnore {
        it[sessionId] = session
        it[SessionRolesTable.userId] = userId
        it[SessionRolesTable.role] = role
        it[userName] = name
        it[addedBy] = by
        it[addedAt] = now
      }.insertedCount > 0
    }

  /** Gives [userId] [role] in place of the one they have in the session of [publicId]; `false` if they had none. */
  suspend fun change(publicId: String, userId: Uuid, role: String): Boolean = db.query {
    val session = SessionsTable.selectAll().where { SessionsTable.publicId eq publicId }.singleOrNull()?.get(SessionsTable.id)
      ?: return@query false
    SessionRolesTable.update({ (SessionRolesTable.sessionId eq session) and (SessionRolesTable.userId eq userId) }) {
      it[SessionRolesTable.role] = role
    } > 0
  }

  /** Takes [userId]'s role in the session of [publicId] away; `false` if they had none. */
  suspend fun remove(publicId: String, userId: Uuid): Boolean = db.query {
    val session = SessionsTable.selectAll().where { SessionsTable.publicId eq publicId }.singleOrNull()?.get(SessionsTable.id)
      ?: return@query false
    SessionRolesTable.deleteWhere { (sessionId eq session) and (SessionRolesTable.userId eq userId) } > 0
  }

  /**
   * Takes [userId]'s role in the session of [publicId] away ([role] `null`), or gives them [role] in its place; the
   * last Session-Manager keeps theirs. Checked and done in one transaction with the session's row locked, so two
   * Session-Managers taking each other's part at once can't leave it with none.
   */
  suspend fun leave(publicId: String, userId: Uuid, role: String? = null): RoleLeaving = db.query {
    val session = SessionsTable.selectAll().where { SessionsTable.publicId eq publicId }.forUpdate().singleOrNull()
      ?.get(SessionsTable.id) ?: return@query RoleLeaving.NONE
    val mine = (SessionRolesTable.sessionId eq session) and (SessionRolesTable.userId eq userId)
    val had = SessionRolesTable.selectAll().where { mine }.singleOrNull()?.get(SessionRolesTable.role)
      ?: return@query RoleLeaving.NONE
    if (had == role) return@query RoleLeaving.DONE
    val managers = SessionRolesTable.selectAll()
      .where { (SessionRolesTable.sessionId eq session) and (SessionRolesTable.role eq "manager") }.count()
    if (had == "manager" && managers <= 1) return@query RoleLeaving.LAST_MANAGER
    if (role == null) SessionRolesTable.deleteWhere { mine } else SessionRolesTable.update({ mine }) { it[SessionRolesTable.role] = role }
    RoleLeaving.DONE
  }

  /** How many sessions that aren't finished [userId] manages (for the per-user limit). */
  suspend fun runningManagedBy(userId: Uuid): Int = db.query {
    (SessionRolesTable innerJoin SessionsTable).selectAll()
      .where { (SessionRolesTable.userId eq userId) and (SessionRolesTable.role eq "manager") and SessionsTable.finishedAt.isNull() }
      .count().toInt()
  }
}

/** A session's share link as it is on: who made it, and when. */
data class ShareLinkInfo(val createdBy: String?, val createdAt: Instant)

/** Share links: a session followed without a login. One per session, stored only as the token's SHA-256. */
class ShareLinkStore(private val db: RandogeddonDatabase) {
  /** A new link for the session of [publicId] (the old one stops working); `false` if there's no such session. */
  suspend fun replace(publicId: String, tokenHash: String, by: String?, now: Instant = Instant.now()): Boolean = db.query {
    val session = sessionOf(publicId) ?: return@query false
    // One per session (its primary key): replaced, or made; made by another at the same moment, replaced after all
    fun replaced() = ShareLinksTable.update({ ShareLinksTable.sessionId eq session }) {
      it[ShareLinksTable.tokenHash] = tokenHash
      it[createdBy] = by
      it[createdAt] = now
    } > 0
    replaced() || ShareLinksTable.insertIgnore {
      it[sessionId] = session
      it[ShareLinksTable.tokenHash] = tokenHash
      it[createdBy] = by
      it[createdAt] = now
    }.insertedCount > 0 || replaced()
  }

  /** Turns the session's link off; `false` if it had none. */
  suspend fun remove(publicId: String): Boolean = db.query {
    val session = sessionOf(publicId) ?: return@query false
    ShareLinksTable.deleteWhere { sessionId eq session } > 0
  }

  /** The session's link, if it has one. */
  suspend fun of(publicId: String): ShareLinkInfo? = db.query {
    (ShareLinksTable innerJoin SessionsTable).selectAll().where { SessionsTable.publicId eq publicId }.singleOrNull()
      ?.let { ShareLinkInfo(it[ShareLinksTable.createdBy], it[ShareLinksTable.createdAt]) }
  }

  /** The public ID of the session whose link has [tokenHash]; `null`: no such link (any more). */
  suspend fun sessionWith(tokenHash: String): String? = db.query {
    (ShareLinksTable innerJoin SessionsTable).select(SessionsTable.publicId)
      .where { ShareLinksTable.tokenHash eq tokenHash }.singleOrNull()?.get(SessionsTable.publicId)
  }

  private fun sessionOf(publicId: String): Uuid? =
    SessionsTable.selectAll().where { SessionsTable.publicId eq publicId }.singleOrNull()?.get(SessionsTable.id)
}

/** One of a session's game server events: when (epoch milliseconds), what [kind], and for a packet its JSON. */
data class SessionEvent(val id: Long, val atMs: Long, val kind: String, val packet: String)

/**
 * What happens on the sessions' game servers: the gateway writes it as it hears it ([append]), the tracker reads it
 * in order ([after]) and so misses nothing while it isn't connected. Only for a session that is there (V29: its
 * events go with it).
 */
class SessionEventStore(private val db: RandogeddonDatabase) {
  /**
   * One writer of [session]'s events at a time, from before its ID is taken until it is committed: the IDs are taken
   * in the order they become visible, so a reader that has seen one never misses an earlier one committed later.
   */
  suspend fun append(session: String, atMs: Long, kind: String, packet: String = "") = db.query {
    // A lock of the transaction, on a number of the session's ID (two sessions sharing one only wait for each other)
    exec("SELECT pg_advisory_xact_lock($APPEND_LOCK, ${session.hashCode()})")
    // Without asking for the new row back: the gateway's role may add rows, not read them (an insert that returns
    // its row needs it readable)
    SessionEventsTable.batchInsert(listOf(packet), shouldReturnGeneratedValues = false) {
      this[SessionEventsTable.session] = session
      this[SessionEventsTable.atMs] = atMs
      this[SessionEventsTable.kind] = kind
      this[SessionEventsTable.packet] = it
    }
    Unit
  }

  /**
   * [session]'s events after the one with ID [after], oldest first: [limit] at most, and no more than about [bytes] of
   * packets (at least one event, however large): a batch fits into memory whatever was written.
   */
  suspend fun after(session: String, after: Long, limit: Int = 1000, bytes: Long = BATCH_BYTES): List<SessionEvent> = db.jdbc { c ->
    c.prepareStatement(
      "SELECT id, at_ms, kind, packet FROM (" +
        "SELECT id, at_ms, kind, packet, sum(octet_length(packet)) OVER (ORDER BY id) - octet_length(packet) AS before " +
        "FROM (SELECT id, at_ms, kind, packet FROM session_events WHERE session = ? AND id > ? ORDER BY id LIMIT ?) e" +
        ") b WHERE before < ? ORDER BY id",
    ).use { s ->
      s.setString(1, session)
      s.setLong(2, after)
      s.setInt(3, limit)
      s.setLong(4, bytes)
      s.executeQuery().use { r ->
        buildList { while (r.next()) add(SessionEvent(r.getLong(1), r.getLong(2), r.getString(3), r.getString(4))) }
      }
    }
  }

  /** [session]'s events go (they go with the session anyway: V29). */
  suspend fun delete(session: String) = db.query {
    SessionEventsTable.deleteWhere { SessionEventsTable.session eq session }
    Unit
  }

  companion object {
    const val PACKET = "packet"
    const val START = "start"
    const val STOP = "stop"
    /** A cheat from the admin panel, written by the tracker: its feed line's parts as JSON. */
    const val CHEAT = "cheat"
    /** A Lockageddon key's location the tracker had the game server check (`/send_location`), written by the tracker. */
    const val HANDOUT = "handout"

    /** How many bytes of packets one read takes at most (a row is 2 MiB at most: V29). */
    const val BATCH_BYTES = 16L * 1024 * 1024

    /** The first key of [append]'s lock (the second: the session's ID's `hashCode`); no other lock of the programs' has it. */
    const val APPEND_LOCK = 1_652_469
  }
}

/** A session's snapshot as it was kept: its JSON, whether it is the final one (the archive), and when. */
data class SessionSnapshot(val json: String, val final: Boolean, val atMs: Long)

/**
 * What the sessions' dashboards show, kept by the tracker: while a session runs the last it knew ([saveLive]: shown
 * while its game server doesn't run), once it finished its archive ([saveFinal]). A live one never replaces an
 * archive; reopening a session makes its archive live again ([reopen]). Also the state the session's events are
 * replayed onto ([baseline]): once the tracker's history file from before, then what [saveLive] kept with it.
 */
class SessionSnapshotStore(private val db: RandogeddonDatabase) {
  /** [session]'s snapshot; `null`: none yet. */
  suspend fun of(session: String): SessionSnapshot? = db.query {
    SessionSnapshotsTable.select(SessionSnapshotsTable.snapshot, SessionSnapshotsTable.final, SessionSnapshotsTable.atMs)
      .where { SessionSnapshotsTable.session eq session }.singleOrNull()?.let { row ->
        row[SessionSnapshotsTable.snapshot]?.let { SessionSnapshot(it, row[SessionSnapshotsTable.final], row[SessionSnapshotsTable.atMs]) }
      }
  }

  /** Every final snapshot (archive), by session. */
  suspend fun finals(): Map<String, String> = db.query {
    SessionSnapshotsTable.select(SessionSnapshotsTable.session, SessionSnapshotsTable.snapshot)
      .where { SessionSnapshotsTable.final eq true }
      .mapNotNull { row -> row[SessionSnapshotsTable.snapshot]?.let { row[SessionSnapshotsTable.session] to it } }.toMap()
  }

  /**
   * [session]'s live snapshot; `false`: not written, it has its archive already. With [state]: the state its events
   * are replayed onto from now on, heard up to the event [eventsUntil] (a restart replays only the ones after it).
   * Decided by the database, in one statement each: an archive written at the same moment is never overwritten.
   */
  suspend fun saveLive(session: String, atMs: Long, json: String, state: String? = null, eventsUntil: Long? = null): Boolean =
    db.query {
      val updated = SessionSnapshotsTable.update({ (SessionSnapshotsTable.session eq session) and (SessionSnapshotsTable.final eq false) }) {
        it[SessionSnapshotsTable.atMs] = atMs
        it[SessionSnapshotsTable.snapshot] = json
        if (state != null) {
          it[SessionSnapshotsTable.baseline] = state
          it[SessionSnapshotsTable.eventsUntil] = eventsUntil
        }
      }
      // None yet: made; one there now (an archive) stays
      updated > 0 || SessionSnapshotsTable.insertIgnore {
        it[SessionSnapshotsTable.session] = session
        it[SessionSnapshotsTable.atMs] = atMs
        it[SessionSnapshotsTable.snapshot] = json
        it[SessionSnapshotsTable.baseline] = state
        it[SessionSnapshotsTable.eventsUntil] = eventsUntil
      }.insertedCount > 0
    }

  /** [session]'s archive: it finished. */
  suspend fun saveFinal(session: String, atMs: Long, json: String) = db.query {
    writeFinal(session, atMs, json)
  }

  /** [session] is reopened: its archive is its live snapshot from now on. */
  suspend fun reopen(session: String) = db.query {
    SessionSnapshotsTable.update({ SessionSnapshotsTable.session eq session }) { it[SessionSnapshotsTable.final] = false }
    Unit
  }

  /** The state [session]'s events are replayed onto; `null`: none. */
  suspend fun baseline(session: String): String? = db.query {
    SessionSnapshotsTable.select(SessionSnapshotsTable.baseline).where { SessionSnapshotsTable.session eq session }
      .singleOrNull()?.get(SessionSnapshotsTable.baseline)
  }

  /** Up to which event the state of [baseline] was heard; `null`: not known (none, or the history file of before). */
  suspend fun eventsUntil(session: String): Long? = db.query {
    SessionSnapshotsTable.select(SessionSnapshotsTable.eventsUntil).where { SessionSnapshotsTable.session eq session }
      .singleOrNull()?.get(SessionSnapshotsTable.eventsUntil)
  }

  /** Keeps [json] as [session]'s history from before (once: one that is there stays). */
  suspend fun importBaseline(session: String, atMs: Long, json: String) = db.query {
    val updated = SessionSnapshotsTable.update({ (SessionSnapshotsTable.session eq session) and SessionSnapshotsTable.baseline.isNull() }) {
      it[SessionSnapshotsTable.baseline] = json
    }
    if (updated == 0) {
      SessionSnapshotsTable.insertIgnore {
        it[SessionSnapshotsTable.session] = session
        it[SessionSnapshotsTable.atMs] = atMs
        it[SessionSnapshotsTable.baseline] = json
      }
    }
    Unit
  }

  /** [session]'s snapshot goes (it goes with the session anyway: V29). */
  suspend fun delete(session: String) = db.query {
    SessionSnapshotsTable.deleteWhere { SessionSnapshotsTable.session eq session }
    Unit
  }
}

/** [session]'s archive, written over whatever it had, or made (inside a transaction). */
internal fun writeFinal(session: String, atMs: Long, json: String) {
  fun written() = SessionSnapshotsTable.update({ SessionSnapshotsTable.session eq session }) {
    it[SessionSnapshotsTable.atMs] = atMs
    it[SessionSnapshotsTable.final] = true
    it[SessionSnapshotsTable.snapshot] = json
  } > 0
  // A live one made at the same moment: written over after all
  if (!written() && SessionSnapshotsTable.insertIgnore {
      it[SessionSnapshotsTable.session] = session
      it[SessionSnapshotsTable.atMs] = atMs
      it[SessionSnapshotsTable.final] = true
      it[SessionSnapshotsTable.snapshot] = json
    }.insertedCount == 0
  ) written()
}
