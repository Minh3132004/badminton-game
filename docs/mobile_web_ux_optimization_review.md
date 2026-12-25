# Đánh Giá Kế Hoạch Tối Ưu Web Mobile (`mobile_web_ux_optimization.md`)

> Tài liệu đối chiếu trực tiếp đề xuất trong `docs/mobile_web_ux_optimization.md` với mã nguồn thực tế hiện tại của **Badminton Pro** (`project.godot`, `web/mobile_shell.html`, `src/gameplay/camera/match_camera_rig.gd`, `src/gameplay/shuttle/shuttlecock.gd`, `src/gameplay/player/player_unit.gd`, `src/gameplay/match/match_controller.gd`, `src/input/mobile_input_provider.gd`, `src/ui/components/touch_joystick.gd`, `src/ui/components/touch_action_pad.gd`, `src/ui/hud/match_hud.gd`, `src/ui/components/settings_modal.gd`, `src/tests/live_mobile_ui_test.gd`).

---

## Tóm Tắt Nhanh

| Nhóm hạng mục | Đánh giá | Hành động khuyến nghị |
|---|---|---|
| Chẩn đoán gốc (Khó nhìn / Khó điều khiển / Khó chơi) | **Rất chính xác** | Giữ làm cơ sở triển khai |
| Cải thiện tầm nhìn Landscape (Camera gần hơn, cầu rõ hơn, dọn HUD, dời `#fs-pill`, nâng 3D scale `0.92`) | **Hợp lý — Hiệu quả cao** | Làm ngay ở Giai đoạn 1 (kiểm chiếu camera trước khi chốt số) |
| Đánh `0ms` (`fire_on_press`), Floating Joystick nửa trái, Đèn báo tầm đánh | **Hợp lý — Cải thiện cảm giác tay rõ rệt** | Làm ngay ở Giai đoạn 1 |
| Đặt nhánh `PlatformProfile.is_mobile()` trong `player_unit.gd` (Anti-Whiff / `hit_buffer_window`) | **Chưa hợp lý — Lỗi Netcode Cross-Play** | Đẩy sang `MobileInputProvider` (phía Client) hoặc cờ theo từng peer |
| Smart Rescue Dash phát chung 1 frame với `shot_bit` | **Chưa hợp lý — Bẫy thứ tự thực thi** | Phát `ACTION_DASH` trước, trễ `shot_bit` ~`0.07–0.09s` hoặc tới khi vào tầm `≤ 1.75m` |
| Cỡ nút tay phải `132 / 124 / 116 / 112 / 88px` | **Hơi quá khổ khi kéo `mobile_btn_scale = 1.25x`** | Hạ nhẹ cỡ gốc (`116 / 112 / 104 / 96 / 78px`) & scale khoảng cách tâm |
| Gộp Portrait Match Mode (Giai đoạn 2) | **Rủi ro vỡ layout do `stretch/aspect="expand"`** | Tách hẳn khỏi Giai đoạn 1; chỉ làm sau khi Landscape đã ổn |
| Bỏ `NHẢY` để dùng `ĐẬP!` 1-chạm + thêm 4 mục vào Cài đặt Mobile | **Mâu thuẫn với 2 quyết định trước đây của chủ dự án** | Cần chốt lại: đồng ý đổi sang `ĐẬP!` 1-chạm, nhưng giữ Cài đặt Mobile tối giản 3 mục |

---

## 1. Những Điều Đã Hợp Lý & Nên Triển Khai Ngay

