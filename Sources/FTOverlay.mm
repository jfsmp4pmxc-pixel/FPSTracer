#import "FTOverlay.h"
#import "FTMeter.h"

#import <UIKit/UIKit.h>

static NSString *const kPositionKey = @"FPSTracer.position";
static NSString *const kDetailKey   = @"FPSTracer.detail";
static NSString *const kFPSOnKey    = @"FPSTracer.fpsOn";
static NSString *const kTimerOnKey  = @"FPSTracer.timerOn";
static NSString *const kScaleKey    = @"FPSTracer.scale";
static NSString *const kOpacityKey  = @"FPSTracer.bgOpacity";

// Kích thước gốc (khi Size = 100%). Phần hiển thị nhân với _scale.
static const CGFloat kWidth        = 168.0;
static const CGFloat kRowHeight    = 28.0;
static const CGFloat kDetailHeight = 18.0;

// Menu cài đặt có kích thước cố định để thanh trượt luôn dễ dùng.
static const CGFloat kGearSize     = 22.0;
static const CGFloat kMenuWidth    = 196.0;
static const CGFloat kMenuHeight   = 96.0;
static const CGFloat kMargin       = 4.0;

static const float kScaleMin   = 0.6f;
static const float kScaleMax   = 1.8f;
static const float kScaleInit  = 1.0f;
static const float kOpacityInit = 0.5f;

/// Font mono của hệ thống: trên iOS đây chính là SF Mono. Máy iOS 12 chưa có
/// monospacedSystemFont nên dùng số cách đều của font hệ thống làm phương án dự phòng.
static UIFont *FTMono(CGFloat size, UIFontWeight weight) {
    if (@available(iOS 13.0, *)) {
        return [UIFont monospacedSystemFontOfSize:size weight:weight];
    }
    return [UIFont monospacedDigitSystemFontOfSize:size weight:weight];
}

/// Viền bóng đen quanh chữ để vẫn đọc được khi nền overlay trong suốt.
static void FTApplyShadow(UILabel *label) {
    label.layer.shadowColor = UIColor.blackColor.CGColor;
    label.layer.shadowOffset = CGSizeZero;
    label.layer.shadowRadius = 1.5;
    label.layer.shadowOpacity = 1.0;
}

/// Trạng thái của đồng hồ bấm giờ.
typedef NS_ENUM(NSInteger, FTTimerState) {
    FTTimerIdle = 0,    // chưa chạy (đỏ)
    FTTimerRunning,     // đang chạy (xanh lá)
    FTTimerPaused,      // tạm dừng (xanh dương)
};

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

@interface FTOverlay () <UIGestureRecognizerDelegate>
@end

