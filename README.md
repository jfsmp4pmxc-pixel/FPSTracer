# FPSTracer

Dylib hiển thị **FPS** và **đồng hồ bấm giờ** dạng các cửa sổ nổi cho game iOS dùng Metal (viết cho Minecraft trên iOS).
Chỉ đo và hiển thị, không can thiệp vào gameplay.

## Tính năng

Mỗi thông số là **một cửa sổ nổi riêng**, kéo thả độc lập và nhớ vị trí riêng:

| Cửa sổ | Nội dung |
| --- | --- |
| `FPS` | FPS thật của game. Xanh (>= 55), cam (>= 30), đỏ (< 30) |
| `Details` | Thời gian khung hình trung bình, khung hình chậm nhất, FPS thấp nhất (mặc định ẩn) |
| `RT` | Đồng hồ tổng thời gian, tới 1/100 giây |
| `IGT` | Đồng hồ thời gian trong game, chỉ hiện khi bật **Speedrun mode** |
| `•••` | Nút nhỏ mở bảng cài đặt, luôn hiện để không bao giờ mất đường vào cài đặt |

- Đếm **FPS thật của game** bằng cách đếm số lần game xin drawable từ `CAMetalLayer`,
  không phụ thuộc tần số refresh của màn hình (ví dụ game khoá 60 FPS trên máy 120 Hz vẫn hiện đúng 60).
  Nếu không thấy khung hình Metal nào, tự chuyển sang đo tần số refresh của UI và ghi chú `(UI)` sau số FPS.
- Đồng hồ: đỏ (chưa chạy), xanh lá (đang chạy), xanh dương (đã dừng thủ công).
- **Speedrun mode** (dành cho Stick War Legacy): `RT` là tổng thời gian, `IGT` chỉ chạy khi đang trong trận
  và tự dừng khi pause, vào cửa hàng, menu... (số chuyển sang màu cam), tự chạy tiếp khi vào trận mới.
  `RT` và `IGT` là hai đồng hồ độc lập: bấm, dừng, chạy tiếp và reset riêng từng cái.
- Không chiếm focus/bàn phím của game; nhớ vị trí và toàn bộ thiết lập.

## Cài đặt (chạm vào nút `•••`)

Chọn một mục (`FPS` / `Details` / `IGT` / `RT`) rồi chỉnh riêng cho mục đó:

- **Show**: hiện hoặc ẩn cửa sổ.
- **Font**: System, SF Mono, Menlo, Courier, Avenir.
- **Size**: cỡ chữ từ 8 đến 40.
- **Bg**: độ đậm của nền từ 0% (trong suốt hoàn toàn, chữ vẫn có viền bóng đen để dễ đọc) đến 100%.
- **Speedrun mode**: bật/tắt `IGT`. Khi bật, bên dưới có dòng trạng thái game theo thời gian thực
  và nút đánh dấu scene hiện tại là scene trận đấu (xem phần `IGT` bên dưới).

Bảng cài đặt tự ẩn sau **5 giây** không chạm vào (đang giữ thanh trượt thì chưa tính là rảnh). Kéo vào nền bảng để
di chuyển, nút `✕` hoặc chạm lại `•••` để đóng.

## Cách dùng

| Thao tác | Kết quả |
| --- | --- |
| Chạm `•••` | Mở/đóng bảng cài đặt |
| Chạm vào `RT` hoặc `IGT` | Chạy (từ `00:00.00`) hoặc chạy tiếp, **chỉ riêng đồng hồ đó**. Đang chạy thì chạm không làm gì |
| Giữ lâu trên đồng hồ đang chạy | Dừng **chỉ đồng hồ đó**, đồng hồ kia vẫn chạy |
| Giữ lâu trên đồng hồ đã dừng | Hỏi `Reset?` ngay trong cửa sổ đó: `Yes` để đồng hồ đó về `00:00.00`, `No` hoặc chờ 5 giây để huỷ |
| Giữ lâu trên `FPS` | Reset giá trị FPS thấp nhất |
| Kéo bất kỳ cửa sổ nào | Di chuyển cửa sổ đó |

### Cách `IGT` biết đang trong trận

Stick War Legacy là game Unity. `IGT` dùng hai tín hiệu, đều chỉ đọc, không ghi, không hook:

1. `Time.timeScale` bằng 0 nghĩa là game đang tạm dừng.
2. Tên scene Unity đang hoạt động, để phân biệt màn chơi với menu, bản đồ, cửa hàng...

Vì mỗi game đặt tên scene khác nhau nên bạn tự dạy cho nó một lần: vào một trận, mở cài đặt (bật Speedrun mode),
bấm **Mark this scene as match**. Từ đó `IGT` chỉ chạy khi `timeScale > 0` và scene hiện tại nằm trong danh sách đã đánh dấu.
Chưa đánh dấu scene nào thì chỉ dựa vào `timeScale`. Bấm nút lần nữa (`Unmark this scene`) để bỏ đánh dấu.
Dòng trạng thái ngay trên nút cho biết `timeScale` và tên scene đang đọc được.

Cần game dùng il2cpp. Không đọc được `timeScale` thì nhãn hiện `IGT?` và `IGT` chạy giống hệt `RT`.
Kết quả đọc được hay không, và vì sao, được ghi vào log hệ thống với tiền tố `[FPSTracer]`.

## Build

Yêu cầu macOS có Xcode.

```sh
make            # tạo build/libFPSTracer.dylib (arm64, iOS 12+)
make clean
```

Mỗi lần push lên `main`, GitHub Actions tự build và đính kèm file `libFPSTracer.dylib` vào phần
**Artifacts** của lần chạy. Push một tag dạng `v1.0.0` để tự tạo Release kèm dylib.

## Cài đặt

Dylib cần được inject vào IPA của game bằng công cụ sideload hỗ trợ inject dylib
(ví dụ Sideloadly), rồi ký và cài lại lên máy. Dylib đã được ký ad-hoc sẵn, công cụ sideload sẽ ký lại bằng chứng chỉ của bạn.

## Cấu trúc

```
Sources/
  FPSTracer.mm   điểm vào: constructor chạy khi dylib được nạp
  FTHook.*       hook CAMetalLayer nextDrawable để đếm khung hình
  FTGameState.*  đọc Unity Time.timeScale và tên scene để biết có đang trong trận không
  FTMeter.*      gom số liệu FPS, thời gian khung hình
  FTSettings.*   thiết lập từng cửa sổ (hiện/ẩn, font, cỡ chữ, độ mờ nền, vị trí)
  FTWidget.*     một cửa sổ nổi riêng, kéo thả được
  FTSettingsPanel.*  bảng cài đặt, tự ẩn sau 5 giây
  FTOverlay.*    điều phối các cửa sổ, logic đồng hồ RT / IGT
Makefile
.github/workflows/build.yml
```

## Lưu ý

- Chỉ hỗ trợ game render bằng Metal. Game dùng engine khác sẽ rơi về chế độ `(UI)`.
- Dự án không liên kết với Mojang hay Microsoft. Minecraft là nhãn hiệu của chủ sở hữu tương ứng.