### 1.1. Chẩn đoán chính xác các điểm nghẽn có thật trong mã nguồn
- **Camera Mobile đang bị kéo quá xa:** `match_camera_rig.gd` (`_mobile_cam_offsets()`, dòng 207–214) thực sự đang cộng `dy +0.90, dz +1.45, dfov +2.4, look_z +0.65`, đẩy camera ra xa hơn PC làm sân 1v1 trên màn 6 inch bị thu nhỏ quá mức.
- **`#fs-pill` đè lên bảng tỉ số:** `web/mobile_shell.html` (dòng 230–246) đặt `#fs-pill` ở `top: max(8px, var(--safe-top)); left: 50%` — trùng đúng vị trí `_score_wrap` ở đỉnh giữa màn hình trong `match_hud.gd` (dòng 1200–1202).
- **Trễ thao tác do Fire-on-Release:** `match_hud.gd` (dòng 1265) đang đặt `pad.fire_on_press = false` cho cả `ĐÁNH`, `BỎ NHỎ`, `TUYỆT KỸ`; đồng thời `touch_action_pad.gd` (dòng 21) đặt `AIM_DEADZONE_PX = 10.0` (chưa tới `1mm` trên điện thoại), rất dễ bị trượt tay sang manual aim ngoài ý muốn.
- **Xung đột ngón cái tay trái:** Việc đặt `_mobile_jump_pad` ngay trên `move_stick` ở góc dưới-trái khiến người chơi bắt buộc nhấc ngón cái khỏi Joystick nếu muốn bấm & giữ gồng `NHẢY`, làm nhân vật đứng khựng giữa pha cứu cầu.
- **Độ nét quả cầu & điểm rơi bị thiệt trên màn nhỏ:** `shuttlecock.gd` đang để `_visual.scale = 1.12` (dòng 109), bóng sân bán kính `0.24m`, alpha `0.56` (dòng 131–136), `outline_width = 0.012` (dòng 198), còn `user_settings.gd` giảm `get_mobile_3d_scale()` xuống `0.82`.

### 1.2. Các giải pháp Tầm nhìn hợp lý & chi phí hiệu năng thấp
- **Kéo camera Mobile lại gần sân hơn** (ngược lại với offset kéo xa hiện tại) và giảm `screen_shake` xuống `0.6x` trên Mobile để tránh rung mất dấu cầu.
- **Tăng độ rõ thị giác quả cầu chỉ trên nhánh `is_mobile()`** (không đổi hitbox hay vật lý):
  - Phóng to visual `_visual.scale` (`1.12 → 1.40`), tăng viền đen `outline_width` (`0.012 → 0.018`), tăng nhẹ độ rộng đuôi ribbon `+20%`.
  - Tăng độ rõ bóng sân (`r = 0.24m → 0.31m`, `alpha 0.56 → 0.72` + vòng viền sáng mảnh) và thêm vạch gióng độ cao mảnh mờ khi cầu cao `> 1.4m` bên sân mình — giúp đọc trục Z & độ cao nhảy đập cực hiệu quả trên màn 6".
  - Giảm `reveal_delay` của vòng điểm rơi đi 50% và giảm độ lệch mờ ban đầu `_visual_offset_xz` xuống `0.6x` trên Mobile.
- **Nâng `get_mobile_3d_scale()` ở chế độ Mượt từ `0.82 → 0.92`:** Vì đã tắt MSAA, tắt Shadow Map, tắt 7-pass HDR Bloom và giới hạn DPR `1.4x`, tăng nhẹ từ `0.82` lên `0.92` làm quả cầu và vạch sân nét hơn hẳn mà gần như không làm tụt 60 FPS.
- **Dọn gọn HUD & gỡ `#fs-pill` trong trận:**
  - Chuyển nút Toàn màn hình về Sảnh chính hoặc ẩn tự động khi vào trận, tuyệt đối không che bảng tỉ số.
  - Thu gọn cụm đỉnh trên-giữa, gom `Camera` / `Settings` / `Reset` vào menu Tạm dừng (`❚❚`) để trên góc màn đấu chỉ còn `❚❚` (trái) và `Emote` (phải) với vùng bấm đủ lớn (`54×54px`).
  - Ẩn thanh chữ ticker `BLV` dưới đáy (vẫn phát âm thanh BLV bình thường) và thêm vòng cảnh báo thể lực mảnh quanh chân nhân vật khi `< 50%`.