@implementation FTOverlay {
    FTWindow *_window;
    UIView *_pill;
    UILabel *_fpsLabel;
    UILabel *_detailLabel;
    UILabel *_timerLabel;
    UILabel *_hintLabel;
    UIButton *_gearButton;

    UIView *_menuView;
    UIButton *_fpsChip;
    UIButton *_timerChip;
    UIButton *_detailChip;
    UILabel *_sizeLabel;
    UISlider *_sizeSlider;
    UILabel *_opacityLabel;
    UISlider *_opacitySlider;

    NSTimer *_refreshTimer;   // lấy mẫu FPS mỗi 0.5s
    NSTimer *_clockTimer;     // cập nhật số đồng hồ khi đang chạy

    BOOL _started;
    BOOL _fpsOn;
    BOOL _timerOn;
    BOOL _detail;
    BOOL _menuOpen;
    CGFloat _scale;           // kích thước overlay (kScaleMin...kScaleMax)
    CGFloat _bgOpacity;       // độ đậm của nền (0 = trong suốt, 1 = đặc)
    CGPoint _fraction;        // vị trí theo tỉ lệ màn hình (0...1), giữ nguyên khi xoay máy

    FTTimerState _timerState;
    CFTimeInterval _timerStart;
    CFTimeInterval _timerElapsed;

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

- (UILabel *)makeLabel {
    UILabel *label = [[UILabel alloc] init];
    label.textAlignment = NSTextAlignmentCenter;
    label.adjustsFontSizeToFitWidth = YES;
    label.minimumScaleFactor = 0.6;
    FTApplyShadow(label);
    return label;
}

- (UIButton *)makeChipWithTitle:(NSString *)title action:(SEL)action {
    UIButton *chip = [UIButton buttonWithType:UIButtonTypeCustom];
    [chip setTitle:title forState:UIControlStateNormal];
    chip.titleLabel.font = FTMono(11, UIFontWeightSemibold);
    chip.layer.cornerRadius = 6.0;
    chip.layer.masksToBounds = YES;
    [chip addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [_menuView addSubview:chip];
    return chip;
}

- (UILabel *)makeMenuLabel {
    UILabel *label = [[UILabel alloc] init];
    label.font = FTMono(10, UIFontWeightMedium);
    label.textColor = [UIColor colorWithWhite:1.0 alpha:0.9];
    label.textAlignment = NSTextAlignmentLeft;
    label.adjustsFontSizeToFitWidth = YES;
    label.minimumScaleFactor = 0.7;
    [_menuView addSubview:label];
    return label;
}

- (UISlider *)makeSliderWithMin:(float)min max:(float)max action:(SEL)action {
    UISlider *slider = [[UISlider alloc] init];
    slider.minimumValue = min;
    slider.maximumValue = max;
    slider.continuous = YES;
    slider.minimumTrackTintColor = [UIColor colorWithRed:0.35 green:0.65 blue:1.0 alpha:1.0];
    slider.maximumTrackTintColor = [UIColor colorWithWhite:1.0 alpha:0.25];
    [slider addTarget:self action:action forControlEvents:UIControlEventValueChanged];
    [slider addTarget:self
               action:@selector(sliderReleased)
     forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
    [_menuView addSubview:slider];
    return slider;
}

- (void)show {
    if (_window) return;

    [self loadSettings];

    CGRect frame = CGRectMake(0, 0, kWidth * _scale, MAX(kRowHeight * _scale, kGearSize));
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
    _pill.layer.cornerRadius = 8.0;
    _pill.layer.masksToBounds = YES;
    [self applyBackground];
    [controller.view addSubview:_pill];

    // FPS
    _fpsLabel = [self makeLabel];
    _fpsLabel.text = @"-- FPS";
    _fpsLabel.textColor = UIColor.lightGrayColor;
    _fpsLabel.userInteractionEnabled = YES;
    [_fpsLabel addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self
                                                                                  action:@selector(handleFPSLongPress:)]];
    [_pill addSubview:_fpsLabel];

    _detailLabel = [self makeLabel];
    _detailLabel.textColor = [UIColor colorWithWhite:1.0 alpha:0.85];
    [_pill addSubview:_detailLabel];

    // Timer
    _timerLabel = [self makeLabel];
    _timerLabel.userInteractionEnabled = YES;
    [_timerLabel addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self
                                                                              action:@selector(handleTimerTap:)]];
    [_timerLabel addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self
                                                                                    action:@selector(handleTimerLongPress:)]];
    [_pill addSubview:_timerLabel];

    // Hiện khi cả FPS và Timer đều tắt, để vẫn còn chỗ nhìn thấy nút menu.
    _hintLabel = [self makeLabel];
    _hintLabel.text = @"FPSTracer";
    _hintLabel.textColor = [UIColor colorWithWhite:1.0 alpha:0.7];
    [_pill addSubview:_hintLabel];

    // Menu cài đặt
    _menuView = [[UIView alloc] init];
    [_pill addSubview:_menuView];
    _fpsChip    = [self makeChipWithTitle:@"FPS"    action:@selector(toggleFPS)];
    _timerChip  = [self makeChipWithTitle:@"Timer"  action:@selector(toggleTimer)];
    _detailChip = [self makeChipWithTitle:@"Detail" action:@selector(toggleDetail)];
    _sizeLabel    = [self makeMenuLabel];
    _opacityLabel = [self makeMenuLabel];
    _sizeSlider    = [self makeSliderWithMin:kScaleMin max:kScaleMax action:@selector(scaleChanged:)];
    _opacitySlider = [self makeSliderWithMin:0.0f max:1.0f action:@selector(opacityChanged:)];
    _sizeSlider.value = (float)_scale;
    _opacitySlider.value = (float)_bgOpacity;
    [self updateSliderLabels];

    _gearButton = [UIButton buttonWithType:UIButtonTypeCustom];
    _gearButton.titleLabel.font = FTMono(14, UIFontWeightHeavy);
    [_gearButton setTitle:@"•••" forState:UIControlStateNormal];
    [_gearButton addTarget:self action:@selector(toggleMenu) forControlEvents:UIControlEventTouchUpInside];
    [_pill addSubview:_gearButton];

    // Kéo để di chuyển (bỏ qua khi chạm vào nút/thanh trượt, xem delegate bên dưới)
    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePan:)];
    pan.delegate = self;
    [_pill addGestureRecognizer:pan];

    [self styleChips];
    [self updateTimerLabel];

    CGSize size = [self applyLayout];
    frame.size = size;
    _window.frame = frame;
    [self applyPosition];
    _window.hidden = NO;

    [[FTMeter shared] start];

    __weak FTOverlay *weakSelf = self;
    _refreshTimer = [NSTimer timerWithTimeInterval:0.5 repeats:YES block:^(NSTimer *timer) {
        [weakSelf refresh];
    }];
    [[NSRunLoop mainRunLoop] addTimer:_refreshTimer forMode:NSRunLoopCommonModes];

    [UIDevice.currentDevice beginGeneratingDeviceOrientationNotifications];
    [NSNotificationCenter.defaultCenter addObserver:self
                                           selector:@selector(orientationChanged)
                                               name:UIDeviceOrientationDidChangeNotification
                                             object:nil];
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer shouldReceiveTouch:(UITouch *)touch {
    // Để thanh trượt và nút tự xử lý cử chỉ của chúng thay vì bị kéo cửa sổ chặn mất.
    return ![touch.view isKindOfClass:[UIControl class]];
}

