# Kế Hoạch Tối Ưu Toàn Diện Trải Nghiệm Web Mobile (Tầm Nhìn, Điều Khiển & Lối Chơi)

> **Bản chốt kỹ thuật (đã đối chiếu & xử lý toàn bộ phản biện từ `docs/mobile_web_ux_optimization_review.md`).**
>
> Dựa trên mã nguồn hiện tại của **Badminton Pro**: `project.godot`, `web/mobile_shell.html`, `src/core/platform_profile.gd`, `src/gameplay/camera/match_camera_rig.gd`, `src/gameplay/shuttle/shuttlecock.gd`, `src/gameplay/player/player_unit.gd`, `src/gameplay/match/match_controller.gd`, `src/input/mobile_input_provider.gd`, `src/ui/components/touch_joystick.gd`, `src/ui/components/touch_action_pad.gd`, `src/ui/hud/match_hud.gd`, `src/app/autoload/user_settings.gd`, `src/tests/live_mobile_ui_test.gd`.
>
> **Nguyên tắc kiến trúc bắt buộc:**
> 1. **Cách ly 100% Desktop PC:** Mọi tối ưu hiển thị và cảm ứng chỉ chạy khi `PlatformProfile.is_mobile()` đúng; `PCInputProvider` và toàn bộ giao diện PC giữ nguyên 100%.
> 2. **Công bằng & đồng bộ Cross-Play 60Hz:** Không đặt nhánh `PlatformProfile.is_mobile()` trong logic mô phỏng vật lý/va chạm của `player_unit.gd`. Mọi xử lý đầu vào cảm ứng nằm trọn trong `MobileInputProvider` và xuất chuẩn `InputFrame` giống hệt PC.
> 3. **Giữ đúng chiều sâu lối chơi gốc:** Giữ nguyên cơ chế `NHẢY` bên trái (đủ `Fake Jump`, `Charged Jump Smash`, `GIẢ ĐẬP BỎ NHỎ!`, `GIAO VẨY`), giữ **Lướt thủ công 100%** (chỉ khi bấm nút `LƯỚT` mới lướt, không tự động lướt), và giữ **Cài đặt Mobile tối giản 3 mục**.

---

## 1. Chẩn Đoán Tận Gốc Từ Mã Nguồn Hiện Tại

### 1.1. Nguyên nhân gây "KHÓ NHÌN"
- **Camera Mobile đang bị kéo quá xa:** `match_camera_rig.gd` (`_mobile_cam_offsets()`) hiện đang cộng `dy +0.90, dz +1.45, dfov +2.4, look_z +0.65`, đẩy camera ra xa hơn PC tới ~22–24m so với sân đối thủ → sân 1v1 trên màn 6 inch bị thu nhỏ quá mức.
- **Quả cầu quá bé & giảm độ nét chồng lớp:** `shuttlecock.gd` đang để `_visual.scale = 1.12`, `outline_width = 0.012`, bóng sân bán kính `0.24m` (`alpha 0.56`), đồng thời `user_settings.gd` hạ `get_mobile_3d_scale()` xuống `0.82` (khi đã có DPR cap `1.4x`, tắt MSAA, tắt Shadow Map và tắt 7-pass Bloom) → trên màn điện thoại cao ~55mm, quả cầu chỉ còn rộng ~`0.6–0.7mm` (~3–5 px), rất khó đọc độ sâu trục Z.
- **Vòng/chữ X điểm rơi hiện quá muộn cho màn nhỏ:** `shuttlecock.gd` (`_step_landing_perception`) giấu hoàn toàn dấu X trước khi qua lưới + `reveal_delay 0.10–0.18s` và lệch mờ ban đầu tới `0.56m`, khiến người chơi màn nhỏ không kịp phán đoán quỹ đạo.
- **HUD & `#fs-pill` chồng lấn che sân:**
  - `web/mobile_shell.html` đặt `#fs-pill` ở `top: max(8px, var(--safe-top)); left: 50%`, **đè thẳng lên bảng tỉ số `_score_wrap`**.
  - Cụm đỉnh trên-giữa xếp chồng quá nhiều lớp (Scoreboard + Set + Online banner + Drama + Toast + Timing tag), cộng thêm 4 nút nhỏ góc trên-phải (`46px` ≈ `3.5mm`), thanh chữ `BLV` dưới đáy và `Umpire pill` bên trái.

