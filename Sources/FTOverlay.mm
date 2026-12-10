#import "FTOverlay.h"
#import "FTGameState.h"
#import "FTMeter.h"
#import "FTSettings.h"
#import "FTSettingsPanel.h"
#import "FTWidget.h"

#import <UIKit/UIKit.h>

/// Sau bao lâu thì hộp xác nhận reset tự đóng (giây).
static const NSTimeInterval kConfirmTimeout = 5.0;
/// Khoảng cách giữa hai nhịp đồng hồ lớn hơn mức này (app bị treo/nền) thì không tính vào IGT.
static const CFTimeInterval kMaxIGTStep = 0.5;

static NSString *FTFormatTime(CFTimeInterval elapsed) {
    if (elapsed < 0) elapsed = 0;
    int whole = (int)floor(elapsed);
    int minutes = whole / 60;
    int seconds = whole % 60;
    int hundredths = (int)((elapsed - whole) * 100);
    return [NSString stringWithFormat:@"%02d:%02d.%02d", minutes, seconds, hundredths];
}

/// Trạng thái (thủ công) của đồng hồ bấm giờ.
typedef NS_ENUM(NSInteger, FTTimerState) {
    FTTimerIdle = 0,    // chưa chạy (đỏ)
    FTTimerRunning,     // đang chạy (xanh lá)
    FTTimerPaused,      // người dùng đã dừng (xanh dương)
};

/// Bộ điều phối: mỗi thông số là một cửa sổ riêng (FTWidget), cộng thêm nút mở cài đặt và
/// bảng cài đặt. Lớp này giữ số liệu FPS và logic của hai đồng hồ RT / IGT.
@implementation FTOverlay {
    FTWidget *_fps;
    FTWidget *_details;
    FTWidget *_igt;
    FTWidget *_rt;
    FTWidget *_gear;
    FTSettingsPanel *_panel;

    NSTimer *_refreshTimer;   // lấy mẫu FPS mỗi 0.5s
    NSTimer *_clockTimer;     // nhịp đồng hồ khi đang chạy

    BOOL _started;
    BOOL _created;

    FTTimerState _timerState;
    CFTimeInterval _lastTick;
    CFTimeInterval _rtElapsed;    // tổng thời gian (kể cả lúc game tạm dừng)
    CFTimeInterval _igtElapsed;   // chỉ cộng khi game đang chạy
    BOOL _gamePlaying;            // kết quả lần đọc trạng thái game gần nhất

    FTWidget *_confirmWidget;     // cửa sổ đang hiện hộp hỏi reset
    NSInteger _confirmToken;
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

#pragma mark Build

- (void)show {
    if (_created) return;
    _created = YES;

    // Chuỗi mẫu dài nhất của từng cửa sổ, để chiều rộng cố định.
    _fps     = [[FTWidget alloc] initWithItem:FTItemFPS     sample:@"999 FPS (UI)"];
    _details = [[FTWidget alloc] initWithItem:FTItemDetails sample:@"99.9ms | max 99.9 | low 999"];
    _rt      = [[FTWidget alloc] initWithItem:FTItemRT      sample:@"RT  000:00.00"];
    _igt     = [[FTWidget alloc] initWithItem:FTItemIGT     sample:@"IGT 000:00.00"];
    _gear    = [[FTWidget alloc] initWithItem:FTItemGear    sample:@"•••"];

    _fps.text = @"-- FPS";
    _fps.textColor = UIColor.lightGrayColor;
    _details.text = @"-- ms";
    _details.textColor = [UIColor colorWithWhite:1.0 alpha:0.9];
    _gear.text = @"•••";
    _gear.textColor = [UIColor colorWithWhite:1.0 alpha:0.85];

    __weak FTOverlay *weakSelf = self;
    _fps.onLongPress = ^{ [weakSelf resetLowFPS]; };
    _rt.onTap  = ^{ [weakSelf timerTap]; };
    _igt.onTap = ^{ [weakSelf timerTap]; };
    _rt.onLongPress  = ^{ [weakSelf timerLongPressOnItem:FTItemRT]; };
    _igt.onLongPress = ^{ [weakSelf timerLongPressOnItem:FTItemIGT]; };
    _gear.onTap = ^{ [weakSelf toggleSettings]; };

    _panel = [[FTSettingsPanel alloc] init];
    _panel.onItemChanged = ^(FTItem item) { [weakSelf itemChanged:item]; };
    _panel.onSpeedrunChanged = ^{ [weakSelf speedrunChanged]; };

    _gamePlaying = YES;
    [self updateTimerLabels];
    [self applyVisibility];

    [[FTMeter shared] start];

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

- (FTWidget *)widgetForItem:(FTItem)item {
    switch (item) {
        case FTItemFPS:     return _fps;
        case FTItemDetails: return _details;
        case FTItemIGT:     return _igt;
        case FTItemRT:      return _rt;
        case FTItemGear:    return _gear;
        default:            return nil;
    }
}

/// IGT chỉ hiện khi bật Speedrun mode; nút cài đặt luôn hiện để không bao giờ mất đường vào cài đặt.
- (void)applyVisibility {
    FTSettings *settings = FTSettings.shared;
    _fps.shown     = [settings isVisibleForItem:FTItemFPS];
    _details.shown = [settings isVisibleForItem:FTItemDetails];
    _rt.shown      = [settings isVisibleForItem:FTItemRT];
    _igt.shown     = settings.speedrun && [settings isVisibleForItem:FTItemIGT];
    _gear.shown    = YES;
}

- (void)itemChanged:(FTItem)item {
    [[self widgetForItem:item] applyStyle];
    [self applyVisibility];
}

- (void)speedrunChanged {
    [self updateTimerLabels];
    [self applyVisibility];
}

- (void)toggleSettings {
    [_panel toggle];
}

- (void)orientationChanged {
    // Chờ animation xoay màn hình xong rồi mới đặt lại vị trí theo tỉ lệ.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        for (NSInteger i = 0; i < FTItemCount; i++) {
            [[self widgetForItem:(FTItem)i] reapplyPosition];
        }
        [self->_panel reapplyPosition];
    });
}