### 1.3. Các giải pháp Điều khiển & Game Feel hợp lý
- **Chuyển đánh sang `0ms` (`fire_on_press = true`):** Bấm là vung vợt ngay trên sự kiện `press`, triệt tiêu toàn bộ độ trễ `80–150ms` chờ nhấc ngón tay.
- **Tận dụng Floating Joystick + Dynamic Origin-Follow đã có sẵn trong `touch_joystick.gd`:** Toàn bộ nửa trái màn hình nhận chạm, giảm `DEADZONE` từ `0.12 → 0.09`, đổi hướng trái ↔ phải cực nhạy không lo đặt lệch khỏi khung cố định.
- **Lái hướng bằng Cần trái + Smart Open-Court Aim làm mặc định:** Không cần thêm ngón tay hay thao tác giữ-kéo phức tạp; vừa chạy vừa nghiêng cần để ép góc trái/phải, thả cần ở giữa thì tự chọn góc trống xa đối thủ nhất.
- **Đèn báo tầm đánh sẵn sàng (`Strike-Ready Cue`):** Phân 2 cấp màu rõ ràng quanh chân nhân vật + viền nút bấm (Xanh ngọc: cầu vào tầm đánh thường; Vàng cam rực: cầu đủ cao để tung cú `ĐẬP!`).
- **Tư tưởng Smart Rescue Dash là công bằng:** Tự động kích hoạt Lướt khi người chơi bấm đánh đón cầu ở khoảng `1.85m–3.10m`, vẫn trừ đủ `22 thể lực` và hồi chiêu `0.95s` y như bấm thủ công trên PC — giữ trọn công bằng Cross-Play.
- **Đảm bảo cách ly 100% Desktop PC:** Mọi nhánh hiển thị & input Mobile đều tách biệt hoàn toàn với `PCInputProvider` và bố cục PC.

---

## 2. Những Điều Chưa Hợp Lý / Cần Chỉnh Sửa Trước Khi Code

### 2.1. Các lỗi kỹ thuật & kiến trúc bắt buộc sửa

#### 1. Lỗi kiến trúc Cross-Play Online khi check `PlatformProfile.is_mobile()` trong `player_unit.gd`
- **Tài liệu đang đề xuất:** Mục 2.3 & Mục 3 yêu cầu nới `hit_buffer_window` (`0.18s → 0.25s`) và chặn đánh hụt oan (`Anti-Accidental-Whiff`) bằng nhánh `if PlatformProfile.is_mobile():` bên trong `src/gameplay/player/player_unit.gd`.
- **Vì sao sai:** Trong trận Online Cross-Play, **PC Native được ưu tiên làm Host** và chạy `PlayerUnit.step_simulation()` cho **cả hai người chơi**.
  - Khi PC là Host: `PlatformProfile.is_mobile()` trả về `false` → người chơi Mobile đánh Online sẽ **mất hoàn toàn** các hỗ trợ `hit_buffer_window` và Anti-Whiff (cảm giác đánh Online khác hẳn Offline!).
  - Khi Mobile là Host: `PlatformProfile.is_mobile()` trả về `true` → vô tình **áp dụng luôn hỗ trợ Mobile cho đối thủ PC**!
- **Cách sửa chuẩn:**
  - **Anti-Accidental-Whiff** đặt trong `src/input/mobile_input_provider.gd` (phía Client Mobile). Hiện tại `match_controller.gd` (dòng 1593 & 1655) **đã truyền sẵn `"shuttle": shuttle`** vào `ctx` của `provider.sample()` cho cả Offline lẫn Online Client. Chỉ cần chặn phát bit đánh tại `MobileInputProvider` khi cầu còn bên sân đối thủ (`z < -0.6m` với Team 0 / `z > 0.6m` với Team 1) và người chơi chưa đứng sát lưới (`|player.z| > 2.2m`).
  - **Smart Rescue Dash** cũng đặt trọn trong `MobileInputProvider` và phát chuẩn `InputFrame` lên Host.
  - **`hit_buffer_window`:** Nếu muốn áp cho cả Online Cross-Play, hoặc nâng nhẹ dùng chung (`0.18s → 0.21s`), hoặc truyền cờ `is_touch_client` theo từng `PlayerUnit` dựa trên trường `platform` của room roster — tuyệt đối không gọi `PlatformProfile.is_mobile()` trong logic mô phỏng của `player_unit.gd`.