### 1.2. Nguyên nhân gây "KHÓ ĐIỀU KHIỂN" & "KHÓ CHƠI"
- **Độ trễ "Thả tay mới đánh" (`fire_on_press = false`):** Trong `match_hud.gd` và `touch_action_pad.gd`, chạm vào `ĐÁNH` / `BỎ NHỎ` / `TUYỆT KỸ` không vung vợt ngay mà chờ **nhấc ngón tay lên** mới bắt đầu tính `windup 88ms`. Cộng thêm thời gian nhấn-nhả (`80–150ms`) + độ trễ cảm ứng trình duyệt (`40–60ms`) + ping Online = **250–350ms trễ** trong khi cú Smash chỉ bay ~`400ms`.
- **Vùng chết kéo ngắm `10px` quá nhạy:** `AIM_DEADZONE_PX = 10.0` chỉ tương đương `< 1mm` trên điện thoại; bấm gấp hơi trượt nhẹ đầu ngón tay là kích hoạt `manual_aim = true`, hủy Smart Aim và làm cầu bay sai góc.
- **Joystick bị khóa cố định (`floating_mode = false`):** Dù `touch_joystick.gd` đã có sẵn Floating Mode + Dynamic Origin-Follow rất nhạy cho các pha đảo hướng trái ↔ phải, `match_hud.gd` đang tắt đi và khóa cứng vào khung `196×196px`.
- **Cỡ nút `LƯỚT` quá nhỏ & thiếu tín hiệu tầm đánh:** Nút `LƯỚT` (`74px` ≈ `5.6mm`) dễ bấm trượt; vòng sáng chân nhân vật chỉ báo `smash_ready` khi cầu cao, chưa có đèn báo cầu đã vào tầm đánh thường (`in_strike_range`) nên khó canh trục Z trên màn nhỏ.

---

## 2. Thiết Kế Tối Ưu — Giai Đoạn 1 (Landscape Tối Ưu Sâu)

> **Lưu ý về Portrait Mode:** Do `project.godot` đang cấu hình `1280×720` với `stretch/aspect = "expand"`, việc xoay dọc điện thoại sẽ khóa bề rộng ảo `1280px` và nén UI nhỏ đi đáng kể, đồng thời ảnh hưởng tới 4 màn menu 2 cột. Do đó **tách hẳn Portrait Mode ra khỏi Giai đoạn 1**, tập trung tối ưu triệt để **Landscape** trước.

### 2.1. Tầm Nhìn, Camera & Độ Rõ Quả Cầu

#### A. Camera Mobile cận sân hơn & chống rung mất cầu (`match_camera_rig.gd`)
1. **Đảo `_mobile_cam_offsets()` từ lùi xa sang kéo gần sân một cách an toàn:**
   - Thu hẹp khoảng cách & FOV so với bản Mobile cũ (mục tiêu kéo sân to rõ hơn đáng kể trên màn 6 inch).
   - **Bắt buộc kiểm chiếu 3D → 2D** trực tiếp trên cả hai tỉ lệ **`16:9`** và **`21:9`** (cho cả **1v1** và **2v2**) trước khi chốt hệ số cuối cùng để đảm bảo:
     - Không cắt mất vạch cuối sân mình (`z = ±7.20m`) phía trên mép dưới màn hình.
     - Không làm quả cầu phông cao (`y ≈ 5.5m`) bay ra ngoài mép trên màn hình.
2. **Giảm biên độ rung màn hình trên Mobile:** Trong `add_shake()`, nhân nhẹ `0.6x` khi `PlatformProfile.is_mobile()` để các cú đập liên hoàn không làm mắt mất dấu quả cầu trên màn nhỏ.

#### B. Độ Sắc Nét 3D & Giữ Quả Cầu Nguyên Bản Như PC (`user_settings.gd`)
- **Quả cầu & bóng sân (`shuttlecock.gd`):** Giữ **100% nguyên bản giống PC** — không thêm vạch gióng dọc, không thêm vòng sáng hay hiệu ứng tự chế trên sân.
- **Khôi phục độ sắc nét 3D (`user_settings.gd`):** Nâng `get_mobile_3d_scale()` ở chế độ Mượt từ `0.82` → **`0.92`** (vẫn giữ tắt Shadow Map, tắt 7-pass HDR Bloom và giữ DPR cap `1.4x` để duy trì 60 FPS ổn định) giúp sân, vạch biên và quả cầu nguyên bản sắc nét hơn hẳn.

