const { chromium } = require('playwright');

(async () => {
  const url = process.argv[2];
  if (!url) {
    console.error('Usage: node verify_service.js <URL>');
    process.exit(1);
  }

  console.log(`Verifying URL: ${url}`);
  const browser = await chromium.launch({ headless: true });
  const page = await browser.newPage();

  try {
    // Go to the ngrok URL
    await page.goto(url, { timeout: 20000, waitUntil: 'domcontentloaded' });

    // Handle the ngrok interstitial page with a robust try-catch block
    try {
        console.log('Checking for ngrok interstitial page...');
        const visitButton = page.getByRole('button', { name: 'Visit Site' });
        // Wait for the button to be visible and click it, with a specific timeout
        await visitButton.click({ timeout: 10000 });
        console.log('Successfully clicked "Visit Site" button.');
        // Wait for the navigation to the actual service page to complete
        await page.waitForLoadState('networkidle', { timeout: 10000 });
        console.log('Navigated to the final page.');
    } catch (e) {
        // If the button is not found or another error occurs, log it and continue.
        // This handles cases where the interstitial page doesn't appear.
        console.log('Interstitial page not found or could not be clicked, continuing with verification...');
    }

    // Now, verify the content of the actual service page
    const content = await page.textContent('body');
    if (content.includes("Hello from Jules's web service!")) {
      console.log('Verification successful: Found the expected content.');
      await page.screenshot({ path: 'verification_screenshot.png' });
      console.log('Screenshot saved to verification_screenshot.png');
    } else {
      console.error('Verification FAILED: Could not find the expected content.');
      console.log('--- Page content on failure ---');
      console.log(await page.content());
      console.log('-----------------------------');
      await page.screenshot({ path: 'failure_screenshot.png' });
      console.log('Failure screenshot saved to failure_screenshot.png');
      process.exit(1);
    }
  } catch (error) {
    console.error(`An error occurred during verification: ${error.message}`);
    await page.screenshot({ path: 'error_screenshot.png' });
    console.log('Error screenshot saved to error_screenshot.png');
    process.exit(1);
  } finally {
    await browser.close();
  }
})();