#pragma mark Layout

/// Xếp lại các hàng theo trạng thái bật/tắt và kích thước, trả về kích thước cần thiết của cửa sổ.
- (CGSize)applyLayout {
    CGFloat s = _scale;
    CGFloat rowH = MAX(kRowHeight * s, kGearSize);
    CGFloat contentW = kWidth * s;
    CGFloat width = _menuOpen ? MAX(contentW, kMenuWidth) : contentW;
    BOOL anyRow = _fpsOn || _timerOn;

    _fpsLabel.font    = FTMono(17 * s, UIFontWeightBold);
    _timerLabel.font  = FTMono(17 * s, UIFontWeightBold);
    _detailLabel.font = FTMono(10 * s, UIFontWeightMedium);
    _hintLabel.font   = FTMono(12 * s, UIFontWeightSemibold);

    _fpsLabel.hidden = !_fpsOn;
    _detailLabel.hidden = !(_fpsOn && _detail);
    _timerLabel.hidden = !_timerOn;
    _hintLabel.hidden = anyRow;
    _menuView.hidden = !_menuOpen;

    // Hàng đầu tiên chừa chỗ cho nút •••.
    CGFloat inset = 8.0;
    CGFloat (^rowWidth)(CGFloat) = ^CGFloat(CGFloat top) {
        return (top == 0) ? width - 2 * inset - kGearSize : width - 2 * inset;
    };

    CGFloat y = 0;
    if (_fpsOn) {
        _fpsLabel.frame = CGRectMake(inset, y, rowWidth(y), rowH);
        y += rowH;
        if (_detail) {
            CGFloat detailH = kDetailHeight * s;
            _detailLabel.frame = CGRectMake(inset, y - 4 * s, width - 2 * inset, detailH);
            y += detailH - 4 * s;
        }
    }
    if (_timerOn) {
        _timerLabel.frame = CGRectMake(inset, y, rowWidth(y), rowH);
        y += rowH;
    }
    if (!anyRow) {
        _hintLabel.frame = CGRectMake(inset, 0, rowWidth(0), rowH);
        y = rowH;
    }

    _gearButton.frame = CGRectMake(width - kGearSize - 2, (rowH - kGearSize) / 2.0, kGearSize, kGearSize);

    if (_menuOpen) {
        _menuView.frame = CGRectMake(0, y, width, kMenuHeight);

        CGFloat chipW = (width - 2 * inset - 8) / 3.0;
        _fpsChip.frame    = CGRectMake(inset, 4, chipW, 24);
        _timerChip.frame  = CGRectMake(inset + chipW + 4, 4, chipW, 24);
        _detailChip.frame = CGRectMake(inset + 2 * (chipW + 4), 4, chipW, 24);

        CGFloat labelW = 82;
        CGFloat sliderX = inset + labelW + 4;
        CGFloat sliderW = width - sliderX - inset;
        _sizeLabel.frame     = CGRectMake(inset, 34, labelW, 24);
        _sizeSlider.frame    = CGRectMake(sliderX, 34, sliderW, 24);
        _opacityLabel.frame  = CGRectMake(inset, 64, labelW, 24);
        _opacitySlider.frame = CGRectMake(sliderX, 64, sliderW, 24);
        y += kMenuHeight;
    }
    return CGSizeMake(width, y);
}

