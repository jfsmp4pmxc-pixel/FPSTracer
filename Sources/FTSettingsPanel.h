#import <UIKit/UIKit.h>
#import "FTSettings.h"

NS_ASSUME_NONNULL_BEGIN

/// Bảng cài đặt chi tiết: chọn một mục (FPS / Details / IGT / RT) rồi chỉnh hiện/ẩn,
/// font, cỡ chữ và độ mờ nền riêng cho mục đó. Tự ẩn sau 5 giây không chạm vào.
@interface FTSettingsPanel : NSObject

/// Gọi mỗi khi một thiết lập của `item` đổi (kể cả đang kéo thanh trượt).
@property (nonatomic, copy, nullable) void (^onItemChanged)(FTItem item);
/// Gọi khi bật/tắt Speedrun mode.
@property (nonatomic, copy, nullable) void (^onSpeedrunChanged)(void);

@property (nonatomic, readonly) BOOL isShown;

- (void)show;
- (void)hide;
- (void)toggle;
- (void)reapplyPosition;

@end

NS_ASSUME_NONNULL_END
