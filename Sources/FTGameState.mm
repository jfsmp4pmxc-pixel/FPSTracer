#import "FTGameState.h"

#import <QuartzCore/QuartzCore.h>
#import <dlfcn.h>
#import <math.h>
#import <stdint.h>

typedef void *(*FTResolveIcallFn)(const char *name);
typedef float (*FTGetFloatFn)(void);
/// Unity 2019+: `GetActiveScene_Injected(out Scene)`, Scene chỉ có một int handle.
typedef void (*FTGetSceneInjectedFn)(int32_t *scene);
/// Unity cũ hơn: `GetActiveScene()` trả về struct 4 byte, tức là một int.
typedef int32_t (*FTGetSceneFn)(void);
typedef void *(*FTGetSceneNameFn)(int32_t handle);

/// Bố cục của System.String trong il2cpp: header đối tượng, độ dài, rồi các ký tự UTF-16.
struct FTIl2CppString {
    void *klass;
    void *monitor;
    int32_t length;
    uint16_t chars[1];
};

/// Giữa hai lần thử resolve (giây). Unity có thể chưa khởi tạo xong lúc dylib vừa được nạp.
static const CFTimeInterval kRetryInterval = 3.0;
/// Số lần thử tối đa cho phần đọc scene, để không gọi mãi một icall không tồn tại.
static const int kMaxSceneAttempts = 5;
/// timeScale nhỏ hơn mức này coi là game đang đứng.
static const float kPausedBelow = 0.001f;

@implementation FTGameState {
    FTGetFloatFn _getTimeScale;
    FTGetSceneInjectedFn _getSceneInjected;
    FTGetSceneFn _getScene;
    FTGetSceneNameFn _getSceneName;
    CFTimeInterval _lastAttempt;
    int _sceneAttempts;
    BOOL _loggedNoRuntime;
    BOOL _loggedNoTimeScale;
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

- (BOOL)sceneReadable {
    return _getSceneName != NULL && (_getSceneInjected != NULL || _getScene != NULL);
}

- (void)resolveIfNeeded {
    BOOL needTime = (_getTimeScale == NULL);
    BOOL needScene = ![self sceneReadable] && _sceneAttempts < kMaxSceneAttempts;
    if (!needTime && !needScene) return;

    CFTimeInterval now = CACurrentMediaTime();
    if (_lastAttempt > 0 && now - _lastAttempt < kRetryInterval) return;
    _lastAttempt = now;

    FTResolveIcallFn resolve = (FTResolveIcallFn)dlsym(RTLD_DEFAULT, "il2cpp_resolve_icall");
    if (!resolve) {
        if (!_loggedNoRuntime) {
            NSLog(@"[FPSTracer] il2cpp_resolve_icall not found: game state cannot be read");
            _loggedNoRuntime = YES;
        }
        return;
    }

    if (needTime) {
        void *fn = resolve("UnityEngine.Time::get_timeScale()");
        if (fn) {
            _getTimeScale = (FTGetFloatFn)fn;
            NSLog(@"[FPSTracer] Reading Unity Time.timeScale");
        } else if (!_loggedNoTimeScale) {
            NSLog(@"[FPSTracer] icall UnityEngine.Time::get_timeScale() not found");
            _loggedNoTimeScale = YES;
        }
    }

    if (needScene) {
        _sceneAttempts++;
        void *name = resolve("UnityEngine.SceneManagement.Scene::GetNameInternal(System.Int32)");
        void *injected = resolve("UnityEngine.SceneManagement.SceneManager::GetActiveScene_Injected(UnityEngine.SceneManagement.Scene&)");
        void *byValue = injected ? NULL : resolve("UnityEngine.SceneManagement.SceneManager::GetActiveScene()");
        if (name && (injected || byValue)) {
            _getSceneName = (FTGetSceneNameFn)name;
            _getSceneInjected = (FTGetSceneInjectedFn)injected;
            _getScene = (FTGetSceneFn)byValue;
            NSLog(@"[FPSTracer] Reading the active Unity scene name");
        } else if (_sceneAttempts == kMaxSceneAttempts) {
            NSLog(@"[FPSTracer] Unity scene icalls not found: match detection uses timeScale only");
        }
    }
}

- (float)timeScale {
    [self resolveIfNeeded];
    if (!_getTimeScale) return -1.0f;
    float scale = _getTimeScale();
    return isfinite(scale) ? scale : -1.0f;
}

- (BOOL)isPlaying {
    float scale = [self timeScale];
    if (scale < 0) return YES;   // không đọc được: coi như đang chạy
    return scale > kPausedBelow;
}

- (NSString *)sceneName {
    [self resolveIfNeeded];
    if (![self sceneReadable]) return nil;

    int32_t handle = 0;
    if (_getSceneInjected) {
        _getSceneInjected(&handle);
    } else {
        handle = _getScene();
    }

    const FTIl2CppString *string = (const FTIl2CppString *)_getSceneName(handle);
    if (!string || string->length <= 0 || string->length > 128) return nil;
    return [NSString stringWithCharacters:(const unichar *)string->chars length:(NSUInteger)string->length];
}

@end
