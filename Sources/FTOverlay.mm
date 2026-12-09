#import "FTOverlay.h"
#import "FTMeter.h"

#import <UIKit/UIKit.h>

static NSString *const kPositionKey = @"FPSTracer.position";
static NSString *const kDetailKey = @"FPSTracer.detail";

static const CGFloat kWidth = 168.0;
static const CGFloat kHeightCompact = 28.0;
static const CGFloat kHeightDetail = 46.0;
static const CGFloat kMargin = 4.0;

#pragma mark - Window

/// Không bao giờ trở thành key window để không cướp bàn phím/focus của game.
@interface FTWindow : UIWindow
@end

@implementation FTWindow
- (BOOL)canBecomeKeyWindow {
    return NO;
}
@end

@interface FTRootViewController : UIViewController
@end

@implementation FTRootViewController
- (BOOL)shouldAutorotate {
    return YES;
}
- (UIInterfaceOrientationMask)supportedInterfaceOrientations {
    return UIInterfaceOrientationMaskAll;
}
@end

static UIWindowScene *FTActiveScene(void) API_AVAILABLE(ios(13.0)) {
    UIWindowScene *fallback = nil;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        if (scene.activationState == UISceneActivationStateForegroundActive) {
            return (UIWindowScene *)scene;
        }
        if (!fallback) fallback = (UIWindowScene *)scene;
    }
    return fallback;
}

#pragma mark - Overlay

@implementation FTOverlay {
    FTWindow *_window;
    UIView *_pill;
    UILabel *_fpsLabel;
    UILabel *_detailLabel;
    NSTimer *_timer;

    BOOL _started;
    BOOL _detail;
    CGPoint _fraction;     // vị trí theo tỉ lệ màn hình (0...1), giữ nguyên khi xoay máy

    CGPoint _dragStartTouch;
    CGPoint _dragStartOrigin;
}

+ (instancetype)shared {
    static FTOverlay *overlay;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ overlay = [[FTOverlay alloc] init]; });
    return overlay;
}

- (void)start {
    if (_started) return;
    _started = YES;

    if (UIApplication.sharedApplication.applicationState == UIApplicationStateActive) {
        [self show];
        return;
    }
    [NSNotificationCenter.defaultCenter addObserver:self
                                           selector:@selector(appDidBecomeActive)
                                               name:UIApplicationDidBecomeActiveNotification
                                             object:nil];
}

- (void)appDidBecomeActive {
    [NSNotificationCenter.defaultCenter removeObserver:self
                                                  name:UIApplicationDidBecomeActiveNotification
                                                object:nil];
    [self show];
}

#pragma mark Build UI

- (void)show {
    if (_window) return;

    [self loadSettings];

    CGRect frame = CGRectMake(0, 0, kWidth, [self currentHeight]);
    if (@available(iOS 13.0, *)) {
        UIWindowScene *scene = FTActiveScene();
        if (scene) _window = [[FTWindow alloc] initWithWindowScene:scene];
    }
    if (!_window) _window = [[FTWindow alloc] initWithFrame:frame];

    _window.frame = frame;
    _window.windowLevel = UIWindowLevelAlert + 1000;
    _window.backgroundColor = UIColor.clearColor;

    FTRootViewController *controller = [[FTRootViewController alloc] init];
    controller.view.backgroundColor = UIColor.clearColor;
    _window.rootViewController = controller;

    _pill = [[UIView alloc] initWithFrame:controller.view.bounds];
    _pill.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _pill.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.5];
    _pill.layer.cornerRadius = 8.0;
    _pill.layer.masksToBounds = YES;
    [controller.view addSubview:_pill];

    _fpsLabel = [[UILabel alloc] initWithFrame:CGRectMake(8, 0, kWidth - 16, kHeightCompact)];
    _fpsLabel.font = [UIFont monospacedDigitSystemFontOfSize:17 weight:UIFontWeightBold];
    _fpsLabel.textAlignment = NSTextAlignmentCenter;
    _fpsLabel.adjustsFontSizeToFitWidth = YES;
    _fpsLabel.minimumScaleFactor = 0.7;
    _fpsLabel.text = @"-- FPS";
    _fpsLabel.textColor = UIColor.lightGrayColor;
    [_pill addSubview:_fpsLabel];

    _detailLabel = [[UILabel alloc] initWithFrame:CGRectMake(8, kHeightCompact - 4, kWidth - 16, 18)];
    _detailLabel.font = [UIFont monospacedDigitSystemFontOfSize:10 weight:UIFontWeightMedium];
    _detailLabel.textColor = [UIColor colorWithWhite:1.0 alpha:0.85];
    _detailLabel.textAlignment = NSTextAlignmentCenter;
    _detailLabel.adjustsFontSizeToFitWidth = YES;
    _detailLabel.minimumScaleFactor = 0.7;
    _detailLabel.alpha = _detail ? 1.0 : 0.0;
    [_pill addSubview:_detailLabel];

    [_pill addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleTap:)]];
    [_pill addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePan:)]];
    UILongPressGestureRecognizer *press =
        [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(handleLongPress:)];
    press.minimumPressDuration = 0.6;
    [_pill addGestureRecognizer:press];

    [self applyPosition];
    _window.hidden = NO;

    [[FTMeter shared] start];

    __weak FTOverlay *weakSelf = self;
    _timer = [NSTimer timerWithTimeInterval:0.5 repeats:YES block:^(NSTimer *timer) {
        [weakSelf refresh];
    }];
    [[NSRunLoop mainRunLoop] addTimer:_timer forMode:NSRunLoopCommonModes];

    [UIDevice.currentDevice beginGeneratingDeviceOrientationNotifications];
    [NSNotificationCenter.defaultCenter addObserver:self
                                           selector:@selector(orientationChanged)
                                               name:UIDeviceOrientationDidChangeNotification
                                             object:nil];
}

