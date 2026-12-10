#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Đoán xem game có đang chạy hay không, dùng cho đồng hồ IGT của chế độ Speedrun.
///
/// Stick War Legacy là game Unity. Khi tạm dừng game hoặc ở màn hình kết thúc ván,
/// các game Unity thường đặt `Time.timeScale = 0`. Lớp này đọc giá trị đó qua
/// icall của il2cpp (chỉ đọc, không hook, không ghi gì vào game).
///
/// Nếu không đọc được (game không dùng il2cpp, hoặc runtime chưa sẵn sàng) thì
/// `available` là NO và `isPlaying` luôn trả YES.
@interface FTGameState : NSObject

+ (instancetype)shared;

/// YES khi đã đọc được `Time.timeScale` ít nhất một lần.
@property (nonatomic, readonly) BOOL available;

/// YES nếu game đang chạy (`timeScale` > 0), hoặc nếu không xác định được. Gọi trên main thread.
- (BOOL)isPlaying;

@end

NS_ASSUME_NONNULL_END
