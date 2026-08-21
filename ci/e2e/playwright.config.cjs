// RMIT University Vietnam
// Course: COSC2767|COSC2805 Systems Deployment and Operations
// Semester: 2026B
// Assessment: Assignment 2
// Author: YOUR TEAM
// ID: YOUR STUDENT IDS
// Created date: 21/08/2026
// Last modified: 21/08/2026
// Acknowledgement: Official Jenkins (https://www.jenkins.io/doc/book/pipeline/syntax/), Playwright (https://playwright.dev/docs/test-configuration), Docker (https://docs.docker.com/), and AWS (https://docs.aws.amazon.com/AmazonECR/latest/userguide/registry_auth.html) documentation; AI-assisted drafting with OpenAI Codex.

module.exports = {
  testDir: __dirname,
  timeout: 30_000,
  expect: { timeout: 10_000 },
  fullyParallel: true,
  forbidOnly: true,
  retries: 1,
  workers: 2,
  reporter: [
    ['line'],
    ['junit', { outputFile: '/reports/playwright.xml' }]
  ],
  outputDir: '/reports/playwright-results',
  use: {
    baseURL: process.env.BASE_URL,
    trace: 'retain-on-failure',
    screenshot: 'only-on-failure',
    video: 'retain-on-failure',
    ignoreHTTPSErrors: false,
    launchOptions: { chromiumSandbox: false }
  },
  projects: [
    { name: 'chromium-desktop', use: { browserName: 'chromium', viewport: { width: 1440, height: 900 } } },
    { name: 'chromium-mobile', use: { browserName: 'chromium', viewport: { width: 390, height: 844 }, isMobile: true, hasTouch: true } }
  ]
}
