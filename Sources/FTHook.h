#import <Foundation/Foundation.h>

/// Hook `-[CAMetalLayer nextDrawable]` để đếm khung hình thật của game.
/// An toàn khi gọi nhiều lần: chỉ cài đặt một lần.
void FTInstallFrameHook(void);
