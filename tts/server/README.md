# Server giọng đọc cô giáo (VieNeu-TTS)

Server nhỏ đọc tiếng Việt bằng giọng nữ tự nhiên của [VieNeu-TTS v3 Turbo](https://huggingface.co/pnnbao-ump/VieNeu-TTS-v3-Turbo).
Model và các giọng có sẵn dùng giấy phép Apache-2.0, miễn phí kể cả khi dùng thương mại. Server chạy bằng CPU, không cần GPU.

- Mỗi câu chỉ phải tạo một lần. Sau đó server lưu file MP3 và trả về ngay.
- Lúc khởi động, server tạo sẵn khoảng 200 câu cố định của app (`phrases.txt`) ở chế độ chạy nền.
- App Bé Vui Học tự quay về giọng của máy khi server tắt hoặc mất mạng. Câu nào bé đã nghe một lần thì máy giữ lại, nên vẫn đọc được khi offline.

## Máy cần có

- Docker, máy 64-bit (x86 hoặc ARM), RAM từ 4 GB, ổ đĩa trống khoảng 3 GB.
- Đã chạy thử trên máy 4 nhân: lần đầu mỗi câu mất 0,4–1,3 giây, các lần sau trả về gần như ngay lập tức.

## 1. Chạy server

```bash
git clone https://github.com/nghia-luong/be-vui-hoc
cd be-vui-hoc/tts/server
docker compose up -d --build      # lần đầu tải model mất vài phút
curl localhost:7860/health        # thấy "ok": true là chạy được
```

Đổi giọng mặc định trong `docker-compose.yml` (`VOICE`). Giọng nữ có sẵn:
Ngọc Huyền, Mai Anh, Ngọc Linh, Quỳnh Anh, Trúc Ly, Đoan Trang (miền Bắc), Ngọc Trân (miền Trung),
Kim Thanh, Mỹ Duyên, Thùy Dung, Thục Đoan (miền Nam). Phụ huynh cũng đổi được giọng ngay trong app.

## 2. Mở server ra Internet bằng HTTPS (bắt buộc)

App chạy trên `https://nghia-luong.github.io`, nên server cũng phải có địa chỉ `https://`. Chọn một trong các cách miễn phí sau:

**a) Tailscale Funnel (dễ nhất, địa chỉ cố định):**
cài [Tailscale](https://tailscale.com/download), đăng nhập, rồi chạy

```bash
sudo tailscale funnel --bg 7860
```

Lệnh này in ra địa chỉ dạng `https://ten-may.ten-tailnet.ts.net`.

**b) Cloudflare Tunnel:**
`cloudflared tunnel --url http://localhost:7860` cho ngay một địa chỉ `https://….trycloudflare.com`.
Địa chỉ này đổi mỗi lần chạy lại. Muốn địa chỉ cố định thì cần một tên miền riêng gắn vào Cloudflare.

**Nếu không có máy nào bật suốt:** Oracle Cloud "Always Free" cho máy ảo ARM tối đa 4 nhân, 24 GB RAM, miễn phí.
Cài Docker lên máy đó rồi làm như bước 1 và 2.

> Hugging Face Spaces: từ giữa năm 2026, tài khoản miễn phí không còn chạy được Space dạng Docker/Gradio trên CPU nữa, nên không dùng cách này.

## 3. Gắn vào app

Mở Bé Vui Học, bấm **Giọng đọc**, dán địa chỉ `https://…` vào ô "Giọng cô giáo tự nhiên", rồi bấm **Kết nối**.
Muốn mọi máy tự dùng server này thì sửa `SRV_DEF` trong `index.html`.

## API

- `GET /health` trả về `{"ok": true, "voices": [...], "default": "..."}`
- `GET /tts?text=Đây là chữ a&voice=Ngọc Huyền` trả về file `audio/mpeg`

Biến môi trường: `VOICE`, `ALLOW_ORIGIN`, `CACHE_DIR`, `WARM_FILE`, `THREADS`, `PRECISION` (`fp32` hoặc `int8`; `int8` nhanh hơn nhưng cần CPU có VNNI).
Chạy `node tts/server/make_phrases.js` sau khi thêm bài mới vào app để cập nhật `phrases.txt`.
