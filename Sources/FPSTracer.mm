// FPSTracer: dylib hiển thị FPS dạng cửa sổ nổi cho game iOS (Metal).
//
// Dylib không có main(): khi được nạp vào app, hàm constructor dưới đây chạy
// tự động, cài hook đếm khung hình rồi dựng overlay trên main thread.

#import <Foundation/Foundation.h>

#import "FTHook.h"
#import "FTOverlay.h"

__attribute__((constructor))
static void FTEntry(void) {
    @autoreleasepool {
        FTInstallFrameHook();
        dispatch_async(dispatch_get_main_queue(), ^{
            [[FTOverlay shared] start];
        });
    }
}
