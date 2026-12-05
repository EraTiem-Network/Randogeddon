package net.eratiem.randogeddon.webapp.api

import kotlinx.serialization.KSerializer
import net.eratiem.randogeddon.webapp.dashboard.percentEncoded
import net.eratiem.randogeddon.webapp.ui.RangeAnswer

/**
 * A range of a long list from [path] (a range route, its own query already in it): the rows from [from], at most
 * [count], with [q] searched for; `null`: it failed (asked again later). [rows] picks the answer's parts.
 */
internal suspend fun <A, T> loadRange(
  path: String,
  from: Int,
  count: Int,
  q: String,
  serializer: KSerializer<A>,
  rows: (A) -> RangeAnswer<T>,
): RangeAnswer<T>? {
  val join = if ('?' in path) '&' else '?'
  val search = if (q.isBlank()) "" else "&q=${q.trim().percentEncoded()}"
  return when (val answer = call("GET", "$path${join}from=$from&count=$count$search", null, serializer)) {
    is Answer.Ok -> rows(answer.value)
    is Answer.Failed -> null
  }
}
