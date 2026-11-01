# Kế hoạch 6 tuần — Smart Personal Finance Assistant

> **Đã thay thế:** dùng [Plan.pdf](Plan.pdf) (3 tuần cuối, 7 thành viên). Từ ADR 0005, hệ thống không dùng LLM trả phí.

Phạm vi: hoàn thành hệ thống (code + evaluation + tài liệu kỹ thuật). **Không gồm** report cuối và demo/slides.

Thời gian: **Tuần 1 bắt đầu thứ Hai 26/10/2026 → code freeze Chủ nhật 06/12/2026.**

## Phân nhóm

8 người chia thành 4 cặp, mỗi cặp sở hữu một mảng. Khoa vừa làm cặp D vừa làm integration và review.

| Cặp | Thành viên | Mảng phụ trách | Yêu cầu đề (R) |
|---|---|---|---|
| A — Làm sạch dữ liệu | Võ Lâm Khải, Hoàng Đôn Thiện Hòa | B2 dedup, B3 transfers, D2 clarification; **Hòa: lead evaluation** | R2, R8 |
| B — Phân loại & lời khuyên | Hoàng Thiện Nhân, Bùi Viết Thành | B4 classify (history + LLM gợi ý), D1 greedy recommend, baseline | R2, R4 |
| C — Đọc ảnh | Phan Đình Huy, Hoàng Thanh Tùng | OCR, parser screenshot, LLM fallback; **Tùng: lead safety (R7)** | R3, R4, R7 |
| D — Giọng nói & giao diện | Lê Quang Nhật, Nguyễn Đăng Khoa | Speech-to-text, Flutter app (ADR 0004); **Khoa: integration, review, kiến trúc** | R5, R6 |

Mọi người đều phải có commit code, test case và một phần tài liệu (theo yêu cầu "every member contributes across analysis, design, implementation, evaluation").

## Lịch theo tuần

### Tuần 1 (26/10 – 01/11) — Nền tảng & benchmark
| Ai | Việc | Xong khi |
|---|---|---|
| Tất cả | Cài môi trường, chạy `pytest` và app; đọc `pipeline.py` | Mỗi người có 1 PR nhỏ được merge |
| Khải + Khoa | Viết 8–12 use case + non-goals + success criteria (R1) | `docs/use-cases.md` |
| Hòa + Thành | Chuyển 36 item của worked example thành benchmark có nhãn (input → kết quả mong đợi) | `evaluation/benchmark/worked_example.json` |
| Khải | Thiết kế thuật toán dedup (độ giống merchant, ngưỡng) | Pseudocode + test case đang fail |
| Nhân | Viết test cho greedy recommend từ con số trong report (220k coffee, 150k delivery) | Test đang fail |
| Huy + Tùng | Thử Tesseract và PaddleOCR trên 5–10 ảnh hóa đơn tự tạo; chọn một | ADR 0002 |
| Nhật | Thử Vosk và Whisper với 5 câu nói tiếng Việt; chọn một | ADR 0003 |
| Khoa | Tạo issue cho cả 6 tuần trên GitHub Projects; bật branch protection | Board có đủ task |

### Tuần 2 (02/11 – 08/11) — Logic cốt lõi (Phase 2)
| Ai | Việc | Xong khi |
|---|---|---|
| Khải | `dedup.py`: gộp hóa đơn + tin nhắn ngân hàng | Highlands 45k chỉ tính 1 lần |
| Hòa | `transfers.py`: khớp số tiền ngược dấu giữa tài khoản của mình, cách ≤ 1 ngày | Cặp VCB −500k / MoMo +500k bị loại |
| Hòa + Khải | Luồng clarification: user trả lời câu hỏi → giao dịch được cập nhật | Test "tra tien" xác nhận → Income |
| Nhân + Thành | `recommend.py` greedy v1 (reduce + substitute) | Test tuần 1 pass |
| Huy | `ocr.py`: đọc ảnh, lấy số tiền cạnh "Total / Tổng cộng", ngày, merchant | Đọc đúng ảnh Highlands |
| Tùng | Parser screenshot GrabFood, Shopee, CGV, MoMo (từ text OCR) | 4 test pass |
| Nhật | `voice.py`: `transcribe()` + xử lý "hôm qua", ngày nói ra | 3 câu "ăn trưa 35 nghìn" → 105k |
| Khoa | UI: khu vực upload ảnh, nhập tay, ô trả lời câu hỏi | Chạy được trên dữ liệu text |

**Mốc:** Các item dạng text trong worked example cho ra đúng con số của report.