#pragma mark FPS

- (void)refresh {
    // Luôn lấy mẫu để số liệu luôn mới, kể cả khi cửa sổ FPS/Details đang ẩn.
    FTStats stats = [[FTMeter shared] sample];

    UIColor *color;
    if (stats.fps <= 0)       color = UIColor.lightGrayColor;
    else if (stats.fps >= 55) color = [UIColor colorWithRed:0.30 green:0.85 blue:0.39 alpha:1.0];
    else if (stats.fps >= 30) color = [UIColor colorWithRed:1.00 green:0.70 blue:0.20 alpha:1.0];
    else                      color = [UIColor colorWithRed:1.00 green:0.27 blue:0.23 alpha:1.0];

    NSString *suffix = (stats.source == FTSourceDisplayLink) ? @" (UI)" : @"";
    _fps.text = stats.fps > 0
        ? [NSString stringWithFormat:@"%.0f FPS%@", stats.fps, suffix]
        : @"-- FPS";
    _fps.textColor = color;

    _details.text = stats.fps > 0
        ? [NSString stringWithFormat:@"%.1fms | max %.1f | low %.0f",
           stats.avgFrameMs, stats.worstFrameMs, stats.lowFPS]
        : @"-- ms";
}

- (void)resetLowFPS {
    [[FTMeter shared] resetLow];
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
}

#pragma mark Timer

- (void)startClock {
    if (_clockTimer) return;
    __weak FTOverlay *weakSelf = self;
    _clockTimer = [NSTimer timerWithTimeInterval:1.0 / 30.0 repeats:YES block:^(NSTimer *timer) {
        [weakSelf clockTick];
    }];
    [[NSRunLoop mainRunLoop] addTimer:_clockTimer forMode:NSRunLoopCommonModes];
}

- (void)stopClock {
    [_clockTimer invalidate];
    _clockTimer = nil;
}

