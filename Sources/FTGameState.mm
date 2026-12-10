#import "FTGameState.h"

#import <QuartzCore/QuartzCore.h>
#import <dlfcn.h>
#import <math.h>

typedef void *(*FTResolveIcallFn)(const char *name);
typedef float (*FTGetFloatFn)(void);

/// Giữa hai lần thử resolve (giây). Unity có thể chưa khởi tạo xong lúc dylib vừa được nạp.
static const CFTimeInterval kRetryInterval = 3.0;
/// timeScale nhỏ hơn mức này coi là game đang đứng.
static const float kPausedBelow = 0.001f;

@implementation FTGameState {
    FTGetFloatFn _getTimeScale;
    CFTimeInterval _lastAttempt;
    BOOL _loggedFailure;
}

+ (instancetype)shared {
    static FTGameState *state;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ state = [[FTGameState alloc] init]; });
    return state;
}

- (BOOL)available {
    return _getTimeScale != NULL;
}

- (void)resolveIfNeeded {
    if (_getTimeScale) return;

    CFTimeInterval now = CACurrentMediaTime();
    if (_lastAttempt > 0 && now - _lastAttempt < kRetryInterval) return;
    _lastAttempt = now;

    FTResolveIcallFn resolve = (FTResolveIcallFn)dlsym(RTLD_DEFAULT, "il2cpp_resolve_icall");
    if (!resolve) {
        if (!_loggedFailure) {
            NSLog(@"[FPSTracer] il2cpp_resolve_icall not found: in-game time cannot follow pauses");
            _loggedFailure = YES;
        }
        return;
    }

    void *fn = resolve("UnityEngine.Time::get_timeScale()");
    if (!fn) {
        if (!_loggedFailure) {
            NSLog(@"[FPSTracer] icall UnityEngine.Time::get_timeScale() not found");
            _loggedFailure = YES;
        }
        return;
    }

    _getTimeScale = (FTGetFloatFn)fn;
    NSLog(@"[FPSTracer] Reading Unity Time.timeScale for in-game time");
}

- (BOOL)isPlaying {
    [self resolveIfNeeded];
    if (!_getTimeScale) return YES;

    float scale = _getTimeScale();
    if (!isfinite(scale)) return YES;
    return scale > kPausedBelow;
}

@end
