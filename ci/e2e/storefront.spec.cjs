// RMIT University Vietnam
// Course: COSC2767|COSC2805 Systems Deployment and Operations
// Semester: 2026B
// Assessment: Assignment 2
// Author: YOUR TEAM
// ID: YOUR STUDENT IDS
// Created date: 21/08/2026
// Last modified: 21/08/2026
// Acknowledgement: Official Jenkins (https://www.jenkins.io/doc/book/pipeline/syntax/), Playwright (https://playwright.dev/docs/test-assertions), Docker (https://docs.docker.com/), and AWS (https://docs.aws.amazon.com/AmazonECR/latest/userguide/registry_auth.html) documentation; AI-assisted drafting with OpenAI Codex.

const { test, expect } = require('@playwright/test')

test('storefront renders and reaches the catalogue', async ({ page }) => {
  await page.goto('/')

  await expect(page.getByRole('img', { name: 'RMIT Store' })).toBeVisible()
  await expect(page.getByRole('heading', { name: 'Top rated' })).toBeVisible()
  await page.getByRole('link', { name: 'Shop now' }).click()
  await expect(page).toHaveURL(/\/shop\/?$/)
  await expect(page.getByRole('heading', { name: 'All merchandise' })).toBeVisible()
})

test('health and version endpoints identify the deployed commit', async ({ request }) => {
  const health = await request.get('/readyz/')
  expect(health.ok()).toBeTruthy()

  const version = await request.get('/api/version/')
  expect(version.ok()).toBeTruthy()
  expect(version.headers()['content-type']).toMatch(/application\/json/)
  expect(await version.json()).toMatchObject({
    version: process.env.EXPECTED_VERSION,
    commit: process.env.EXPECTED_COMMIT
  })
})