#### 2. Bẫy thứ tự thực thi của Smart Rescue Dash trong `player_unit.gd`
- **Vấn đề trong mã nguồn hiện tại:** Trong `player_unit.gd`, khối tiêu thụ lệnh đánh `_begin_rally_swing()` chạy ở **dòng 1735–1748**, còn khối kích hoạt Lướt (`ACTION_DASH`) chạy **sau đó ở dòng 1751–1768**.
- **Hệ quả nếu gửi chung `ACTION_DASH | ACTION_CLEAR` trong cùng 1 frame:**
  - Nhân vật sẽ bắt đầu vung vợt (`WINDUP 88ms + ACTIVE_SWEEP 105ms`) ngay khi vẫn đang đứng cách cầu `2.5m`, trong khi cú Lướt cần `~150ms` để đi hết `1.8m` → dễ vung hụt cầu giữa đường hoặc hết cửa sổ đánh trước khi chạm cầu.
- **Cách sửa chuẩn:** Khi `MobileInputProvider` kích hoạt Smart Rescue Dash (`1.85m ≤ d ≤ 3.10m`, `dash_cooldown <= 0`, `stamina >= 22`), hãy:
  1. Phát `InputFrame.ACTION_DASH` ở frame `0` (đồng thời giữ hướng lướt về điểm rơi cầu).
  2. Giữ lại `shot_bit` + `aim` trong một hàng đợi ngắn của `MobileInputProvider` và **tự động phát lệnh đánh sau ~`0.07–0.09s`** (hoặc sớm hơn ngay khi khoảng cách tới cầu rút xuống `≤ 1.75m`).

#### 3. Kích thước cụm nút tay phải quá lớn khi phóng to `mobile_btn_scale = 1.25x`
- **Tài liệu đang đề xuất:** `ĐẬP! 132px`, `ĐÁNH 124px`, `BỎ NHỎ 116px`, `TUYỆT KỸ 112px`, `LƯỚT 88px`.
- **Vấn đề thực tế:** Độ phân giải chuẩn trong `project.godot` là `1280×720`. Khi người chơi kéo cỡ nút lên `1.25x`:
  - Các nút phình lên thành `165px`, `155px`, `145px`, `140px`, `110px`.
  - Tổng chiều cao cụm nút tay phải vượt quá `420px` (**~65% chiều cao khả dụng** sau khi trừ `safe_bottom` và thanh đỉnh), rất dễ đè viền nhau hoặc lấn sâu vào góc sân bên phải.
- **Cách sửa chuẩn:**
  - Đặt đường kính gốc hợp lý hơn: `ĐẬP! 116px`, `ĐÁNH 112px`, `BỎ NHỎ 104px`, `TUYỆT KỸ 96px`, `LƯỚT 78px` (vẫn to hơn đáng kể so với bản hiện tại và đạt chuẩn ngón cái khi ở `1.0x–1.15x`).
  - Scale khoảng cách giữa các tâm nút tỉ lệ thuận theo `mobile_btn_scale` (và giới hạn biên an toàn theo `viewport.y`) để mọi mức `0.80x..1.25x` đều giữ khoảng hở `≥ 12px` không chồng chéo.

#### 4. Rủi ro lớn nếu làm Portrait Match Mode (Giai đoạn 2) trên cấu hình `stretch/aspect="expand"`
- **Vấn đề trong `project.godot` (dòng 26–31):** Game đang dùng `viewport_width = 1280`, `viewport_height = 720`, `stretch/mode = "canvas_items"`, `stretch/aspect = "expand"`.
- **Hệ quả khi xoay dọc điện thoại (`390×844`, tỉ lệ `~0.46`):**
  - Godot **khóa bề rộng ảo là `1280px`** và kéo chiều cao ảo lên tới **`~2770px`**!
  - Toàn bộ UI (Menu, `SettingsModal`, `Pause`, bảng Kết quả, chữ, và ngay cả cụm nút `124px`) đều bị thu nhỏ lại vì `1280px` bị nén vào chiều ngang `~68mm` của điện thoại (`124px` lúc xoay dọc chỉ còn **`~6.6mm`** — nhỏ hơn cả bản ngang hiện tại!).
  - Ngoài ra, các màn hình 2 cột (`Title`, `Locker`, `OnlineLobby`, `Tournament`) sẽ bị bóp méo nếu gỡ ép xoay ngang toàn cục.
