# FPSTracer

Dylib hiển thị **FPS** và **đồng hồ bấm giờ** dạng cửa sổ nổi cho game iOS dùng Metal (viết cho Minecraft trên iOS).
Chỉ đo và hiển thị, không can thiệp vào gameplay.

## Tính năng

- Đếm **FPS thật của game** bằng cách đếm số lần game xin drawable từ `CAMetalLayer`,
  không phụ thuộc tần số refresh của màn hình (ví dụ game khoá 60 FPS trên máy 120 Hz vẫn hiện đúng 60).
- Nếu không thấy khung hình Metal nào, tự chuyển sang đo tần số refresh của UI và ghi chú `(UI)` sau số FPS.
- Màu theo mức FPS: xanh (>= 55), cam (>= 30), đỏ (< 30).
- Chế độ chi tiết: thời gian khung hình trung bình, khung hình chậm nhất, FPS thấp nhất.
- Đồng hồ bấm giờ tới 1/100 giây: đỏ (chưa chạy), xanh lá (đang chạy), xanh dương (tạm dừng).
- Bật/tắt riêng từng phần (FPS, Timer, Detail) bằng menu `•••`.
- Thanh trượt **Size** (60% đến 180%) đổi kích thước toàn bộ overlay, thanh trượt **Opacity** chỉnh độ đậm của nền
  (0% là trong suốt hoàn toàn, chữ vẫn có viền bóng đen để dễ đọc).
- Font **SF Mono** (font monospace của hệ thống iOS). Máy iOS 12 chưa có font này nên tạm dùng font hệ thống có số cách đều.
- Không chiếm focus/bàn phím của game, tự nhớ vị trí, kích thước, độ mờ và các tuỳ chọn bật/tắt.

## Cách dùng

| Thao tác | Kết quả |
| --- | --- |
| Chạm nút `•••` | Mở/đóng menu: bật/tắt `FPS` / `Timer` / `Detail`, thanh trượt `Size` và `Opacity` |
| Chạm vào đồng hồ | Chạy → tạm dừng → chạy tiếp |
| Giữ lâu trên đồng hồ | Đặt đồng hồ về `00:00.00` |
| Giữ lâu trên số FPS | Reset giá trị FPS thấp nhất |
| Kéo | Di chuyển cửa sổ |

Khi tắt cả FPS lẫn Timer, cửa sổ chỉ còn nhãn `FPSTracer` và nút `•••` để bật lại.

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
  FTMeter.*      gom số liệu FPS, thời gian khung hình
  FTOverlay.*    cửa sổ nổi, cử chỉ, lưu vị trí
Makefile
.github/workflows/build.yml
```

## Lưu ý

- Chỉ hỗ trợ game render bằng Metal. Game dùng engine khác sẽ rơi về chế độ `(UI)`.
- Dự án không liên kết với Mojang hay Microsoft. Minecraft là nhãn hiệu của chủ sở hữu tương ứng.
