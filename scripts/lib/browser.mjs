// Browser access shared by the verification and screenshot scripts.
import {chromium} from "playwright"

/**
 * An isolated Playwright server when `BOLOGNESA_SCREENSHOT_BROWSER_WS` names one, otherwise a
 * local headless Chromium, optionally an installed channel such as Chrome through
 * `BOLOGNESA_TEST_BROWSER_CHANNEL`.
 */
export function openBrowser() {
  const server = process.env.BOLOGNESA_SCREENSHOT_BROWSER_WS
  return server
    ? chromium.connect(server, {exposeNetwork: "<loopback>"})
    : chromium.launch({headless: true, channel: process.env.BOLOGNESA_TEST_BROWSER_CHANNEL})
}

/** The synthetic account that the isolated screenshot seed creates. */
export const demoCredentials = {
  email: "demo@example.test",
  password: "demo-password-only-for-screenshots",
}

/** Submits the login form of a page already on `/login`, returning the response. */
export async function postLogin(page, baseUrl, {email, password} = demoCredentials) {
  const csrf = await page.locator('input[name="_csrf_token"]').inputValue()
  return page.request.post(`${baseUrl}/login`, {form: {
    _csrf_token: csrf, "login[email]": email, "login[password]": password,
  }})
}
