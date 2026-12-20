# Phân Tích & Thiết Kế: Nhảy Biến Thiên (Fake Jump / Hold Jump), Thanh Thể Lực & Chống Spam Lưới

> Tài liệu phân tích dựa trên thông số thực tế hiện tại trong `src/data/badminton_physics.gd`, `src/gameplay/player/player_unit.gd`, `src/input/pc_input_provider.gd`, `src/sim/input_frame.gd` và `src/ui/hud/match_hud.gd`.

---

## 0. Chẩn Đoán Nhanh: Vì Sao Chiến Thuật "Cắm Lưới Spam Nhảy Đập" Đang Vô Địch?

| Yếu tố hiện tại trong game | Thông số hiện tại | Hệ quả thực tế trong trận |
|---|---|---|
| Độ cao nhảy | `jump_velocity = 7.95`, `gravity = 21.0`, treo đỉnh `0.64x` | Chân nhân vật bay cao tới **~1.72m** (cao hơn cả lưới `1.55m`!). |
| Trần với cầu trên không | `racket_center_y (3.34m) + max_y (2.18m)` = **~5.52m** | Cầu lốp cao vút qua đầu vẫn bị kẻ đứng lưới nhảy vớt ngược lại. |
| Hình dạng vùng đánh | Hình trụ tròn đều 360° bán kính **1.80m** | **Cầu đã bay qua sau lưng 1.6–1.7m** vẫn nhảy lên đánh ngược lại được. |
| Chi phí Nhảy / Đánh | **0 thể lực**, **0s hồi nhảy**, đánh hụt chỉ nghỉ `0.25s` | Chạm đất là nhảy tiếp ngay lập tức, spam chuột liên tục không bị phạt. |
| Điều kiện `NET KILL!` | Mọi quả cầu cao `>= 1.56m` trong vùng `|z| <= 2.45m` | Biến cả cầu lốp bổng phòng thủ thành cú đập chớp nhoáng `0.38s`. |

---

## 1. Phân Tích Cơ Chế "Nhấn Nhanh Space = Fake Nhảy · Giữ Space = Nhảy Cao Hơn"

Đây là một ý tưởng **rất hay và rất "cầu lông"** — ngoài đời các tay vợt chuyên nghiệp liên tục dùng động tác nhún giả (*split-step / fake jump*) để lừa đối thủ phán đoán nhầm hướng đập rồi bỏ nhỏ hoặc đẩy cầu sâu.

Tuy nhiên, có **2 cách triển khai kỹ thuật khác hẳn nhau về cảm giác bấm phím**, nhất là khi chơi Online ở ping ~140ms:

### Phương Án A: Nhảy Cắt Lực Theo Độ Giữ (*Variable Jump-Cut*, kiểu Mario / Hollow Knight) — **KHUYẾN NGHỊ**

- **Cách hoạt động:**
  1. Ngay khung hình đầu tiên bấm `Space` (**0ms trễ**): nhân vật bật nhún lên ngay với vận tốc khởi đầu vừa phải.
  2. **Nhả `Space` nhanh (`< 0.11s`) — FAKE JUMP (Nhảy giả / Hop thấp):**
     - Khi nhả phím sớm, lực bay lên lập tức bị cắt mạnh (tăng trọng lực rơi xuống nhanh).
     - Nhân vật chỉ bật nhẹ khoảng **`0.22 – 0.30m`** (đủ tạo động tác nhấc chân + giơ vợt dọa đập!), đáp đất rất nhanh trong `~0.24s`.
     - **Chỉ tốn rất ít thể lực (`~8`)** và không kích hoạt được `Jump Smash` uy lực tối đa (nếu bấm đánh trong lúc Fake Jump chỉ ra cú đánh thường / Drive hoặc bỏ nhỏ lừa nhịp!).
  3. **Giữ `Space` (`0.11s → 0.26s`) — NHẢY THẬT (Càng giữ càng cao, tới trần tối đa):**
     - Trong lúc vẫn giữ `Space` (tối đa `0.26s`), lực bật được duy trì mượt để nhân vật đạt độ cao tương ứng độ giữ:
       - Giữ vừa (`~0.16s`): nhảy trung bình **`~0.60m`** (tốn `~18` thể lực) — đủ bắt cầu tạt cao hoặc đập nhanh.
       - Giữ hết cỡ (`~0.26s`): nhảy tối đa **`~0.95 – 1.05m`** (tốn `~28` thể lực) — mở trọn vẹn cửa sổ **MAX JUMP SMASH** (đỉnh vợt chạm `~3.05m`, nhưng **không bao giờ chạm tới cầu lốp cao 3.8–4.5m**!).