#### C. Dọn Sạch HUD Trong Trận & Web Shell (`match_hud.gd`, `mobile_shell.html`)
1. **Gỡ `#fs-pill` đè lên bảng tỉ số (`web/mobile_shell.html`):**
   - Dời `#fs-pill` khỏi vị trí `top: 8px; left: 50%` (chuyển sang góc hoặc ẩn tự động sau 4–5 giây / cho Godot gọi ẩn ngay khi vào trận) — **tuyệt đối không che `_score_wrap`**.
2. **Thu gọn cụm đỉnh trên-giữa:**
   - Giữ thanh tỉ số + Set siêu gọn sát `safe_top`, giảm xếp tầng che nửa sân đối thủ.
   - Gom 3 nút nhỏ (`Camera`, `Settings`, `Reset`) vào trong **Menu Tạm Dừng (`❚❚`)**; trên góc màn trận đấu chỉ để **2 nút đủ to (`52×52px`)**: `❚❚` (trái) và `😊 Emote` (phải).
3. **Bỏ chữ chạy che sân trên Mobile:**
   - Ẩn thanh chữ ticker `BLV` dưới đáy và `Umpire pill` trên Mobile (**vẫn giữ nguyên 100% âm thanh BLV & trọng tài**).
   - Giữ **toast 1 dòng cực gọn** phía trên lưới cho các thông báo luật quan trọng (`OUT!`, `LỖI GIAO!`, `NET!`, `MATCH POINT!`) để người chơi luôn nắm rõ lý do ăn/mất điểm.
4. **Ẩn `_touch_container` khi đang phát Instant Replay:**
   - Đảm bảo chạm vào bất kỳ đâu (kể cả nửa trái màn hình) đều bỏ qua Replay mượt mà, không bị `TouchJoystick` (`MOUSE_FILTER_STOP`) chặn mất sự kiện.

---

### 2.2. Điều Khiển 2 Ngón Cái Chuẩn `0ms` (Giữ Đủ `NHẢY` Trái & `LƯỚT` Thủ Công)

#### A. Tay Trái — Floating Joystick Phía Dưới + Giữ Nguyên Nút `NHẢY` Ở Phía Trên
- **Floating Joystick (`touch_joystick.gd`, `match_hud.gd`):**
  - Bật lại **`floating_mode = true`** kèm **Dynamic Origin-Follow** (đã có sẵn trong `touch_joystick.gd`) để đảo hướng trái ↔ phải trong cầu lông mượt `0ms` và không bị trượt khỏi khung cố định.
  - Giảm `DEADZONE` từ `0.12` → **`0.09`** cho bước chỉnh chân nhạy hơn.
  - Vùng nhận chạm của Floating Joystick phủ toàn bộ **vùng nửa trái phía dưới** (cách `safe_left`/`safe_bottom` an toàn để không kích hoạt cử chỉ vuốt cạnh OS), đồng thời **nút `NHẢY` nằm phía trên ở lớp ưu tiên cao hơn** với vùng hit tròn (`_has_point`) nên chạm vào `NHẢY` không bao giờ bị Joystick cướp chạm.
- **Giữ nguyên nút `NHẢY` bên trái (`96px` gốc):**
  - Nhấp nhanh `< 0.14s` → **Fake Jump** (nhún giả).
  - Giữ & thả (`0.14s – 0.45s`) → **Charged Jump** (nhảy cao để tung `ĐẬP!` hoặc `GIẢ ĐẬP BỎ NHỎ!` trên không).
  - Trong pha Giao cầu (`SERVE`) → tự biến thành **`GIAO VẨY`** (1:1 với `SPACE` trên PC).

#### B. Tay Phải — Chạm Là Đánh Ngay `0ms` (`fire_on_press = true`) + Cỡ Nút Chuẩn An Toàn Đến `1.25x`

