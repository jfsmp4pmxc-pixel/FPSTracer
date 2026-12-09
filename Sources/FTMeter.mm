#import "FTMeter.h"

#import <QuartzCore/QuartzCore.h>
#import <os/lock.h>

/// Nếu Metal im lặng quá lâu (menu tải, game tạm dừng...) thì CADisplayLink mới được tính.
static const CFTimeInterval kMetalStaleAfter = 2.0;
/// Khoảng cách giữa hai khung hình lớn hơn mức này coi là ngắt quãng, không tính vào trung bình.
static const CFTimeInterval kMaxFrameGap = 1.0;

@implementation FTMeter {
    os_unfair_lock _lock;
    CADisplayLink *_link;

    // Bộ cộng dồn của cửa sổ lấy mẫu hiện tại (được bảo vệ bởi _lock).
    NSUInteger _frames;
    NSUInteger _gapCount;
    double _gapSum;
    double _gapMax;
    CFTimeInterval _lastFrameTime;
    CFTimeInterval _windowStart;
    CFTimeInterval _lastMetalTime;
    FTSource _source;
    double _lowFPS;
}

+ (instancetype)shared {
    static FTMeter *meter;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ meter = [[FTMeter alloc] init]; });
    return meter;
}

- (instancetype)init {
    if ((self = [super init])) {
        _lock = OS_UNFAIR_LOCK_INIT;
    }
    return self;
}

- (void)start {
    if (_link) return;

    os_unfair_lock_lock(&_lock);
    _windowStart = CACurrentMediaTime();
    os_unfair_lock_unlock(&_lock);

    _link = [CADisplayLink displayLinkWithTarget:self selector:@selector(displayLinkTick:)];
    [_link addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
}

// Phải được gọi khi đang giữ _lock.
- (void)recordLockedAt:(CFTimeInterval)now {
    if (_lastFrameTime > 0) {
        double gap = now - _lastFrameTime;
        if (gap < kMaxFrameGap) {
            _gapSum += gap;
            _gapCount++;
            if (gap > _gapMax) _gapMax = gap;
        }
    }
    _lastFrameTime = now;
    _frames++;
}

- (void)recordMetalFrame {
    CFTimeInterval now = CACurrentMediaTime();
    os_unfair_lock_lock(&_lock);
    _lastMetalTime = now;
    _source = FTSourceMetal;
    [self recordLockedAt:now];
    os_unfair_lock_unlock(&_lock);
}

- (void)displayLinkTick:(CADisplayLink *)link {
    CFTimeInterval now = CACurrentMediaTime();
    os_unfair_lock_lock(&_lock);
    if (_lastMetalTime == 0 || now - _lastMetalTime > kMetalStaleAfter) {
        _source = FTSourceDisplayLink;
        [self recordLockedAt:now];
    }
    os_unfair_lock_unlock(&_lock);
}

- (FTStats)sample {
    CFTimeInterval now = CACurrentMediaTime();
    FTStats stats = {0};

    os_unfair_lock_lock(&_lock);
    CFTimeInterval elapsed = now - _windowStart;
    if (_windowStart > 0 && elapsed > 0) {
        stats.fps = (double)_frames / elapsed;
        stats.avgFrameMs = _gapCount ? (_gapSum / (double)_gapCount) * 1000.0 : 0.0;
        stats.worstFrameMs = _gapMax * 1000.0;
    }
    if (stats.fps > 0 && (_lowFPS == 0 || stats.fps < _lowFPS)) {
        _lowFPS = stats.fps;
    }
    stats.lowFPS = _lowFPS;
    stats.source = _source;

    _frames = 0;
    _gapCount = 0;
    _gapSum = 0;
    _gapMax = 0;
    _windowStart = now;
    os_unfair_lock_unlock(&_lock);

    return stats;
}

- (void)resetLow {
    os_unfair_lock_lock(&_lock);
    _lowFPS = 0;
    os_unfair_lock_unlock(&_lock);
}

@end
