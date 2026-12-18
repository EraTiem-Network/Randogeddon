package net.eratiem.randogeddon.server.config

import kotlin.test.Test
import kotlin.test.assertEquals

/** A login through the provider goes back to the web app at `/`; never anywhere a request names. */
class LoginReturnTest {
  private val publicUrl = "https://tracker.example"

  @Test
  fun `the browser goes back to the app's sessions, or to its login's problem`() {
    assertEquals("$publicUrl/#/", loginReturnUrl(publicUrl, problem = false))
    assertEquals("$publicUrl/#/login-problem", loginReturnUrl(publicUrl, problem = true))
  }
}
