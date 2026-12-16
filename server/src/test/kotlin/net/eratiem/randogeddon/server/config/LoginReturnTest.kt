package net.eratiem.randogeddon.server.config

import kotlin.test.Test
import kotlin.test.assertEquals

/**
 * A login through the provider goes back to the web app it started from: the app at `/`, or the new one at `/next/`
 * while it is built beside it; never anywhere a request names.
 */
class LoginReturnTest {
  private val state = "AbCdEfGh_ij-KLmn0123456789abcdefghijklmnopq"
  private val publicUrl = "https://tracker.example"

  @Test
  fun `only the two apps are ways back, the app at the root for anything else`() {
    assertEquals(LoginReturn.NEXT, LoginReturn.of("next"))
    assertEquals(LoginReturn.APP, LoginReturn.of("app"))
    for (other in listOf(null, "", "NEXT", "/next/", "https://elsewhere.example/", "//elsewhere.example", "next ")) {
      assertEquals(LoginReturn.APP, LoginReturn.of(other), "$other")
    }
  }

  @Test
  fun `the way back goes along with the state in its cookie, the app's as before`() {
    assertEquals(state, oidcCookieValue(state, LoginReturn.APP))
    assertEquals("$state.next", oidcCookieValue(state, LoginReturn.NEXT))
    assertEquals(state to LoginReturn.APP, oidcCookieParts(state))
    assertEquals(state to LoginReturn.NEXT, oidcCookieParts(oidcCookieValue(state, LoginReturn.NEXT)))
    // A way back it doesn't know stays in the state, which then matches no callback's
    assertEquals("$state.elsewhere" to LoginReturn.APP, oidcCookieParts("$state.elsewhere"))
    assertEquals("$state.app" to LoginReturn.APP, oidcCookieParts("$state.app"))
  }

  @Test
  fun `the browser goes back to the app's sessions, or to its login's problem`() {
    assertEquals("$publicUrl/#/", loginReturnUrl(publicUrl, LoginReturn.APP, problem = false))
    assertEquals("$publicUrl/#/login-problem", loginReturnUrl(publicUrl, LoginReturn.APP, problem = true))
    assertEquals("$publicUrl/next/#/", loginReturnUrl(publicUrl, LoginReturn.NEXT, problem = false))
    assertEquals("$publicUrl/next/#/login-problem", loginReturnUrl(publicUrl, LoginReturn.NEXT, problem = true))
  }
}
