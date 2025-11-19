## Wireshark SMTP/POP3 Demo

此範例提供一個「簡單且無加密」的 SMTP 伺服器，方便在 Wireshark 中觀察明文電子郵件協定流程。它僅實作 HELO/EHLO、MAIL FROM、RCPT TO、DATA、QUIT 等基礎命令，不會真正送出郵件。

### 1. 自動寄信（SMTP Demo）

```bash
/Users/xiaojunjun/Desktop/SMTP/auto_smtp_demo.sh --host 127.0.0.1 --port 2525
```

- 會自動啟動 `simple_mail_server.py`，倒數後寄出示範郵件，產生 HELO/EHLO、MAIL FROM、RCPT TO、DATA、QUIT 封包。
- `--delay` 可調整寄信前等待秒數，預設 5 秒。
- 腳本預設會結束占用該埠的其他行程；若不想自動清理，可加 `--skip-kill`。
- 寄信後伺服器會持續執行方便手動測試；若不需要，可加 `--no-wait` 讓腳本結束時自動停掉伺服器。

### 2. 自動收信（POP3 Demo）

```bash
/Users/xiaojunjun/Desktop/SMTP/auto_pop3_demo.sh --host 127.0.0.1 --port 8110
```

- 會啟動 `simple_pop3_server.py`，倒數後用 POP3 登入，執行 USER、PASS、STAT、LIST、RETR、QUIT，方便截圖收信協定。
- `--delay` 可調整登入前等待秒數（預設 5 秒），`--user`、`--pass` 可覆蓋帳密。
- 同樣預設會自動清掉占用該埠的程序；若要保留，使用 `--skip-kill`。
- `--no-wait` 可在示範完成後自動關閉伺服器。

### 3. 手動啟動 SMTP 伺服器

```bash
python3 /Users/xiaojunjun/Desktop/SMTP/simple_mail_server.py --host 0.0.0.0 --port 2525
```

- 使用 `0.0.0.0` 可讓同一區網的其他主機連線；若僅需本機測試，保留預設 `127.0.0.1` 即可。
- Port 2525 避免佔用系統預設的 25，需要時可改其他未被佔用的埠。

### 4. 手動啟動 POP3 伺服器

```bash
python3 /Users/xiaojunjun/Desktop/SMTP/simple_pop3_server.py --host 0.0.0.0 --port 8110
```

- 伺服器內建一封測試郵件，可透過 `telnet 127.0.0.1 8110` 或任何 POP3 客戶端下 `USER`/`PASS`/`STAT`/`LIST`/`RETR` 指令。
- 可視需要改 `--port` 避開衝突。

### 5. 設定郵件客戶端

1. 選擇一個支援明文 SMTP/POP3 的客戶端（如 Thunderbird、K-9 Mail 或老版 Outlook）。
2. SMTP 伺服器設定：
   - 主機：伺服器所在 IP（如 `127.0.0.1`）
   - 埠號：`2525`
   - 安全性：無（關閉 STARTTLS/SSL）
3. POP3/IMAP 可指向同一台既有郵件伺服器，若該伺服器只能用 TLS，請在作業中註明使用的是加密協定（例如 POP3S 995、IMAPS 993）。

> **安全提醒**：此伺服器沒有驗證機制，請僅在實驗環境使用，勿對外網路開放。

### 6. Wireshark 擷取流程

1. 選擇正確的網路介面後按 **Start**。
2. 在郵件客戶端：
   - 發送一封測試郵件（SMTP）
   - 執行收信（POP3 或 IMAP）
3. 停止擷取並使用 Display Filter：
   - `smtp` 或 `tcp.port == 2525`
   - `pop` 或 `tcp.port == 8110`
   - 若使用非標準埠（2525/8110），記得對該埠「Decode As… → SMTP/POP」後再套 filter。

若使用 TLS/SSL（如 `smtps`、`pop3s`、`imaps`），只會看到 TLS 訊框，記錄時需說明協定名稱與加密狀態。

### 7. 報告建議內容

- **SMTP 截圖**：點選其中一個封包，展開 Simple Mail Transfer Protocol，標註 HELO/EHLO、MAIL FROM、RCPT TO、DATA 命令。
- **POP3/IMAP 截圖**：顯示收信命令（如 `USER`, `PASS`, `STAT`, `LIST`, `RETR` 或 `LOGIN`, `FETCH` 等）。
- **條列說明**：
  - 寄信：協定名稱（例：SMTP）、是否加密（無 / STARTTLS / SMTPS）
  - 收信：協定名稱（例：POP3、IMAP、POP3S…）、是否加密
  - 若只觀察到 TLS，須說明原因（例如伺服器強制加密）

### 8. 關閉伺服器

在執行伺服器的終端機按 `Ctrl+C` 即可停止。