/// Cộng thời gian trôi qua kể từ nhịp trước. RT luôn cộng; IGT chỉ cộng khi game đang chạy.
- (void)clockTick {
    if (_timerState != FTTimerRunning) return;

    CFTimeInterval now = CACurrentMediaTime();
    CFTimeInterval dt = MAX(now - _lastTick, 0);
    _lastTick = now;

    _rtElapsed += dt;
    // Chỉ đọc trạng thái game khi bật Speedrun (khi đó IGT mới được hiện).
    _gamePlaying = FTSettings.shared.speedrun ? [[FTGameState shared] isPlaying] : YES;
    if (_gamePlaying && dt < kMaxIGTStep) {
        _igtElapsed += dt;
    }
    [self updateTimerLabels];
}

- (void)updateTimerLabels {
    UIColor *red    = [UIColor colorWithRed:1.00 green:0.27 blue:0.23 alpha:1.0];
    UIColor *green  = [UIColor colorWithRed:0.30 green:0.85 blue:0.39 alpha:1.0];
    UIColor *blue   = [UIColor colorWithRed:0.35 green:0.65 blue:1.00 alpha:1.0];
    UIColor *orange = [UIColor colorWithRed:1.00 green:0.70 blue:0.20 alpha:1.0];

    UIColor *rtColor;
    UIColor *igtColor;
    switch (_timerState) {
        case FTTimerIdle:
            rtColor = igtColor = red;
            break;
        case FTTimerRunning:
            rtColor = green;
            // Cam: đồng hồ đang chạy nhưng IGT tự dừng vì game đang tạm dừng/hết ván.
            igtColor = _gamePlaying ? green : orange;
            break;
        case FTTimerPaused:
            rtColor = igtColor = blue;
            break;
    }

    NSString *rtText = FTFormatTime(_rtElapsed);
    _rt.text = FTSettings.shared.speedrun ? [@"RT  " stringByAppendingString:rtText] : rtText;
    _rt.textColor = rtColor;

    // Dấu ? báo không đọc được trạng thái game: IGT lúc này chạy giống hệt RT.
    NSString *igtPrefix = [FTGameState shared].available ? @"IGT " : @"IGT?";
    _igt.text = [igtPrefix stringByAppendingString:FTFormatTime(_igtElapsed)];
    _igt.textColor = igtColor;
}

/// Chạm (trên RT hoặc IGT): chạy từ 00:00.00 hoặc chạy tiếp sau khi dừng. Đang chạy thì chạm
/// không làm gì, tránh lỡ tay dừng đồng hồ giữa ván.
- (void)timerTap {
    if (_timerState == FTTimerRunning) return;

    _lastTick = CACurrentMediaTime();
    _timerState = FTTimerRunning;
    [self startClock];
    [self updateTimerLabels];
}

/// Giữ lâu: đang chạy thì dừng thủ công (cả RT lẫn IGT); đang dừng thì hỏi có reset không.
- (void)timerLongPressOnItem:(FTItem)item {
    if (_timerState == FTTimerRunning) {
        [self clockTick];   // chốt nốt phần thời gian từ nhịp cuối đến lúc dừng
        _timerState = FTTimerPaused;
        [self stopClock];
        [self updateTimerLabels];
        [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
    } else if (_timerState == FTTimerPaused) {
        [self askResetOnWidget:[self widgetForItem:item]];
        [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
    }
}

- (void)askResetOnWidget:(FTWidget *)widget {
    if (_confirmWidget) [_confirmWidget hideConfirm];
    _confirmWidget = widget;
    NSInteger token = ++_confirmToken;

    __weak FTOverlay *weakSelf = self;
    [widget showConfirmWithTitle:@"Reset?"
                             yes:^{ [weakSelf confirmReset]; }
                              no:^{ [weakSelf cancelReset]; }];

    // Tự đóng nếu không ai trả lời, để không che mất đồng hồ.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kConfirmTimeout * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        FTOverlay *strongSelf = weakSelf;
        if (strongSelf && strongSelf->_confirmToken == token) {
            [strongSelf cancelReset];
        }
    });
}

- (void)cancelReset {
    [_confirmWidget hideConfirm];
    _confirmWidget = nil;
}

- (void)confirmReset {
    [self stopClock];
    _timerState = FTTimerIdle;
    _rtElapsed = 0;
    _igtElapsed = 0;
    _gamePlaying = YES;
    [self updateTimerLabels];
    [self cancelReset];
}

@end
