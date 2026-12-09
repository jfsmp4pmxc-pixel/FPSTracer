#import "FTHook.h"
#import "FTMeter.h"

#import <Metal/Metal.h>
#import <QuartzCore/CAMetalLayer.h>
#import <objc/runtime.h>

typedef id<CAMetalDrawable> (*FTNextDrawableFn)(id, SEL);

static FTNextDrawableFn gOriginalNextDrawable = NULL;

// Game gọi nextDrawable đúng một lần cho mỗi khung hình, nên đếm ở đây
// phản ánh FPS render thật, không phụ thuộc tần số refresh của màn hình.
static id<CAMetalDrawable> FTNextDrawable(id layer, SEL cmd) {
    id<CAMetalDrawable> drawable = gOriginalNextDrawable(layer, cmd);
    if (drawable) {
        [[FTMeter shared] recordMetalFrame];
    }
    return drawable;
}

void FTInstallFrameHook(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        Method method = class_getInstanceMethod([CAMetalLayer class], @selector(nextDrawable));
        if (!method) return;
        gOriginalNextDrawable = (FTNextDrawableFn)method_setImplementation(method, (IMP)FTNextDrawable);
    });
}
