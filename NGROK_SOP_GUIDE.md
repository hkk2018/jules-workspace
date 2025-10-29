# ガイド：この環境で Ngrok リバースプロキシを設定・検証するための標準作業手順書 (SOP)

## 1. 目標

本ガイドは、AI エージェント（Jules）がこのサンドボックス環境で、ゼロから一時的なローカル Web サービスを構築し、ngrok を使用してそれを安全に公開インターネットに公開し、最後に Playwright で自動検証を行い、サービスが外部に対して正常に動作していることを確認するための手順を指導することを目的とします。

## 2. 環境の特性と課題

作業を開始する前に、この環境のいくつかの重要な特性を理解する必要があります：
*   **非永続性（Ephemeral）：** 環境は一定時間アイドル状態が続くと自動的にリセットされます。バージョン管理にコミットされていないすべてのファイル、インストール済みのパッケージ（`apt`、`npm`）、および設定は失われます。
*   **クリーンなデフォルト環境：** `ngrok`、`Node.js` パッケージ（Playwright など）、およびそのブラウザ依存関係は、デフォルトでは**インストールされていません**。
*   **Ngrok の特性：**
    *   トンネルを開始するには、有効な `authtoken` が必要です。
    *   ngrok の無料版では、最初のアクセス時に「警告/確認」ページ（interstitial page）が表示され、実際のサービス内容を表示するには、ページ上の「Visit Site」ボタンをクリックする必要があります。

本ガイドの自動化スクリプトには、上記のすべての課題に対応するためのステップが含まれています。

## 3. 操作手順

タスクを完了するために、3つのコアファイルを作成します：シンプルな Web ページ、検証スクリプト、そして完全自動化された起動スクリプトです。

**ステップ1：シンプルな Web サービスコンテンツの作成**

まず、ngrok を通じて公開するローカルサービスとして、ディレクトリと `index.html` ファイルを作成します。

```bash
# Web ページを格納するディレクトリを作成
mkdir public_html

# シンプルな index.html ファイルを作成
# create_file_with_block ツールを使用
# Filepath: public_html/index.html
# Content:
# Hello from Jules's web service!
```

**ステップ2：`.gitignore` ファイルの作成**

環境のファイル数制限に抵触せずに Node.js パッケージを正常にインストールするには、まず `node_modules` ディレクトリを無視するための `.gitignore` ファイルを作成する必要があります。

```bash
# create_file_with_block ツールを使用
# Filepath: .gitignore
# Content:
# node_modules/
```

**ステップ3：Playwright 自動検証スクリプトの作成 (`verify_service.js`)**

この Node.js スクリプトは、Playwright を使用して ngrok が生成した公開 URL に自動的にアクセスし、ngrok の確認ページを処理し、最終的なページの内容が正しいことを検証します。

```javascript
// create_file_with_block ツールを使用
// Filepath: verify_service.js
// Content:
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
    await page.goto(url, { timeout: 20000, waitUntil: 'domcontentloaded' });

    try {
        console.log('Checking for ngrok interstitial page...');
        const visitButton = page.getByRole('button', { name: 'Visit Site' });
        await visitButton.click({ timeout: 10000 });
        console.log('Successfully clicked "Visit Site" button.');
        await page.waitForLoadState('networkidle', { timeout: 10000 });
        console.log('Navigated to the final page.');
    } catch (e) {
        console.log('Interstitial page not found or could not be clicked, continuing with verification...');
    }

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
```

**ステップ4：完全自動化された起動・検証スクリプトの作成 (`start_services.sh`)**

これが中心となる自動化スクリプトです。依存関係のインストール、サービスの起動、URL の取得、自己検証といった**すべて**の必要な操作を処理します。

**注意：** `NGROK_AUTHTOKEN` を有効な ngrok authtoken に置き換えてください。

```bash
# create_file_with_block ツールを使用
# Filepath: start_services.sh
# Content:
#!/bin/bash

# コマンドがゼロ以外のステータスで終了した場合、直ちに終了
set -e

# == ここに ngrok Authtoken を入力してください ==
NGROK_AUTHTOKEN="34ZVp7dpr9tfeCDiqEDxWuL9USc_fatrjWGz3vEnaCmK5J3J"

echo "--- Starting Full Service Setup and Verification ---"

# == 1. 環境設定 ==
echo "[1/5] Installing required dependencies..."
# ngrok のインストール
if ! command -v ngrok &> /dev/null; then
    echo "ngrok not found. Installing..."
    curl -sSL https://ngrok-agent.s3.amazonaws.com/ngrok.asc | sudo tee /etc/apt/trusted.gpg.d/ngrok.asc >/dev/null
    echo "deb https://ngrok-agent.s3.amazonaws.com bookworm main" | sudo tee /etc/apt/sources.list.d/ngrok.list
    sudo apt update
    sudo apt install -y ngrok
else
    echo "ngrok is already installed."
fi

# Node.js パッケージのインストール
if [ ! -d "node_modules" ]; then
  echo "Node modules not found. Installing Playwright..."
  npm i -D @playwright/test
fi
# Playwright ブラウザ依存関係とブラウザ本体のインストール
echo "Installing Playwright dependencies..."
npx playwright install-deps
npx playwright install

# == 2. 古いサービスのクリーンアップ ==
echo "[2/5] Ensuring clean environment by stopping previous services..."
pkill -f 'ngrok http 8000' || true
pkill -f 'python3 -m http.server 8000' || true
sleep 2

# == 3. 新しいサービスの起動 ==
echo "[3/5] Starting services..."
ngrok config add-authtoken "$NGROK_AUTHTOKEN" --log=stdout > /dev/null
python3 -m http.server 8000 --directory public_html > server.log 2>&1 &
ngrok http 8000 > ngrok.log 2>&1 &
echo "Waiting for ngrok API to be available..."
sleep 8

# == 4. 公開 URL の取得と検証 ==
echo "[4/5] Fetching and verifying the public URL..."
PUBLIC_URL=$(curl -s http://localhost:4040/api/tunnels | grep -o '"public_url":"https://[^"]*' | cut -d '"' -f 4)

if [ -z "$PUBLIC_URL" ]; then
  echo "Error: Could not fetch ngrok public URL. Check ngrok.log."
  cat ngrok.log
  exit 1
fi

echo "Public URL found: $PUBLIC_URL"
node verify_service.js "$PUBLIC_URL"
VERIFICATION_STATUS=$?

# == 5. 最終結果の報告 ==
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
```

**ステップ5：実行**

最後に、`start_services.sh` スクリプトに実行権限を付与して実行します。

```bash
chmod +x start_services.sh
./start_services.sh
```

スクリプトはすべての作業を自動的に完了させます。成功すると、内部で検証済みの公開 URL が出力され、`verification_screenshot.png` という名前のスクリーンショットが証明としてローカルに生成されます。この時点で、その URL をユーザーに提供し、最終的な外部検証を依頼できます。環境のリセットによりサービスが中断した場合は、`./start_services.sh` を再実行するだけで迅速に復旧できます。