/// Áp dụng bố cục mới, giữ nguyên vị trí hiện tại (chỉ kẹp lại trong màn hình).
- (void)relayoutAnimated:(BOOL)animated save:(BOOL)save {
    void (^update)(void) = ^{
        CGSize size = [self applyLayout];
        CGRect frame = self->_window.frame;
        frame.size = size;
        self->_window.frame = frame;
        [self moveWindowToOrigin:frame.origin];
    };
    if (animated) {
        [UIView animateWithDuration:0.2 animations:update];
    } else {
        update();
    }
    if (save) [self saveFractionFromFrame];
}

- (void)applyBackground {
    _pill.backgroundColor = [UIColor colorWithWhite:0.0 alpha:_bgOpacity];
}

- (void)updateSliderLabels {
    _sizeLabel.text = [NSString stringWithFormat:@"Size %.0f%%", _scale * 100.0];
    _opacityLabel.text = [NSString stringWithFormat:@"Opacity %.0f%%", _bgOpacity * 100.0];
}

- (void)styleChip:(UIButton *)chip on:(BOOL)on {
    chip.backgroundColor = [UIColor colorWithWhite:1.0 alpha:on ? 0.9 : 0.18];
    [chip setTitleColor:(on ? UIColor.blackColor : UIColor.whiteColor) forState:UIControlStateNormal];
}

- (void)styleChips {
    [self styleChip:_fpsChip on:_fpsOn];
    [self styleChip:_timerChip on:_timerOn];
    [self styleChip:_detailChip on:_detail];
    [_gearButton setTitleColor:(_menuOpen ? UIColor.whiteColor : [UIColor colorWithWhite:1.0 alpha:0.75])
                      forState:UIControlStateNormal];
}

#pragma mark Toggles

- (void)toggleMenu {
    _menuOpen = !_menuOpen;
    [self styleChips];
    [self relayoutAnimated:YES save:YES];
}

- (void)toggleFPS {
    _fpsOn = !_fpsOn;
    [NSUserDefaults.standardUserDefaults setBool:_fpsOn forKey:kFPSOnKey];
    [self styleChips];
    [self relayoutAnimated:YES save:YES];
}

- (void)toggleTimer {
    _timerOn = !_timerOn;
    [NSUserDefaults.standardUserDefaults setBool:_timerOn forKey:kTimerOnKey];
    [self styleChips];
    [self relayoutAnimated:YES save:YES];
}

- (void)toggleDetail {
    _detail = !_detail;
    [NSUserDefaults.standardUserDefaults setBool:_detail forKey:kDetailKey];
    [self styleChips];
    [self relayoutAnimated:YES save:YES];
}

#pragma mark Sliders

- (void)scaleChanged:(UISlider *)slider {
    _scale = slider.value;
    [self updateSliderLabels];
    [self relayoutAnimated:NO save:NO];   // chưa lưu vị trí: tránh nhảy khi cửa sổ bị kẹp vào mép màn hình
}

- (void)opacityChanged:(UISlider *)slider {
    _bgOpacity = slider.value;
    [self applyBackground];
    [self updateSliderLabels];
}

