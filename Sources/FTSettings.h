#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Các cửa sổ nổi. Bốn mục đầu chỉnh được trong cài đặt, `FTItemGear` là nút mở cài đặt.
typedef NS_ENUM(NSInteger, FTItem) {
    FTItemFPS = 0,
    FTItemDetails,
    FTItemIGT,
    FTItemRT,
    FTItemGear,
    FTItemCount
};

/// Số mục hiện trong bộ chọn của cài đặt (FPS, Details, IGT, RT).
static const NSInteger kFTSelectableItems = 4;

static const CGFloat kFTFontSizeMin = 8.0;
static const CGFloat kFTFontSizeMax = 40.0;

/// Cấu hình của từng cửa sổ, tự lưu vào NSUserDefaults. Gọi trên main thread.
@interface FTSettings : NSObject

+ (instancetype)shared;

/// Bật chế độ Speedrun (hiện đồng hồ IGT).
@property (nonatomic) BOOL speedrun;

- (BOOL)isVisibleForItem:(FTItem)item;
- (void)setVisible:(BOOL)visible forItem:(FTItem)item;

/// Chỉ số font trong `+fontNames`.
- (NSInteger)fontIndexForItem:(FTItem)item;
- (void)setFontIndex:(NSInteger)index forItem:(FTItem)item;

- (CGFloat)fontSizeForItem:(FTItem)item;
- (void)setFontSize:(CGFloat)size forItem:(FTItem)item;

/// Độ đậm của nền (0 = trong suốt, 1 = đặc).
- (CGFloat)opacityForItem:(FTItem)item;
- (void)setOpacity:(CGFloat)opacity forItem:(FTItem)item;

/// Vị trí theo tỉ lệ màn hình (0...1), giữ nguyên khi xoay máy.
- (CGPoint)positionForItem:(FTItem)item;
- (void)setPosition:(CGPoint)position forItem:(FTItem)item;

@property (nonatomic) CGPoint panelPosition;

/// Tên các scene Unity mà người dùng đã đánh dấu là "đang trong trận". Rỗng nghĩa là mọi scene đều tính.
@property (nonatomic, readonly) NSArray<NSString *> *matchScenes;
- (BOOL)isMatchScene:(NSString *)name;
- (void)setMatchScene:(NSString *)name marked:(BOOL)marked;

+ (NSString *)titleForItem:(FTItem)item;
+ (NSArray<NSString *> *)fontNames;
/// Font đậm theo chỉ số trong `+fontNames`; rơi về font hệ thống nếu máy không có.
+ (UIFont *)fontAtIndex:(NSInteger)index size:(CGFloat)size;

@end

NS_ASSUME_NONNULL_END