Giữ đúng **3 nút thường trực + 1 nút Tuyệt kỹ (chỉ hiện ở 100%)**, kích thước gốc được tính toán cân bằng để khi kéo `mobile_btn_scale` lên tối đa **`1.25x`** vẫn giữ khoảng hở mép **`≥ 12px`** và không đè nhau hay lấn sâu vào sân:

| Nút | Cỡ gốc (`1.0x`) | Cỡ ở `1.25x` | Trong pha `RALLY` (mặt đất / trên không) | Trong pha `SERVE` |
|---|---:|---:|---|---|
| **`ĐÁNH`** (Xanh dương) | **`116px`** | `145px` | **`0ms`** — Phông / Đẩy / Trái tay / `NET KILL!` / `PHẢN TẠT!` · Trên không vẫn giữ nguyên nhãn **`ĐÁNH`** gọn gàng (tự tung `Jump Smash`). | **`GIAO CAO`** |
| **`BỎ NHỎ`** (Xanh ngọc) | **`108px`** | `135px` | **`0ms`** — Bỏ nhỏ / Cuốn lưới / `SMASH BLOCK!` · Trên không vẫn giữ nguyên nhãn **`BỎ NHỎ`** gọn gàng (tự tung `GIẢ ĐẬP BỎ NHỎ!`). | **`GIAO NGẮN`** |
| **`LƯỚT`** (Cyan) | **`84px`** | `105px` | **`0ms` thủ công 100%** — Chỉ lướt khi người chơi bấm nút `LƯỚT` (1:1 với phím `SHIFT` trên PC; không có auto-dash). | *(Ẩn)* |
| **`TUYỆT KỸ`** (Vàng cam) | **`96px`** | `120px` | **`0ms`** — Ẩn hoàn toàn khi `< 100%`; đủ `100%` bung sáng rực để tung Tuyệt Kỹ / `CLASH!`. | *(Ẩn)* |

- **Bố cục scale đồng bộ:** Toàn bộ tọa độ tâm cụm nút tay phải và nút `NHẢY` bên trái đều scale tỉ lệ theo `mobile_btn_scale` và kẹp theo biên khả dụng của viewport (`vp_h - safe_top - safe_bottom`) để không bao giờ tràn hoặc chạm viền nhau ở mọi mức `0.80x..1.25x`.
- **Điều hướng cú đánh `0ms` (`mobile_input_provider.gd`):**
  - Chuyển `ĐÁNH`, `BỎ NHỎ`, `TUYỆT KỸ` sang **`fire_on_press = true`** — chạm phát vung vợt ngay lập tức, loại bỏ hoàn toàn độ trễ chờ nhấc ngón tay và lỗi trượt deadzone `10px`.
  - **Hướng đánh tự nhiên theo Cần Trái + Smart Open-Court Aim:**
    - Khi cần trái nghiêng Trái / Phải (`|raw_stick.x| >= 0.18`), hướng đánh lái mượt về góc Trái / Phải sân đối thủ và **hiện hồng tâm 3D trực tiếp trên sân đối thủ** để người chơi nhìn rõ hướng bóng.
    - Khi cần trái ở giữa, **Smart Open-Court Aim** tự động chọn góc trống xa đối thủ nhất.
    - Trong pha `SERVE`: tự động kẹp mục tiêu chính xác vào trong ô giao cầu chéo hợp lệ theo luật BWF.

---

### 2.3. Hỗ Trợ Cảm Giác Chơi Công Bằng & Chuẩn Netcode Cross-Play

1. **Anti-Accidental-Whiff đặt trọn trong `MobileInputProvider` (KHÔNG đặt trong `player_unit.gd`):**
   - Tận dụng `"shuttle"` và `"player"` đã được `match_controller.gd` truyền sẵn trong `ctx` của `provider.sample()` cho cả Offline lẫn Online Client.
   - Khi đang trong pha `RALLY`, nếu cầu vẫn còn ở bên sân đối thủ (`shuttle.z < -0.60` với Team 0 hoặc `> 0.60` với Team 1) **và** người chơi chưa áp sát lưới (`abs(player.z) > 2.20`) thì bỏ qua chạm đánh nhầm trên màn cảm ứng — tránh phạt `-12` thể lực và `0.42s` khóa vợt oan.
   - Nhờ đặt ở `MobileInputProvider`, hành vi này **đồng nhất 100% dù PC hay Mobile làm Host Online** và tuyệt đối không ảnh hưởng đến đối thủ PC!