- **Vì sao Phương Án A vượt trội:**
  - **Độ trễ 0ms:** Bấm là nhân vật phản hồi ngay, đánh cầu tốc độ cao cực kỳ nhạy tay.
  - **Cực nhẹ cho mạng Online:** Chỉ cần dùng thêm **1 bit** trong `InputFrame.action_bits` (`ACTION_JUMP_HELD`), không tăng thêm byte nào, máy khách dự đoán 0ms mượt tuyệt đối.
  - **Đúng chất tâm lý chiến:** Đối thủ thấy bạn bắt đầu nhấc chân giơ vợt là giật mình lùi thủ smash — nhưng bạn nhả Space sớm đáp xuống nhẹ nhàng rồi bỏ nhỏ sát lưới!

### Phương Án B: Gồng Trên Sàn Rồi Nhả Mới Nhảy (*Charge-and-Release*)

- **Cách hoạt động:** Nhấn giữ `Space` thì nhân vật khuỵu gối gồng tại chỗ (`0 → 0.35s`), nhả ra mới bật nhảy theo mức gồng; nhấn nhanh `< 0.12s` thì chỉ nhún người giả vờ mà không rời đất.
- **Nhược điểm nghiêm trọng trong cầu lông:**
  - Tạo ra **độ trễ bắt buộc `150–300ms`** trước khi nhân vật rời mặt đất → khi cần nhảy bắt một pha cầu bất ngờ, người chơi sẽ thấy nút Space bị "ì / trễ", cộng thêm ping Online 140ms thì rất khó căn timing.
  - Phải vừa giữ Space vừa di chuyển tránh cầu, dễ gãy nhịp tay trái trên bàn phím `WASD`.

### Tóm Tắt So Sánh 2 Phương Án Nhảy

| Tiêu chí | Phương Án A (Nhảy cắt lực — Khuyến nghị) | Phương Án B (Gồng rồi nhả) |
|---|---|---|
| Độ nhạy khi bấm `Space` | **Tức thì (0ms)** | Trễ 150–300ms mới rời đất |
| Hiệu ứng Fake Jump | Nhảy nhún thấp `0.25m` + giơ vợt dọa đập, đáp đất cực nhanh | Nhún gối tại chỗ không rời đất |
| Độ khó làm quen | Rất tự nhiên (giống hầu hết game hành động) | Khó căn timing với cầu bay nhanh |
| Tương thích Online 140ms | **Rất tốt** (chỉ thêm 1 bit giữ phím) | Dễ lệch timing giữa Khách và Chủ |
| Điều khiển trên Mobile | Chạm nhanh nút Nhảy = Fake, giữ = Nhảy cao | Dễ bị nhầm khi vuốt định hướng |

### Luật Chống Lạm Dụng Cho Cả Fake Jump Lẫn Nhảy Cao
- **Fake Jump không miễn phí:** Vẫn tốn `~8` thể lực + **khóa nhảy kế tiếp `0.25s`** sau khi tiếp đất, để người chơi không thể nhấp Space 5 lần/giây gây rối mắt.
- **Nhảy trung bình / cao có thời gian hồi chân (*Landing Recovery*):** Sau khi đáp đất từ nhảy thật, phải chờ **`0.45 – 0.60s`** mới được nhảy tiếp (vẫn chạy và đánh cầu trên mặt đất bình thường, chỉ chặn spam nhảy liên thanh).
- **Nhảy cao giảm tốc độ lùi ngay khi tiếp đất (`0.15s` nhẹ):** Nhảy bừa ở lưới mà hụt cầu sẽ mất nửa nhịp chân để quay về sân sau → phạt đúng chiến thuật cắm lưới!

---

## 2. Phân Tích & Các Gợi Ý Giải Quyết Hệ Thống Thanh Thể Lực (Stamina)

### 2.1. Bài Toán Quan Trọng Nhất Khi "Đánh Cầu Cũng Tốn Thể Lực"

Khi đánh cầu cũng làm giảm thanh thể lực, có **2 cái bẫy thiết kế** cần tránh:
1. **Bẫy 1 — Trừ quá nặng ở mọi cú đánh:** Cầu lông hấp dẫn nhất ở những pha đôi công dài 12–20 chạm. Nếu đánh `Clear` (phông cầu) hay `Drop` (bỏ nhỏ) bình thường mà tốn `15–20` thể lực thì chỉ sau 5 chạm cả 2 bên đều kiệt sức, trận đấu trở nên chậm chạp và ức chế.
2. **Bẫy 2 — Khóa cứng nút đánh khi hết thể lực:** Nếu hết thể lực mà bấm chuột đánh không ra vợt, người chơi sẽ tưởng game bị lag hoặc kẹt phím.