- **Cách sửa chuẩn:** **Tách hẳn Portrait Mode ra khỏi Giai đoạn 1.** Hoàn thiện thật tốt **Giai đoạn 1 (Landscape tối ưu sâu)** trước; sau này nếu vẫn muốn làm Portrait Match Mode thì phải thiết kế riêng hệ số scale UI theo `min(vp.x, vp.y)` và chỉ cho phép dọc ở màn trận đấu (hoặc đồng bộ responsive lại toàn bộ 4 màn menu).

#### 5. Thông số Camera Mobile (`pos (0, 9.75, 13.75), fov 37.5°`) cần kiểm chứng bằng phép chiếu thực tế
- Trên màn ngang điện thoại có thanh địa chỉ trình duyệt (tỉ lệ `2.3:1 – 2.6:1`), chiều dọc bị dẹt hơn `16:9` khá nhiều.
- Kéo camera xuống `y = 9.75, z = 13.75` và ép `FOV` dọc xuống `37.5°` có nguy cơ **cắt mất vạch cuối sân mình (`z = +7.2m`)** hoặc **làm quả cầu bay ra ngoài mép trên màn hình khi phông cao (`y ≈ 5.5m`)**.
- **Cách sửa chuẩn:** Trước khi chốt con số cuối cùng, cần chạy phép chiếu 3D→2D thực tế trong Godot cho cả hai tỉ lệ `16:9` và `21:9` (1v1 lẫn 2v2) để đảm bảo đủ biên trên lẫn biên dưới.

#### 6. Hai chi tiết nhỏ cần xử lý kèm khi làm Giai đoạn 1
- **Giữ thông báo luật ngắn khi ẩn `BLV` / `Umpire`:** Ẩn thanh chữ dài `BLV` và `Umpire` là đúng, nhưng vẫn cần hiện toast 1 dòng cực mảnh (nằm gọn phía trên lưới, không che đối thủ) cho các tình huống luật quan trọng (`OUT!`, `LỖI GIAO CẦU!`, `MATCH POINT!`) để người chơi không khó hiểu khi tự nhiên mất điểm.
- **Floating Joystick chiếm 45% nửa trái & tương tác Instant Replay / Test tự động:**
  - `TouchJoystick` dùng `MOUSE_FILTER_STOP` (dòng 28), nên khi đang phát Instant Replay cần chắc chắn `_touch_container.visible = false` để chạm nửa trái vẫn bỏ qua replay được (`MatchController._unhandled_input`).
  - Phải cập nhật đồng bộ các kiểm tra trong `src/tests/live_mobile_ui_test.gd` (hiện đang assert cứng có `_mobile_jump_pad`, `fire_on_press == false`, Fixed Joystick) để không làm hỏng CI GitHub Actions.

---

### 2.2. Hai điểm mâu thuẫn với yêu cầu trước đây của chủ dự án (Cần xác nhận lại)

