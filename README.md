# Smart Personal Finance Assistant

CSC10014 Computational Thinking 2026 — **Group 4**, HCMUS.

Turns a month of scattered money records — voice notes, manual entries and evidence
(bank SMS, receipts, e-wallet screenshots) — into one clean transaction list, a monthly
summary, per-category budget status and concrete savings advice. It asks the user instead
of guessing when something is missing, unreadable or ambiguous.

**Approach:** hybrid — deterministic rules for every number, AI only for reading hard inputs
(see [ADR 0001](docs/adr/0001-hybrid-approach.md) and [ADR 0005](docs/adr/0005-llm-provider.md)). Scope: one user, one calendar month,
VND only, six categories (Food, Transport, Education, Entertainment, Shopping, Other).

## Hướng dẫn chạy (từng bước)

Phần này dành cho người chưa từng chạy project Python hay Flutter. Hướng dẫn dùng **Windows
10/11** và **PowerShell**. Máy tính đóng vai trò server; app mở bằng trình duyệt, trên chính
máy tính đó hoặc trên điện thoại.

**Cần chuẩn bị:** kết nối Internet (lần đầu tải khoảng 2–3 GB gồm Flutter, thư viện Python và
model nhận dạng giọng nói) và khoảng 5 GB ổ cứng trống.

> Các khối lệnh bên dưới: copy **từng dòng**, dán vào PowerShell, bấm Enter, đợi chạy xong
> rồi mới dán dòng tiếp theo.

### Bước 1. Cài Python

1. Vào <https://www.python.org/downloads/> và tải bản Python 3.12 (hoặc mới hơn, tối thiểu 3.10).
2. Chạy file cài đặt. Ở màn hình đầu tiên, **tick ô "Add python.exe to PATH"**, rồi bấm
   **Install Now**.
3. Kiểm tra: mở **PowerShell** (bấm phím Windows, gõ `PowerShell`, bấm Enter) và chạy:

   ```powershell
   python --version
   ```

   Thấy `Python 3.12.x` (hoặc 3.10 trở lên) là được.

### Bước 2. Cài Flutter (để build giao diện app)

1. Vào <https://docs.flutter.dev/get-started/install/windows>, tải file `.zip` của Flutter SDK
   (bản stable).
2. Giải nén vào `C:\src\`, để có thư mục `C:\src\flutter`. Đừng giải nén vào `C:\Program Files`.
3. Thêm Flutter vào PATH. Chạy dòng này trong PowerShell:

   ```powershell
   [Environment]::SetEnvironmentVariable("Path", [Environment]::GetEnvironmentVariable("Path", "User") + ";C:\src\flutter\bin", "User")
   ```

4. **Đóng PowerShell, mở lại**, rồi kiểm tra (lần đầu có thể mất 1–2 phút):

   ```powershell
   flutter --version
   ```

   Thấy `Flutter 3.x.x • channel stable` là được.

### Bước 3. (Không bắt buộc) Cài Tesseract để đọc ảnh hoá đơn

Bỏ qua bước này thì app vẫn chạy, chỉ có tab **Scan** báo chưa cài và cho nhập tay.

1. Vào <https://github.com/UB-Mannheim/tesseract/wiki> và tải bản cài cho Windows.
2. Khi cài, ở mục **Additional language data**, tick **Vietnamese**.
3. Nếu sau này Scan vẫn báo chưa cài, ghi đường dẫn vào file `.env` (xem Bước 5):
   `TESSERACT_CMD=C:\Program Files\Tesseract-OCR\tesseract.exe`

### Bước 4. Lấy mã nguồn

- **Có Git:** chạy `git clone https://github.com/VLKhai/Group4-Computational-Thinking.git`
- **Không có Git:** vào <https://github.com/VLKhai/Group4-Computational-Thinking>, bấm
  **Code → Download ZIP**, rồi giải nén.

Sau đó vào thư mục project trong PowerShell. Thay đường dẫn cho đúng chỗ bạn để project:

```powershell
cd C:\Users\<tên-bạn>\Downloads\Group4-Computational-Thinking
```

Mẹo: trong File Explorer, mở thư mục project, gõ `powershell` vào thanh địa chỉ rồi bấm Enter.
PowerShell sẽ mở sẵn ở đúng thư mục đó.

### Bước 5. Cài thư viện Python (chỉ làm lần đầu)

```powershell
python -m venv .venv
.venv\Scripts\activate
pip install -r requirements-dev.txt
copy .env.example .env
```