**Giải pháp gốc rễ:**
- Phân tầng chi phí thể lực **theo cường độ động tác** (đánh kỹ thuật nhẹ tốn rất ít; đập mạnh / nhảy / lướt / đánh hụt tốn nặng).
- Khi cạn thể lực: **KHÔNG khóa nút đánh thường**, mà **khóa các động tác bùng nổ (Nhảy cao, Lướt)** và **giảm lực cú đánh + giảm tốc độ chạy** → người chơi vẫn cứu cầu được bằng kỹ thuật phòng thủ, nhưng hoàn toàn mất quyền áp đảo!

---

### 2.2. Bảng Chi Phí Thể Lực Đề Xuất (Thang `0 – 100`)

| Hành động | Mức tốn thể lực | Ghi chú & Mục đích cân bằng |
|---|---:|---|
| Đánh thường trúng cầu (`Clear` / `Drop`) | **-4** | Nhẹ hơn lượng hồi giữa 2 chạm (~1.0–1.4s), giữ được rally dài kỹ thuật. |
| Đánh tạt nhanh (`Drive`) | **-7** | Tăng áp lực nhịp nhanh thì tiêu hao nhiều hơn phông cầu cao. |
| Đập đứng / `Net Kill` | **-10** | Ép đối thủ liên tục sẽ tiêu hao dần lợi thế thể lực. |
| **Fake Jump** (nhấn nhanh `Space`) | **-8** | Đủ rẻ để dùng làm đòn tâm lý, đủ tốn để không spam vô hạn. |
| **Nhảy trung bình → Nhảy tối đa** (giữ `Space`) | **-16 → -26** | Tỷ lệ mượt theo độ cao nhảy thực tế. |
| **Jump Smash** (giữ `Space` + đập trên không) | **-26 (nhảy) + -10 (đập) = -36** | Tối đa chỉ thực hiện được **2–3 cú Jump Smash liên tiếp** trước khi phải đổi nhịp hồi sức! |
| **Lướt (`Dash` / 2x phím / Rescue-Dash)** | **-22** | Chung thanh thể lực với Nhảy → buộc phải chọn giữa công (nhảy) và thủ (lướt). |
| **Đánh hụt / Spam chuột (`Whiff`)** | **-12** (+ nghỉ vợt `0.42s`) | Phạt trực tiếp hành vi bấm đánh liên tục ở lưới! |
| **Cú đánh chuẩn `PERFECT!` / Đỡ thành công Smash** | **+6 (Hồi thưởng)** | Thưởng người chơi căn nhịp chuẩn và phòng thủ hay thay vì spam! |

---

### 2.3. Cơ Chế Hồi Thể Lực (Regeneration)

- **Độ trễ bắt đầu hồi (*Regen Delay*):**
  - Sau cú đánh thường trúng cầu: **`0.20s`** (hồi lại rất nhanh để rally mượt).
  - Sau Nhảy thật / Lướt / Đánh hụt: **`0.55s`** (tạo khoảng hở rõ ràng để chống spam).
- **Tốc độ hồi theo trạng thái di chuyển:**
  - Đứng yên giữ vị trí trung tâm: **`+30 / giây`** (khuyến khích kiểm soát vị trí tốt ở giữa sân thay vì chạy tán loạn).
  - Đang chạy trên sân: **`+19 / giây`**.
  - Đang ở trên không: **`0 / giây`** (chỉ hồi khi chân chạm đất).
- **Khi sang điểm mới (`SERVE`):** Hồi đầy lại **`100%`** ngay lập tức, để mỗi pha bóng mới đều công bằng, tránh cảnh người thua điểm trước bị thiếu lực thua liên tiếp.

---

### 2.4. 3 Gợi Ý Phong Cách Xử Lý Khi Cạn Thể Lực (Để Bạn Chọn)

#### Gợi Ý 1 — **"Nhịp Thở VĐV" (Soft Fatigue + Ngưỡng Kiệt Sức)** — *KHUYẾN NGHỊ CÂN BẰNG NHẤT*
Chia thanh thể lực làm 3 vùng trạng thái rõ ràng trực quan:
- **Vùng Xanh (`35 – 100`):** Bình thường 100% tốc độ, mở đủ Nhảy cao, Lướt, Jump Smash.
- **Vùng Vàng (`15 – 34` — Bắt đầu hụt hơi):**
  - Chạy chậm nhẹ `-8%`, cú đập mất bớt độ cắm (`tf` chậm hơn ~8%).
  - Vẫn dùng được Fake Jump & đánh thường.