2. **Đèn báo tầm đánh sẵn sàng (`Strike-Ready Cue`) + Thể lực quanh chân:**
   - **Tầm đánh thường (`in_strike_range`):** Khi cầu đã bay vào tầm vợt phía sân mình (`d_flat <= 1.85m`, `last_hitter_team != player.team`), viền nút `ĐÁNH` / `BỎ NHỎ` bật ánh sáng xanh ngọc rõ ràng để người chơi biết ngay "đã tới tầm chạm vợt".
   - **Tầm Nhảy Đập (`smash_ready`):** Vòng chân nhân vật + viền nút `NHẢY` / `ĐÁNH` phát sáng vàng cam rực khi cầu đủ cao (`1.24m – 3.15m`) và còn thể lực.
   - **Vòng cảnh báo thể lực quanh chân (`player_unit.gd` visual-only):** Hiển thị vòng cung mảnh dưới chân người chơi cục bộ (`is_local_viewer`) ngay khi thể lực xuống **`< 50%`** (vàng → đỏ nháy khi kiệt sức) để mắt không phải liếc lên góc trên-trái.
3. **Giữ nguyên Cài Đặt Mobile tối giản 3 mục (`settings_modal.gd`):**
   - Chỉ giữ đúng **3 mục gọn gàng**: `Góc nhìn camera`, `Rung phản hồi`, `Kích thước nút cảm ứng (80%–125%)`. Không thêm bất kỳ công tắc rối mắt nào.

---

## 3. Bản Đồ Chỉnh Sửa Theo Từng File (Bảo Toàn 100% PC)

| File | Thay đổi cụ thể (chỉ nhánh `PlatformProfile.is_mobile()`) | Ảnh hưởng Desktop PC |
|---|---|---|
| `src/gameplay/camera/match_camera_rig.gd` | Sửa `_mobile_cam_offsets()` kéo camera Mobile cận sân hơn (đã kiểm chiếu đủ biên `16:9` & `21:9`, 1v1 & 2v2); giảm `screen_shake` `0.6x` trên Mobile. | **0% (PC offset = 0)** |
| `src/gameplay/shuttle/shuttlecock.gd` | Giữ nguyên bản 100% giống PC (không thêm vạch dọc, vòng sáng hay hiệu ứng tự chế). | **0% (nguyên bản)** |
| `src/ui/components/touch_joystick.gd` | Giảm `DEADZONE` (`0.12 → 0.09`), tinh chỉnh Floating Mode + Dynamic Origin-Follow mượt và vòng gợi ý mờ gọn khi nghỉ. | **0% (PC không load)** |
| `src/ui/components/touch_action_pad.gd` | Tối ưu phản hồi chạm tức thì `0ms` (`fire_on_press = true`) với hiệu ứng ripple/scale punch + haptic rõ tay; bổ sung hỗ trợ viền sáng `in_strike_range`. | **0% (PC không load)** |
| `src/input/mobile_input_provider.gd` | Hoàn thiện luồng `0ms` Joystick-Steer + Smart Open-Court Aim (hiện hồng tâm 3D trực tiếp); thêm Anti-Accidental-Whiff phía Client (không đụng `player_unit.gd`); giữ `LƯỚT` thủ công 100%. | **0% (PC dùng `PCInputProvider`)** |
| `src/ui/hud/match_hud.gd` | Bật Floating Joystick vùng nửa trái phía dưới; giữ `NHẢY` (`96px`) bên trái phía trên Joystick; cấu hình cụm tay phải `0ms` (`ĐÁNH 116px`, `BỎ NHỎ 108px`, `LƯỚT 84px`, `TUYỆT KỸ 96px` ẩn khi `< 100%`) với scale tâm an toàn tới `1.25x`; dọn gọn top-center, gom nút góc vào Pause Menu, ẩn chữ `BLV`/`Umpire` (giữ toast ngắn luật), ẩn `_touch_container` khi đang Replay; nối trạng thái `in_strike_range`. | **0% (không đổi)** |
| `src/gameplay/match/match_controller.gd` | Truyền trạng thái `in_strike_range` cho `hud.update_mobile_action_states(...)`; báo Web Shell ẩn `#fs-pill` khi vào trận (nếu trên Web Mobile). | **0% (chỉ nhánh `is_mobile()`)** |
| `src/gameplay/player/player_unit.gd` | **Không đổi logic mô phỏng/vật lý**; chỉ mở rộng ngưỡng hiển thị visual vòng cảnh báo thể lực cục bộ `_update_stamina_warn_ring()` từ `< 35%` lên `< 50%` khi `is_mobile()`. | **0% (PC giữ nguyên 100%)** |
| `src/app/autoload/user_settings.gd` | Nâng `get_mobile_3d_scale()` ở chế độ Mượt từ `0.82` → `0.92`. Không thêm cấu hình rườm rà. | **0%** |
| `src/ui/components/guide_modal.gd` | Cập nhật tab hướng dẫn Mobile phản ánh đúng cơ chế `0ms` + Floating Joystick + `NHẢY` trái + `LƯỚT` thủ công. | **0%** |
| `web/mobile_shell.html` | Sửa `#fs-pill` không đè lên bảng tỉ số (góc gọn / tự ẩn + expose `window.__bpSetMatchActive(bool)` để ẩn sạch khi vào trận). | **0% (Desktop bỏ qua)** |
| `src/tests/live_mobile_ui_test.gd` | Cập nhật kiểm thử tự động khớp Floating Joystick, `NHẢY` trái, `0ms` `fire_on_press`, Anti-Whiff, kiểm chiếu camera `16:9` / `21:9`, ẩn touch lúc Replay, và kiểm chứng 0% hồi quy trên `--platform=pc`. | Kiểm chứng cả 2 nền tảng |

