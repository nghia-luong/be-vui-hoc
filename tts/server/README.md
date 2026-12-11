# Server giọng đọc cô giáo (VieNeu-TTS)

Server nhỏ đọc tiếng Việt bằng giọng nữ tự nhiên của [VieNeu-TTS v3 Turbo](https://huggingface.co/pnnbao-ump/VieNeu-TTS-v3-Turbo).
Model và các giọng có sẵn dùng giấy phép Apache-2.0, miễn phí kể cả khi dùng thương mại. Server chạy bằng CPU, không cần GPU.

- Mỗi câu chỉ phải tạo một lần. Sau đó server lưu file MP3 và trả về ngay.
- Lúc khởi động, server tạo sẵn khoảng 200 câu cố định của app (`phrases.txt`) ở chế độ chạy nền.
- App Bé Vui Học tự quay về giọng của máy khi server tắt hoặc mất mạng. Câu nào bé đã nghe một lần thì máy giữ lại, nên vẫn đọc được khi offline.

## Máy cần có

- Máy 64-bit (x86 hoặc ARM) có Docker, RAM từ 4 GB, ổ đĩa trống khoảng 3 GB.
- Đã chạy thử trên máy 4 nhân: lần đầu mỗi câu mất 0,4–1,3 giây, các lần sau trả về gần như ngay lập tức.

## Cách 1 (khuyên dùng): máy ảo miễn phí của Oracle Cloud

Gói "Always Free" của Oracle có máy ảo ARM 2 nhân, 12 GB RAM, chạy liên tục và không mất phí. Khi đăng ký, Oracle cần thẻ Visa/Master để xác minh, nhưng không trừ tiền.

1. Đăng ký tại <https://signup.cloud.oracle.com>. Nên chọn vùng **Singapore** hoặc **Japan** cho gần Việt Nam.
2. Vào **Compute › Instances › Create instance**:
   - Image: **Ubuntu 24.04**. Shape: **Ampere VM.Standard.A1.Flex**, 2 OCPU, 12 GB RAM (phần này miễn phí).
   - Bấm **Show advanced options › Management › Cloud-init script › Paste**, rồi dán toàn bộ nội dung file [`deploy/install.sh`](deploy/install.sh).
   - Bấm **Create**.
3. Mở cổng web: vào **Networking › Virtual cloud networks ›** (mạng của máy) **› Security Lists › Default › Add Ingress Rules**,
   Source CIDR `0.0.0.0/0`, TCP, Destination port `80,443`.
4. Đợi khoảng 15 phút để máy cài xong. Địa chỉ server là IP công khai của máy, đổi dấu chấm thành gạch ngang rồi thêm `.sslip.io`.
   Ví dụ máy có IP `140.238.1.2` thì địa chỉ là **`https://140-238-1-2.sslip.io`**. Mở địa chỉ này, thấy `"ok": true` là xong.

Nếu Oracle báo "Out of capacity" (hết máy ARM miễn phí, rất hay gặp ở Singapore), bạn để GitHub Actions tự thử tạo máy giúp:

1. Trên Oracle, tạo trước mạng bằng **Networking › Virtual cloud networks › Start VCN Wizard › Create VCN with Internet Connectivity**, đặt tên `text-to-speed-vcn`.
2. Bấm vào ảnh đại diện ở góc phải, chọn **User settings › Tokens and keys › API keys › Add API key**. Chọn **Generate API key pair**, bấm **Download private key**, rồi bấm **Add**.
3. Oracle hiện ra **Configuration file preview**, bạn chép toàn bộ đoạn đó.
4. Trên GitHub, vào **Settings › Secrets and variables › Actions › New repository secret** của repo này và tạo 2 secret:
   - `OCI_CONFIG`: dán đoạn vừa chép ở bước 3
   - `OCI_PRIVATE_KEY`: mở file `.pem` vừa tải về bằng Notepad, chép toàn bộ nội dung rồi dán vào
5. Vào tab **Actions › Oracle - tạo máy ảo miễn phí › Run workflow**.

Mỗi lần chạy, job thử tạo máy mỗi 5 phút trong khoảng 5 tiếng 40 phút, và tự chạy lại sau mỗi 6 tiếng. Job không bao giờ tạo trùng máy. Khi tạo được, job mở một issue báo IP (GitHub sẽ gửi email cho bạn) rồi tự tắt. Sau đó bạn nên xóa API key trên Oracle cho an toàn.

## Cách 2: máy tính ở nhà (bật liên tục)

```bash
git clone https://github.com/nghia-luong/be-vui-hoc
cd be-vui-hoc/tts/server
docker compose up -d --build      # lần đầu tải model mất vài phút
curl localhost:7860/health        # thấy "ok": true là chạy được
```

Sau đó mở server ra Internet bằng HTTPS, miễn phí, bằng một trong hai cách sau:
- **Tailscale Funnel** (địa chỉ cố định): cài [Tailscale](https://tailscale.com/download), rồi chạy `sudo tailscale funnel --bg 7860`. Lệnh này in ra địa chỉ dạng `https://ten-may.ten-tailnet.ts.net`.
- **Cloudflare Tunnel**: `cloudflared tunnel --url http://localhost:7860` cho địa chỉ `https://….trycloudflare.com`. Địa chỉ này đổi mỗi lần chạy lại.

> Hugging Face Spaces: từ giữa năm 2026, tài khoản miễn phí không còn chạy được Space dạng Docker/Gradio trên CPU nữa.

## Đổi giọng, tốc độ

Sửa `VOICE` và `SPEED` trong `docker-compose.yml`. `SPEED` mặc định là 0.85, tức chậm hơn giọng nói thường một chút để bé dễ nghe.
Giọng nữ có sẵn: Ngọc Huyền, Mai Anh, Ngọc Linh, Quỳnh Anh, Trúc Ly, Đoan Trang (miền Bắc), Ngọc Trân (miền Trung), Kim Thanh, Mỹ Duyên, Thùy Dung, Thục Đoan (miền Nam).
Trong app, 3 nút tốc độ gửi kèm tốc độ cho server: Rất chậm là 0.75, Chậm là 0.85, Vừa là 0.95.

## Gắn vào app

Mở Bé Vui Học, bấm **Giọng đọc**, dán địa chỉ `https://…` vào ô "Giọng cô giáo tự nhiên", rồi bấm **Kết nối**.
Muốn mọi máy tự dùng server này thì sửa `SRV_DEF` trong `index.html`.

## API

- `GET /health` trả về `{"ok": true, "voices": [...], "default": "..."}`
- `GET /tts?text=Đây là chữ a&voice=Ngọc Huyền&speed=0.85` trả về file `audio/mpeg`

Biến môi trường: `VOICE`, `SPEED`, `ALLOW_ORIGIN`, `CACHE_DIR`, `WARM_FILE`, `THREADS`, `PRECISION` (`fp32` hoặc `int8`; `int8` nhanh hơn nhưng cần CPU có VNNI).
Chạy `node tts/server/make_phrases.js` sau khi thêm bài mới vào app để cập nhật `phrases.txt`.