- **Vùng Đỏ (`0 – 14` — Kiệt sức / *Exhausted*):**
  - Thanh thể lực nháy đỏ + hiện icon giọt mồ hôi nhỏ cạnh nhân vật.
  - **Tạm khóa Nhảy cao và Lướt** cho tới khi hồi vượt ngưỡng **`25%`** (tránh kiểu vừa nhích lên 1% lại spam tiếp ngay!).
  - Tốc độ chạy giảm `-16%`; bấm `LMB` lúc kiệt sức chỉ ra cú phông phòng thủ (`Clear`) chứ không ra được Smash/Net Kill mạnh.
- **Ưu điểm:** Dễ hiểu ngay từ trận đầu, không bao giờ gây cảm giác "liệt nút đánh", nhưng ai spam nhảy đập 3 lần liên tiếp ở lưới sẽ rơi thẳng xuống Vùng Đỏ và bị đối thủ lốp sâu ăn điểm ngay.

#### Gợi Ý 2 — **"Chống Spam Nhân Hệ Số" (*Stamina + Spam Heat* — Trị Riêng Kẻ Spam)**
- Giữ chi phí cơ bản **nhẹ hơn** cho lối chơi bình thường (Clear `-3`, Nhảy `-20`), nhưng thêm một biến ẩn **Nhiệt Spam (`spam_heat`)** tích tụ nếu người chơi **nhảy liên tiếp hoặc đánh hụt liên tiếp trong vòng `2.2 giây`**:
  - Lần 1: chi phí `1.0x`, khóa nhảy sau tiếp đất `0.40s`.
  - Lần 2 liên tiếp: chi phí **`1.45x`**, khóa nhảy `0.70s`, độ cao nhảy giảm còn `80%`.
  - Lần 3 liên tiếp: chi phí **`2.0x`**, khóa nhảy `1.10s`, độ cao nhảy giảm còn `60%`!
- **Ưu điểm:** Người chơi đánh kỹ thuật bình thường gần như không bị gò bó, nhưng ai cố tình spam nhảy-đánh ở lưới sẽ bị hụt hơi và mất độ cao nhảy cực nhanh ngay ở nhịp thứ 2–3!
- **Gợi ý đặc biệt:** Có thể **kết hợp Gợi Ý 1 + Gợi Ý 2** để vừa có chiều sâu quản lý thể lực, vừa khóa chết spam!

#### Gợi Ý 3 — **"Mô Phỏng Khắc Nghiệt" (*Hard Sim*)**
- Trừ thể lực mạnh cho cả chạy nhanh (giữ hướng chạy lâu tiêu hao dần `~4/giây`), đánh thường `-6`, đập `-16`, không có hoàn thể lực khi đánh `PERFECT!`, và chỉ hồi `65%` (không đầy `100%`) khi sang điểm mới nếu pha trước kéo dài trên 15 chạm.
- **Ưu điểm:** Rất giống thi đấu cầu lông thực tế 3 set.
- **Nhược điểm:** Dễ gây mệt mỏi cho người chơi giải trí và khó cân bằng với Bot/người mới.

---

## 3. Khớp Đồng Bộ Với Sửa Chiều Cao Nhảy & Vùng Đánh Có Hướng (Khắc Chế Tận Gốc Cắm Lưới)

Thanh thể lực chỉ phát huy tối đa khi đi kèm **3 điều chỉnh vật lý** sửa đúng lỗi "cầu đã qua người vẫn nhảy lên đánh ngược lại":

| Thông số | Hiện tại (đang bị khai thác) | Đề xuất mới (khớp hình ảnh & thực tế) |
|---|---|---|
| Đỉnh chân khi nhảy hết cỡ | `~1.72m` (`jump_velocity = 7.95`, treo `0.64x`) | **`~0.95 – 1.00m`** (`jump_velocity ≈ 6.35`, treo nhẹ `0.85x`) |
| Trần với vợt trên không | `~5.52m` (vớt được cả cầu lốp cao!) | **`~3.00 – 3.10m`** (đập cầu bổng tầm trung cực đẹp, **không vớt được cầu lốp 3.8–4.5m**) |
| Vùng đánh **phía trước mặt** | `1.80m` | **`1.48m`** (trên đất) / **`1.55m`** (trên không) — vẫn dễ chịu, không hụt oan |
| Vùng đánh **phía sau lưng** | `1.80m` (quá ảo!) | **`0.52m`** (trên đất) / **`0.38m`** (trên không) — cầu đã qua lưng là **không đánh ngược được** |
| Vùng kích hoạt `NET KILL!` | `|z| <= 2.45m` và `y >= 1.56m` (không giới hạn trần) | **`|z| <= 2.00m`**, cầu ở **phía trước mặt** và cao **`1.55m – 2.55m`** thôi |

