#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Cửa sổ nổi hiển thị FPS, kéo thả được.
///   - Chạm một lần: bật/tắt chế độ chi tiết
///   - Giữ lâu: xoá FPS thấp nhất đã ghi
///   - Kéo: di chuyển (vị trí được nhớ lại cho lần sau)
@interface FTOverlay : NSObject

+ (instancetype)shared;

/// Hiện overlay ngay nếu app đang active, nếu chưa thì chờ đến khi active. Gọi trên main thread.
- (void)start;

@end

NS_ASSUME_NONNULL_END
