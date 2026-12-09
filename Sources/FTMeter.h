#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, FTSource) {
    FTSourceNone = 0,
    /// Đếm số lần game xin drawable từ CAMetalLayer: đây là FPS thật của game.
    FTSourceMetal,
    /// Dự phòng khi không thấy khung hình Metal nào: tần số refresh của UI.
    FTSourceDisplayLink,
};

typedef struct {
    double fps;           // số khung hình / giây trong cửa sổ lấy mẫu vừa rồi
    double avgFrameMs;    // thời gian trung bình giữa hai khung hình (ms)
    double worstFrameMs;  // khung hình chậm nhất trong cửa sổ (ms)
    double lowFPS;        // FPS thấp nhất kể từ lần reset gần nhất
    FTSource source;
} FTStats;

/// Gom số liệu khung hình. `recordMetalFrame` có thể gọi từ bất kỳ thread nào.
@interface FTMeter : NSObject

+ (instancetype)shared;

/// Bắt đầu theo dõi (bật CADisplayLink dự phòng). Gọi trên main thread.
- (void)start;

/// Ghi nhận một khung hình do game render (gọi từ hook CAMetalLayer).
- (void)recordMetalFrame;

/// Trả về số liệu của cửa sổ vừa qua rồi bắt đầu cửa sổ mới. Gọi trên main thread.
- (FTStats)sample;

/// Xoá giá trị FPS thấp nhất đã ghi.
- (void)resetLow;

@end

NS_ASSUME_NONNULL_END