- (void)sliderReleased {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    [defaults setFloat:(float)_scale forKey:kScaleKey];
    [defaults setFloat:(float)_bgOpacity forKey:kOpacityKey];
    [self saveFractionFromFrame];
}

#pragma mark FPS

- (void)refresh {
    // Luôn lấy mẫu để số liệu luôn mới, kể cả khi hàng FPS đang ẩn.
    FTStats stats = [[FTMeter shared] sample];
    if (!_fpsOn) return;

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

- (void)handleFPSLongPress:(UILongPressGestureRecognizer *)gesture {
    if (gesture.state != UIGestureRecognizerStateBegan) return;
    [[FTMeter shared] resetLow];
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
}

#pragma mark Timer

- (void)startClock {
    if (_clockTimer) return;
    __weak FTOverlay *weakSelf = self;
    _clockTimer = [NSTimer timerWithTimeInterval:1.0 / 30.0 repeats:YES block:^(NSTimer *timer) {
        [weakSelf updateTimerLabel];
    }];
    [[NSRunLoop mainRunLoop] addTimer:_clockTimer forMode:NSRunLoopCommonModes];
}

- (void)stopClock {
    [_clockTimer invalidate];
    _clockTimer = nil;
}

- (void)updateTimerLabel {
    CFTimeInterval elapsed = (_timerState == FTTimerRunning)
        ? CACurrentMediaTime() - _timerStart
        : _timerElapsed;
    if (elapsed < 0) elapsed = 0;

    int whole = (int)floor(elapsed);
    int minutes = whole / 60;
    int seconds = whole % 60;
    int hundredths = (int)((elapsed - whole) * 100);
    _timerLabel.text = [NSString stringWithFormat:@"%02d:%02d.%02d", minutes, seconds, hundredths];

    switch (_timerState) {
        case FTTimerIdle:
            _timerLabel.textColor = [UIColor colorWithRed:1.00 green:0.27 blue:0.23 alpha:1.0];
            break;
        case FTTimerRunning:
            _timerLabel.textColor = [UIColor colorWithRed:0.30 green:0.85 blue:0.39 alpha:1.0];
            break;
        case FTTimerPaused:
            _timerLabel.textColor = [UIColor colorWithRed:0.35 green:0.65 blue:1.00 alpha:1.0];
            break;
    }
}

/// Chạm: chạy -> tạm dừng -> chạy tiếp.
- (void)handleTimerTap:(UITapGestureRecognizer *)gesture {
    if (_timerState == FTTimerRunning) {
        _timerElapsed = CACurrentMediaTime() - _timerStart;
        _timerState = FTTimerPaused;
        [self stopClock];
    } else {
        _timerStart = CACurrentMediaTime() - _timerElapsed;
        _timerState = FTTimerRunning;
        [self startClock];
    }
    [self updateTimerLabel];
}

/// Giữ lâu: đặt đồng hồ về 00:00.00.
- (void)handleTimerLongPress:(UILongPressGestureRecognizer *)gesture {
    if (gesture.state != UIGestureRecognizerStateBegan) return;
    [self stopClock];
    _timerState = FTTimerIdle;
    _timerElapsed = 0;
    [self updateTimerLabel];
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
}

#pragma mark Drag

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
    [defaults registerDefaults:@{ kFPSOnKey: @YES,
                                  kTimerOnKey: @YES,
                                  kScaleKey: @(kScaleInit),
                                  kOpacityKey: @(kOpacityInit) }];
    _fpsOn = [defaults boolForKey:kFPSOnKey];
    _timerOn = [defaults boolForKey:kTimerOnKey];
    _detail = [defaults boolForKey:kDetailKey];
    _scale = MIN(MAX([defaults floatForKey:kScaleKey], kScaleMin), kScaleMax);
    _bgOpacity = MIN(MAX([defaults floatForKey:kOpacityKey], 0.0f), 1.0f);

    NSArray *saved = [defaults arrayForKey:kPositionKey];
    if (saved.count == 2) {
        _fraction = CGPointMake([saved[0] doubleValue], [saved[1] doubleValue]);
    } else {
        _fraction = CGPointMake(0.05, 0.08);
    }
}

@end