#pragma mark Refresh

- (void)refresh {
    FTStats stats = [[FTMeter shared] sample];

    UIColor *color;
    if (stats.fps <= 0)       color = UIColor.lightGrayColor;
    else if (stats.fps >= 55) color = [UIColor colorWithRed:0.30 green:0.85 blue:0.39 alpha:1.0];
    else if (stats.fps >= 30) color = [UIColor colorWithRed:1.00 green:0.70 blue:0.20 alpha:1.0];
    else                      color = [UIColor colorWithRed:1.00 green:0.27 blue:0.23 alpha:1.0];

    NSString *suffix = (stats.source == FTSourceDisplayLink) ? @" (UI)" : @"";
    _fpsLabel.text = stats.fps > 0
        ? [NSString stringWithFormat:@"%.0f FPS%@", stats.fps, suffix]
        : @"-- FPS";
    _fpsLabel.textColor = color;

    if (_detail) {
        _detailLabel.text = [NSString stringWithFormat:@"%.1fms | max %.1f | low %.0f",
                             stats.avgFrameMs, stats.worstFrameMs, stats.lowFPS];
    }
}

#pragma mark Gestures

- (void)handleTap:(UITapGestureRecognizer *)gesture {
    _detail = !_detail;
    [NSUserDefaults.standardUserDefaults setBool:_detail forKey:kDetailKey];

    [UIView animateWithDuration:0.2 animations:^{
        CGRect frame = self->_window.frame;
        frame.size.height = [self currentHeight];
        self->_window.frame = frame;
        self->_detailLabel.alpha = self->_detail ? 1.0 : 0.0;
    }];
    [self applyPosition];
}

- (void)handleLongPress:(UILongPressGestureRecognizer *)gesture {
    if (gesture.state != UIGestureRecognizerStateBegan) return;
    [[FTMeter shared] resetLow];
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
}

- (void)handlePan:(UIPanGestureRecognizer *)gesture {
    // Dùng toạ độ màn hình (không đổi khi window di chuyển) để kéo không bị giật.
    CGPoint local = [gesture locationInView:_window];
    CGPoint touch = [_window convertPoint:local toCoordinateSpace:_window.screen.coordinateSpace];

    switch (gesture.state) {
        case UIGestureRecognizerStateBegan:
            _dragStartTouch = touch;
            _dragStartOrigin = _window.frame.origin;
            break;
        case UIGestureRecognizerStateChanged: {
            CGPoint origin = CGPointMake(_dragStartOrigin.x + touch.x - _dragStartTouch.x,
                                         _dragStartOrigin.y + touch.y - _dragStartTouch.y);
            [self moveWindowToOrigin:origin];
            break;
        }
        case UIGestureRecognizerStateEnded:
        case UIGestureRecognizerStateCancelled:
            [self saveFractionFromFrame];
            break;
        default:
            break;
    }
}

#pragma mark Position

- (CGFloat)currentHeight {
    return _detail ? kHeightDetail : kHeightCompact;
}

- (void)moveWindowToOrigin:(CGPoint)origin {
    CGSize screen = _window.screen.bounds.size;
    CGSize size = _window.frame.size;
    CGFloat x = MIN(MAX(origin.x, kMargin), MAX(kMargin, screen.width - size.width - kMargin));
    CGFloat y = MIN(MAX(origin.y, kMargin), MAX(kMargin, screen.height - size.height - kMargin));
    _window.frame = CGRectMake(x, y, size.width, size.height);
}

- (void)saveFractionFromFrame {
    CGSize screen = _window.screen.bounds.size;
    CGRect frame = _window.frame;
    CGFloat spanX = screen.width - frame.size.width - 2 * kMargin;
    CGFloat spanY = screen.height - frame.size.height - 2 * kMargin;
    _fraction.x = spanX > 1 ? MIN(MAX((frame.origin.x - kMargin) / spanX, 0), 1) : 0;
    _fraction.y = spanY > 1 ? MIN(MAX((frame.origin.y - kMargin) / spanY, 0), 1) : 0;
    [NSUserDefaults.standardUserDefaults setObject:@[@(_fraction.x), @(_fraction.y)] forKey:kPositionKey];
}

- (void)applyPosition {
    CGSize screen = _window.screen.bounds.size;
    CGSize size = _window.frame.size;
    CGPoint origin = CGPointMake(kMargin + _fraction.x * (screen.width - size.width - 2 * kMargin),
                                 kMargin + _fraction.y * (screen.height - size.height - 2 * kMargin));
    [self moveWindowToOrigin:origin];
}

- (void)orientationChanged {
    // Chờ animation xoay màn hình xong rồi mới đặt lại vị trí theo tỉ lệ.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self applyPosition];
    });
}

#pragma mark Settings

- (void)loadSettings {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    _detail = [defaults boolForKey:kDetailKey];

    NSArray *saved = [defaults arrayForKey:kPositionKey];
    if (saved.count == 2) {
        _fraction = CGPointMake([saved[0] doubleValue], [saved[1] doubleValue]);
    } else {
        _fraction = CGPointMake(0.05, 0.08);
    }
}

@end
