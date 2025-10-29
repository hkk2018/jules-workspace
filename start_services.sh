#!/bin/bash

# Exit immediately if a command exits with a non-zero status.
set -e

echo "--- Starting Full Service Setup and Verification ---"

# == 1. Environment Setup ==
echo "[1/5] Installing required dependencies..."
# Check if node_modules exists, if not, run npm install
if [ ! -d "node_modules" ]; then
  echo "Node modules not found. Installing Playwright..."
  npm i -D @playwright/test
else
  echo "Node modules already exist."
fi
# Install browser dependencies. This is fast if they're already present.
echo "Installing Playwright browser dependencies..."
npx playwright install-deps
echo "Installing Playwright browsers..."
npx playwright install

# == 2. Service Shutdown ==
echo "[2/5] Ensuring clean environment by stopping previous services..."
pkill -f 'ngrok http 8000' || true
pkill -f 'python3 -m http.server 8000' || true
sleep 2

# == 3. Service Startup ==
echo "[3/5] Starting services..."
# Configure ngrok with the authtoken
ngrok config add-authtoken 34ZVp7dpr9tfeCDiqEDxWuL9USc_fatrjWGz3vEnaCmK5J3J --log=stdout > /dev/null
# Start the web server
python3 -m http.server 8000 --directory public_html > server.log 2>&1 &
# Start ngrok
ngrok http 8000 > ngrok.log 2>&1 &
echo "Waiting for ngrok API to be available..."
sleep 8 # Increased wait time for robustness

# == 4. Fetch and Verify URL ==
echo "[4/5] Fetching and verifying the public URL..."
PUBLIC_URL=$(curl -s http://localhost:4040/api/tunnels | grep -o '"public_url":"https://[^"]*' | cut -d '"' -f 4)

if [ -z "$PUBLIC_URL" ]; then
  echo "Error: Could not fetch ngrok public URL. Check ngrok.log."
  cat ngrok.log
  exit 1
fi

echo "Public URL found: $PUBLIC_URL"
# Run the Playwright verification script
node verify_service.js "$PUBLIC_URL"
VERIFICATION_STATUS=$?

# == 5. Report Result ==
echo "[5/5] Finalizing..."
if [ $VERIFICATION_STATUS -eq 0 ]; then
  echo "======================================================================="
  echo "  ✅ Service is live and has been automatically verified!"
  echo "  Public URL: $PUBLIC_URL"
  echo "  A screenshot 'verification_screenshot.png' is ready as proof."
  echo "======================================================================="
else
  echo "======================================================================="
  echo "  ❌ Error: Automatic verification FAILED."
  echo "  Please check the logs above for details."
  echo "======================================================================="
  exit 1
fi