---

## 4. Lộ Trình Thực Hiện & Tiêu Chí Nghiệm Thu

### Thứ tự triển khai (Giai đoạn 1)
1. **Camera + Kiểm chiếu + Visual Quả cầu:** Cập nhật `match_camera_rig.gd`, `shuttlecock.gd`, `user_settings.gd`, `player_unit.gd` (visual ring `< 50%`) và kiểm chiếu `16:9` / `21:9` (1v1 & 2v2).
2. **Điều khiển `0ms` + Floating Joystick + HUD gọn + Web Shell:** Cập nhật `touch_joystick.gd`, `touch_action_pad.gd`, `mobile_input_provider.gd`, `match_hud.gd`, `match_controller.gd`, `guide_modal.gd`, `web/mobile_shell.html`.
3. **Kiểm thử tự động & hồi quy:** Cập nhật và chạy pass 100%:
   - `godot --headless --path . res://src/tests/live_mobile_ui_test.tscn -- --platform=mobile`
   - `godot --headless --path . res://src/tests/live_mobile_ui_test.tscn -- --platform=pc`
   - `godot --headless --path . --script res://src/tests/run_sim_tests.gd`

### Tiêu chí kiểm tra thực tế trên điện thoại (Chrome Android + Safari iOS)
- Bảng tỉ số hoàn toàn thông thoáng, không bị `#fs-pill` hay chữ ticker che sân.
- Sân cầu và quả cầu to rõ, nhìn thấy rõ bóng sân + vạch gióng độ cao khi cầu bổng sang sân mình.
- Ngón cái trái chạm bất kỳ chỗ nào vùng dưới-trái để chạy mượt, chuyển hướng `0ms`, vẫn bấm/giữ `NHẢY` phía trên gọn gàng để Fake Jump / Jump Smash / Giả Đập Bỏ Nhỏ.
- Tay phải chạm `ĐÁNH` / `BỎ NHỎ` / `TUYỆT KỸ` vung vợt tức thì `0ms`, nút `LƯỚT` bấm thủ công rõ ràng không trượt tay, không đè nhau kể cả khi kéo cỡ nút `125%`.
- Chơi Offline và Online Cross-Play PC ↔ Mobile cho cảm giác hoàn toàn nhất quán và công bằng.

### Giai đoạn 2 (Tùy chọn sau khi Giai đoạn 1 đã ổn định)
- Nghiên cứu riêng **Portrait Match Mode** nếu cần thêm trải nghiệm cầm dọc (kèm hệ số scale UI riêng theo `min(vp.x, vp.y)` để không bị `stretch/aspect = "expand"` thu nhỏ UI).