1. **Quay lại nút `ĐẬP!` 1-chạm tự nhảy đập & xóa nút `NHẢY` bên trái:**
   - **Trước đây:** Bạn từng phản đối cơ chế 1-chạm tự nhảy đập vì khác PC (không phải canh nhảy) và không thể nhảy lên `GIẢ ĐẬP BỎ NHỎ!`, nên đã chốt phương án bỏ `ĐẬP!` 1-chạm và chuyển nút `NHẢY` sang bên trái.
   - **Tài liệu mới đề xuất:** Bỏ hẳn nút `NHẢY` bên trái (vì tay trái chỉ có 1 ngón cái không thể vừa chạy Joystick vừa giữ `NHẢY`), đưa lại nút `ĐẬP!` 1-chạm tự nhảy đập sang bên phải.
   - **Đánh giá khách quan:** Về công thái học trên màn cảm ứng điện thoại, **đề xuất mới của tài liệu dễ chơi và mượt hơn rõ rệt**; tuy nhiên bạn cần xác nhận chấp nhận đánh đổi không có động tác "nhảy lên giả đập bỏ nhỏ" ở chế độ Mobile mặc định.

2. **Thêm lại 4 tùy chọn mới vào Cài đặt Mobile (`settings_modal.gd` & `user_settings.gd`):**
   - **Trước đây:** Bạn đã yêu cầu gọt Cài đặt Mobile cho thật gọn giống PC (chỉ giữ đúng 3 mục: Camera, Rung, Cỡ nút).
   - **Tài liệu mới đề xuất:** Thêm lại `mobile_control_mode` (`1-Chạm 0ms` / `Kéo Ngắm 2D`), `mobile_smart_dash`, `mobile_orientation_mode` và thanh chỉnh độ trong suốt nút.
   - **Đánh giá khách quan:** Không nên làm phình Cài đặt trở lại. Nên **bật mặc định cấu hình tối ưu nhất của game** (`0ms + Floating Joystick + Smart Rescue Dash`) và **giữ nguyên 3 mục Cài đặt Mobile tối giản** như bạn đã chốt trước đó.

---

## 3. Phương Án Chốt Gọn Khuyến Nghị Để Triển Khai (Giai Đoạn 1 Sạch & An Toàn)

Nếu triển khai ngay, nên bám theo bản đã tinh chỉnh sau:
1. **Phạm vi:** Làm trọn vẹn **Giai đoạn 1 (Landscape tối ưu sâu)** trước — chưa đụng Portrait Mode.
2. **Tầm nhìn:** Kéo camera Mobile gần lại (có kiểm chiếu `16:9` & `21:9`), tăng visual quả cầu (`1.40x`, viền `0.018`, bóng sân `0.31m` + viền sáng + vạch gióng độ cao mảnh, giảm `reveal_delay` 50%), nâng `get_mobile_3d_scale()` lên `0.92`, gỡ `#fs-pill` đè bảng điểm, dọn gọn HUD trên-giữa & ẩn ticker `BLV` (chỉ giữ toast lỗi luật ngắn).
3. **Điều khiển & Lối chơi (chuẩn Cross-Play):**
   - **Tay trái:** Floating Joystick toàn nửa trái (`y >= 84px + safe_top`), `DEADZONE = 0.09`, bỏ nút `NHẢY` bên trái.
   - **Tay phải:** Cụm cánh cung cỡ vừa tay (`ĐẬP! 116px`, `ĐÁNH 112px`, `BỎ NHỎ 104px`, `LƯỚT 78px`, `TUYỆT KỸ 96px` ẩn khi `< 100%`), phản hồi **`0ms` (`fire_on_press = true`)**, lái góc bằng cần trái + Smart Open-Court Aim, có đèn báo tầm đánh (`in_strike_range` / `smash_ready`).
   - **Chống hụt oan & Smart Rescue Dash:** Viết trong `MobileInputProvider` (phát `ACTION_DASH` trước, trễ `shot_bit` ~`0.08s` hoặc tới khi vào tầm `≤ 1.75m`) để chạy đồng nhất 100% cả Offline lẫn Online Cross-Play PC ↔ Mobile.
4. **Cài đặt Mobile:** Giữ gọn **3 mục mặc định** (Camera, Rung, Cỡ nút), không thêm lại các công tắc phức tạp.
5. **Kiểm thử:** Cập nhật `live_mobile_ui_test.gd` và chạy pass toàn bộ test trên cả `--platform=mobile` lẫn `--platform=pc` (đảm bảo 0% ảnh hưởng Desktop PC).