### Tuần 3 (09/11 – 15/11) — AI & đủ kênh nhập (Phase 4–5)
| Ai | Việc | Xong khi |
|---|---|---|
| Huy | Độ tin cậy OCR thấp → gọi LLM đa phương thức; timeout + retry | Ảnh mờ → hỏi lại user, không bịa số |
| Tùng | Kiểm tra JSON từ LLM (schema, số tiền phải khớp text); key trong `.env` | Test với LLM giả lập (mock) |
| Thành | Classify: nhớ lựa chọn cũ của user + LLM gợi ý cho merchant lạ | Merchant lạ → gợi ý → user chọn |
| Nhân | Greedy hoàn chỉnh; câu khuyên dạng template có số VND | Mọi lời khuyên có hành động + số tiền |
| Nhật | Nút micro trong UI → speech-to-text → pipeline | Nói một câu → ra giao dịch |
| Khoa | Router (R5): chọn reader theo loại input, fallback khi reader lỗi | Sơ đồ + test routing |
| Khải + Hòa | Hỗ trợ cặp C/D: viết test tích hợp cho các kênh mới | — |

**Mốc:** Cả 36 item của worked example chạy end-to-end qua UI.

### Tuần 4 (16/11 – 22/11) — Đánh giá lần 1 & an toàn
| Ai | Việc | Xong khi |
|---|---|---|
| Hòa | `run_eval.py` tính metric: độ chính xác trích xuất, không đếm trùng, tổng khớp, lời khuyên hợp lệ | Bảng metric v1 |
| Thành | Cài baseline ngây thơ (mục 3.4) để so sánh | Bảng baseline vs main |
| Khải + Nhân | Phân tích lỗi theo error taxonomy | `evaluation/error-analysis-v1.md` |
| Tùng | R7: validate input, giới hạn kích thước file, prompt injection trong ảnh, quyền riêng tư | `docs/risk/` + red-team test |
| Huy + Nhật | Bộ test **mới** ~30 item chưa từng thấy (tin nhắn ngân hàng khác, ảnh khác, giọng nói khác) | `evaluation/benchmark/unseen.json` |
| Khoa | Sơ đồ system-context, component, sequence; interface contracts | `docs/architecture/` |

**Mốc:** Có số đo thật trên cả 2 bộ test.

### Tuần 5 (23/11 – 29/11) — Vòng cải tiến
| Ai | Việc | Xong khi |
|---|---|---|
| Mỗi cặp | Sửa 2–3 lỗi lớn nhất thuộc mảng của mình theo error analysis | Metric before/after |
| Hòa | Chạy lại eval, ghi before/after | `evaluation/improvement-cycle.md` |
| Tùng + Thành | Chạy lại red-team, ghi các rủi ro còn chưa xử lý | Failure & Risk Pack hoàn chỉnh |
| Nhật + Khoa | Hoàn thiện UI: thông báo lỗi rõ ràng, trạng thái đang xử lý, xuất CSV | — |

**Mốc:** Ít nhất một vòng cải tiến có bằng chứng (yêu cầu R8).

### Tuần 6 (30/11 – 06/12) — Ổn định & bàn giao
| Ai | Việc | Xong khi |
|---|---|---|
| Tất cả | Chỉ sửa bug, không thêm tính năng; regression test cho mọi bug đã sửa | CI xanh |
| Khải + Nhân | Cài thử trên máy sạch, chỉ theo README | Chạy được không cần hỏi |
| Hòa | Đóng băng Evaluation Pack | — |
| Mỗi cặp | Viết phần tài liệu kỹ thuật của mảng mình (dùng cho report sau) | `docs/modules/<mảng>.md` |
| Khoa | Tag `v1.0`, tổng hợp contribution summary | Release v1.0 |

## Quy trình hằng tuần

- **Họp:** đầu tuần chốt việc, giữa tuần 15 phút báo cáo nhanh. Khoa ghi `docs/logbook/week-NN.md`.
- **Git:** mỗi task một branch, PR vào `main`, một người **ở cặp khác** review, CI phải xanh.
- **Mỗi PR có test.** Con số kiểm tra lấy từ worked example hoặc benchmark.
- **AI tool:** ghi vào `docs/logbook/ai-usage.md`.
- **Dữ liệu:** chỉ dùng dữ liệu tự tạo; ảnh và tin nhắn thật phải che số tài khoản trước khi commit.

## Rủi ro kế hoạch

| Rủi ro | Cách xử lý |
|---|---|
| OCR tiếng Việt kém | Tuần 1 đã thử 2 công cụ; dự phòng bằng LLM |
| Hết quota / chậm API LLM | Mock trong test; LLM chỉ là fallback |
| Một cặp bị trễ | Tuần 6 là buffer; cặp A hỗ trợ ở tuần 3 |
| Overfit worked example | Bộ test unseen ở tuần 4 |