### Vòng Khắc Chế Chiến Thuật Chuẩn Cầu Lông Sau Khi Áp Dụng
1. Đối thủ **lên sát lưới rình chụp cầu** → bạn bấm **LMB (Clear / Phông cao)** lốp cầu qua đầu (`cao 3.8 – 4.4m` rơi về cuối sân sau).
2. Vì trần nhảy mới chỉ `~3.05m` và vùng đánh sau lưng chỉ còn `0.38m`, **kẻ đứng lưới nhảy lên cũng không thể với ngược lại quả cầu đã qua đầu**.
3. Nếu họ vẫn cố nhảy đánh hụt → mất **`26` (nhảy) + `12` (đánh hụt) = `38` thể lực** + đứng chững `0.42s` → bạn chiếm hoàn toàn thế chủ động!
4. Ngược lại, nếu họ **nhấn nhanh `Space` (Fake Jump, tốn 8 thể lực)** để lừa bạn tưởng họ đập rồi họ đáp nhanh bỏ nhỏ → game có thêm chiều sâu đọc bài cực cuốn mà vẫn hoàn toàn công bằng!

---

## 4. Tác Động Kỹ Thuật & Giao Diện (HUD + Online + Bot)

1. **Giao diện (UI/HUD) tối giản, không thêm rác màn hình:**
   - Gộp thanh **LƯỚT** hiện tại ở góc dưới trái (`MatchHUD`) thành thanh **THỂ LỰC** (màu đổi động: Xanh ngọc → Vàng → Đỏ chớp khi `< 25%`), hiện kèm chú thích gọn `[SPACE] Giữ nhảy cao · Nhấp giả`.
   - *(Tùy chọn)* Thêm 1 vòng cung mỏng nhỏ ngay dưới chân nhân vật **chỉ hiện ra khi thể lực `< 35%`** để mắt đang nhìn cầu vẫn biết mình sắp hết lực mà không cần liếc xuống góc màn hình!
2. **Đồng bộ Online 60Hz (cả ping 140ms):**
   - Thêm 1 bit `ACTION_JUMP_HELD` trong `InputFrame` (0 byte phát sinh).
   - Máy khách tự tính thanh thể lực & độ cao nhảy **0ms ngay tại máy**, đồng bộ số `stamina` nhẹ trong `WORLD_SNAPSHOT` để khớp 100% với Chủ phòng.
3. **Cân bằng Tuyệt Kỹ & Trạng Thái:**
   - **Iron Ren (Dragon Overdrive):** giảm 35% thể lực tiêu hao trong 8.5s biến hình để giữ đúng chất bá đạo của Tuyệt Kỹ.
   - **Bot AI (`BotInputProvider`):** áp dụng chung đúng 100% luật thể lực, cooldown nhảy và hitbox sau lưng như người chơi thật (không ăn gian).

---

## 5. Chốt Nhanh 4 Điểm Trước Khi Code

Bạn đọc xong chỉ cần nhắn ngắn gọn lựa chọn cho 4 ý sau (hoặc nói **"chốt theo khuyến nghị"** để mình làm luôn):

1. **Cơ chế Nhảy:** Chốt **Phương Án A** (bấm nhả nhanh = Fake Jump `0.25m`, giữ lâu = nhảy cao tối đa `~1.0m`, 0ms trễ)?
2. **Phong cách Thể Lực:** Chọn **Gợi Ý 1 (Nhịp Thở VĐV)**, **Gợi Ý 1 + 2 (kèm chống spam nhân hệ số)**, hay **Gợi Ý 3 (Khắc nghiệt)**?
3. **Mức trừ thể lực khi đánh trúng cầu thường (`Clear`/`Drop`):** Bạn muốn trừ nhẹ **`-4`** (giữ rally dài mượt) hay trừ rõ hơn **`-7` đến `-8`** (ép kết thúc pha bóng nhanh hơn)?
4. **Hiển thị thanh Thể Lực:** Chỉ để ở góc dưới trái HUD, hay thêm cả **vòng cung nhỏ dưới chân nhân vật** khi sắp cạn lực (`< 35%`)?
