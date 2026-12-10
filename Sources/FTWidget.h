#import <UIKit/UIKit.h>
#import "FTSettings.h"

NS_ASSUME_NONNULL_BEGIN

/// Cửa sổ không bao giờ trở thành key window, để không cướp bàn phím/focus của game.
@interface FTWindow : UIWindow
/// Gọi mỗi khi có sự kiện chạm vào cửa sổ; `touching` là YES nếu còn ngón tay đang đặt trên màn hình.
@property (nonatomic, copy, nullable) void (^onTouchActivity)(BOOL touching);
@end

FTWindow *FTCreateWindow(CGRect frame, CGFloat levelOffset);
/// Kẹp cửa sổ vào trong màn hình.
void FTClampWindow(UIWindow *window);
/// Đặt cửa sổ theo tỉ lệ vị trí (0...1) của màn hình.
void FTPlaceWindow(UIWindow *window, CGPoint fraction);
CGPoint FTFractionOfWindow(UIWindow *window);

/// Một cửa sổ nổi riêng: một nhãn chữ trên nền mờ, kéo thả được, kiểu chữ lấy từ `FTSettings`.
@interface FTWidget : NSObject

/// `sample` là chuỗi dài nhất có thể hiện, để cửa sổ có chiều rộng cố định, không giật khi số đổi.
- (instancetype)initWithItem:(FTItem)item sample:(NSString *)sample;

@property (nonatomic, readonly) FTItem item;
@property (nonatomic, copy) NSString *text;
@property (nonatomic, strong) UIColor *textColor;
/// Hiện hoặc ẩn cả cửa sổ.
@property (nonatomic) BOOL shown;

@property (nonatomic, copy, nullable) void (^onTap)(void);
@property (nonatomic, copy, nullable) void (^onLongPress)(void);

/// Đọc lại font, cỡ chữ và độ mờ nền từ `FTSettings`.
- (void)applyStyle;
- (void)reapplyPosition;

/// Thay nội dung bằng hộp hỏi `title` với hai nút Yes / No, cho tới khi gọi `hideConfirm`.
@property (nonatomic, readonly) BOOL confirming;
- (void)showConfirmWithTitle:(NSString *)title
                         yes:(void (^)(void))yes
                          no:(void (^)(void))no;
- (void)hideConfirm;

@end

NS_ASSUME_NONNULL_END