- Dòng 1 tạo môi trường Python riêng cho project, nằm trong thư mục `.venv`.
- Dòng 2 bật môi trường đó. Đầu dòng lệnh sẽ hiện `(.venv)`.
- Dòng 3 cài thư viện, mất vài phút.
- Dòng 4 tạo file cấu hình `.env`. Có thể để nguyên.

Nếu dòng 2 báo lỗi *"running scripts is disabled on this system"*, chạy dòng sau, gõ `Y` rồi
bấm Enter, sau đó chạy lại dòng 2:

```powershell
Set-ExecutionPolicy -Scope CurrentUser RemoteSigned
```

### Bước 6. Build giao diện app

Làm lần đầu, và làm lại mỗi khi code trong thư mục `mobile/` thay đổi. Mất khoảng 1–2 phút.

```powershell
cd mobile
flutter pub get
flutter build web --release
cd ..
```

Thấy `√ Built build\web` là xong.

### Bước 7. Chạy trên máy tính

```powershell
.venv\Scripts\activate
uvicorn --app-dir src finance_assistant.api:app --port 8000
```

Khi thấy `Uvicorn running on http://127.0.0.1:8000` là server đã chạy. **Để nguyên cửa sổ
PowerShell này**; đóng nó là app ngừng chạy.

1. Mở Chrome hoặc Edge, vào <http://localhost:8000>.
2. Bấm **Next** qua 3 trang chào, rồi bấm **Get started**.
3. Chọn **Create account**, nhập tên, email và mật khẩu (ít nhất 8 ký tự), rồi bấm
   **Create account**. Lần sau dùng tab **Sign in**.
4. Muốn có sẵn dữ liệu để xem thử: bấm nút ⚙ góc trên bên phải, chọn **Load the sample month**.
5. Thử giọng nói: bấm **Speak**, bấm nút micro, cho phép trình duyệt dùng micro, nói
   *"Hôm qua ăn phở 35 nghìn"*, bấm lại để dừng, rồi bấm **Add**. Lần nói đầu tiên mất thêm
   vài phút vì server tải model nhận dạng giọng nói (khoảng 500 MB).

Tắt server: quay lại cửa sổ PowerShell và bấm **Ctrl+C**.

### Bước 8. Chạy trên điện thoại

Điện thoại và máy tính phải **bắt cùng một mạng Wi-Fi**. Trong PowerShell ở thư mục project
(tắt server ở Bước 7 trước nếu nó đang chạy):

```powershell
.venv\Scripts\activate
python scripts/serve_phone.py
```

1. Script in ra một địa chỉ dạng `https://192.168.1.x:8443`. Mở địa chỉ đó bằng Chrome trên
   điện thoại.
2. Trình duyệt cảnh báo kết nối không an toàn: bấm **Nâng cao (Advanced)** → **Tiếp tục
   (Proceed)**. Cảnh báo này xuất hiện vì máy tính tự tạo chứng chỉ; trang phải chạy HTTPS thì
   điện thoại mới cho dùng micro.
3. Nếu Windows hỏi có cho Python truy cập mạng không, chọn **Allow** cho mạng **Private**.
4. Dùng app như ở Bước 7.

`python scripts/serve_phone.py --build` vừa build lại giao diện (Bước 6) vừa chạy server.

### Những lần chạy sau

Chỉ cần mở PowerShell ở thư mục project và chạy:

```powershell
.venv\Scripts\activate
uvicorn --app-dir src finance_assistant.api:app --port 8000
```

(hoặc `python scripts/serve_phone.py` để dùng điện thoại). Nếu vừa cập nhật code mới
(`git pull`), chạy thêm `pip install -r requirements-dev.txt` và Bước 6 trước.

### Gặp lỗi?

| Thông báo | Cách xử lý |
|---|---|
| `python` / `flutter` *is not recognized* | Chưa thêm vào PATH (Bước 1 tick ô PATH, Bước 2 mục 3). Cài lại hoặc thêm PATH, rồi **mở lại PowerShell**. |
| *running scripts is disabled on this system* | Chạy `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned`, gõ `Y`. |
| `uvicorn` *is not recognized* | Chưa bật môi trường: chạy `.venv\Scripts\activate` trước. |
| *address already in use* / *only one usage of each socket address* | Đã có server khác chạy ở cổng 8000. Tắt nó, hoặc đổi cổng: `--port 8001` và mở <http://localhost:8001>. |
| Trang báo *"Can't reach the server"* | Cửa sổ chạy server đã bị đóng hoặc tắt. Chạy lại Bước 7. |
| Trang trắng hoặc `{"detail":"Not Found"}` | Chưa build giao diện. Làm Bước 6. |
| Điện thoại không mở được trang | Kiểm tra cùng Wi-Fi; cho Python qua Windows Firewall (Windows Security → Firewall → Allow an app → tick Python ở Private). |
| Không bấm được micro trên điện thoại | Phải mở bằng địa chỉ `https://` từ `serve_phone.py`, và cho phép micro khi trình duyệt hỏi. |
| Scan báo *"Receipt reading is not set up"* | Chưa cài Tesseract tiếng Việt (Bước 3). Có thể nhập tay. |
| Voice báo *"speech model could not be loaded"* | Lần đầu cần Internet để tải model. Kiểm tra mạng rồi thử lại. |

