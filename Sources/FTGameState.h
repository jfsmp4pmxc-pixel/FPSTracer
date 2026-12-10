#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Đọc trạng thái của game Unity (il2cpp) để đồng hồ IGT biết khi nào đang trong trận.
///
/// Hai tín hiệu, đều chỉ đọc, không hook, không ghi gì vào game:
///  - `Time.timeScale`: bằng 0 khi game tạm dừng.
///  - Tên scene đang hoạt động: để phân biệt màn chơi với menu, bản đồ, cửa hàng...
///
/// Nếu không đọc được (game không dùng il2cpp, hoặc runtime chưa sẵn sàng) thì
/// `available` là NO, `isPlaying` luôn trả YES và `sceneName` là nil.
@interface FTGameState : NSObject

+ (instancetype)shared;

/// YES khi đã đọc được `Time.timeScale` ít nhất một lần.
@property (nonatomic, readonly) BOOL available;

/// YES nếu game đang chạy (`timeScale` > 0), hoặc nếu không xác định được. Gọi trên main thread.
- (BOOL)isPlaying;

/// Giá trị `Time.timeScale`, hoặc -1 nếu không đọc được. Gọi trên main thread.
- (float)timeScale;

/// Tên scene đang hoạt động, hoặc nil nếu không đọc được. Gọi trên main thread.
- (nullable NSString *)sceneName;

@end

NS_ASSUME_NONNULL_END