### Ghi chú

- Mặc định, OCR và nhận dạng giọng nói chạy trên máy tính; lần đầu tải model Whisper cần Internet.
  Có thể bật Groq vision dự phòng cho hoá đơn bằng `GROQ_RECEIPT_FALLBACK=true` trong `.env`;
  khi bật, ảnh hoá đơn sẽ được gửi tới Groq. Đổi kích thước Whisper bằng `WHISPER_MODEL`
  (`base` nhanh hơn, `medium` chính xác hơn).
- Tài khoản chỉ dùng để mở khoá app. Tài khoản lưu ở `data/users.json` (không đưa lên git, mật
  khẩu đã được băm). Dữ liệu giao dịch lưu trong trình duyệt, nên mọi người dùng chung một trình
  duyệt sẽ thấy chung dữ liệu.
- Server không có lớp bảo vệ riêng cho API, nên chỉ chạy trên mạng tin cậy (Wi-Fi nhà, phòng lab).

## Run (development)

Requires Python 3.10+; Flutter for working on the app. macOS / Linux activate the environment
with `source .venv/bin/activate`.

```bash
uvicorn --app-dir src finance_assistant.api:app --reload --host 0.0.0.0  # API for the app
flutter run -d chrome                # in mobile/: app in Chrome, with the Test Lab tab
python evaluation/run_eval.py        # pipeline on the sample, printed to the terminal
pytest                               # tests
ruff check src tests app evaluation  # lint
```

To run the app and test your module in its Test Lab, see
[docs/testing-in-app.md](docs/testing-in-app.md). Release builds hide the Test Lab; build with
`--dart-define=SHOW_LAB=true` to keep it.

## Project structure

```
mobile/                 Flutter app (web for phones, Android)
app/                    Earlier Streamlit prototype
config/                 Budget/preferences example, keyword dictionary
data/samples/           Synthetic inputs (worked example from the proposal)
data/raw/               Your real data — gitignored, never committed
scripts/serve_phone.py  HTTPS server for using the app on a phone
src/finance_assistant/
  models.py             Transaction, Draft, Question, ... (Report §3.3)
  router.py             Picks a reader for each input, with a fallback (R5)
  readers/              Stage A: bank SMS, manual entry, voice, OCR
  logic/                Stages B–D: normalise, dedup, transfers, classify, summary, advice
  pipeline.py           MonthlyFinanceReport (Report §3.4)
  accounts.py           Sign-up / sign-in with hashed passwords
  api.py                FastAPI layer used by the app
tests/                  pytest
evaluation/             Benchmark + evaluation script
docs/                   Architecture, ADRs, risk pack, team logbook
```

## Roadmap (Report §4 implementation plan)

- [x] Phase 1 — Data model + parsers for bank messages and manual entries
- [x] Phase 2 — Dedup, internal-transfer and clarification rules
- [x] Phase 3 — Keyword classifier + summary + budget status
- [x] Phase 4 — Greedy recommendation algorithm
- [x] Phase 5 — OCR for images; speech-to-text for voice
- [x] Phase 6 — Full interface (microphone button, uploads)
- [ ] Evaluation on unseen data, error analysis and an improvement cycle (R8)

## Team

| Student ID | Name |
|---|---|
| 23125084 | Nguyễn Đăng Khoa (leader) |
| 19125095 | Phan Đình Huy |
| 23125083 | Võ Lâm Khải |
| 23125035 | Hoàng Đôn Thiện Hòa |
| 25125031 | Hoàng Thiện Nhân |
| 25125047 | Lê Quang Nhật |
| 25125065 | Bùi Viết Thành |
| 20125123 | Hoàng Thanh Tùng |

## Rules for contributors

- Work on a branch, open a PR into `main`; CI must pass.
- Never commit `.env`, API keys or real financial data.
- Log AI-tool usage in [docs/logbook/ai-usage.md](docs/logbook/ai-usage.md).
