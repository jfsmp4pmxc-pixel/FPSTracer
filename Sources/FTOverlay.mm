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

/// Mỗi đồng hồ (RT, IGT) có trạng thái và thời gian riêng, dừng và reset độc lập nhau.
typedef struct {
    FTTimerState state;
    CFTimeInterval elapsed;
} FTTimer;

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

    FTTimer _rtTimer;             // tổng thời gian, chạy kể cả lúc game tạm dừng
    FTTimer _igtTimer;            // chỉ cộng khi đang trong trận
    CFTimeInterval _lastTick;
    BOOL _inMatch;                // kết quả lần đọc trạng thái game gần nhất

    FTWidget *_confirmWidget;     // cửa sổ đang hiện hộp hỏi reset
    FTItem _confirmItem;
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
    _rt.onTap  = ^{ [weakSelf timerTapOnItem:FTItemRT]; };
    _igt.onTap = ^{ [weakSelf timerTapOnItem:FTItemIGT]; };
    _rt.onLongPress  = ^{ [weakSelf timerLongPressOnItem:FTItemRT]; };
    _igt.onLongPress = ^{ [weakSelf timerLongPressOnItem:FTItemIGT]; };
    _gear.onTap = ^{ [weakSelf toggleSettings]; };

    _panel = [[FTSettingsPanel alloc] init];
    _panel.onItemChanged = ^(FTItem item) { [weakSelf itemChanged:item]; };
    _panel.onSpeedrunChanged = ^{ [weakSelf speedrunChanged]; };

    _inMatch = YES;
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

- (FTTimer *)timerForItem:(FTItem)item {
    return (item == FTItemIGT) ? &_igtTimer : &_rtTimer;
}

- (BOOL)anyTimerRunning {
    return _rtTimer.state == FTTimerRunning || _igtTimer.state == FTTimerRunning;
}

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

/// IGT chỉ tính khi đang trong trận: game không tạm dừng (timeScale > 0) và, nếu người dùng đã
/// đánh dấu scene trận đấu trong cài đặt, scene hiện tại phải nằm trong số đó (nên menu, bản đồ,
/// cửa hàng... không được tính). Không đọc được tên scene thì chỉ dựa vào timeScale.
- (BOOL)detectInMatch {
    FTGameState *game = [FTGameState shared];
    if (![game isPlaying]) return NO;

    NSArray<NSString *> *matchScenes = FTSettings.shared.matchScenes;
    if (matchScenes.count == 0) return YES;

    NSString *scene = [game sceneName];
    return scene == nil || [matchScenes containsObject:scene];
}

/// Cộng thời gian trôi qua kể từ nhịp trước cho từng đồng hồ đang chạy.
/// RT luôn cộng; IGT chỉ cộng khi đang trong trận.
- (void)clockTick {
    if (![self anyTimerRunning]) return;

    CFTimeInterval now = CACurrentMediaTime();
    CFTimeInterval dt = MAX(now - _lastTick, 0);
    _lastTick = now;

    if (_rtTimer.state == FTTimerRunning) {
        _rtTimer.elapsed += dt;
    }
    if (_igtTimer.state == FTTimerRunning) {
        // Chỉ đọc trạng thái game khi bật Speedrun (khi đó IGT mới được hiện).
        _inMatch = FTSettings.shared.speedrun ? [self detectInMatch] : YES;
        if (_inMatch && dt < kMaxIGTStep) {
            _igtTimer.elapsed += dt;
        }
    }
    [self updateTimerLabels];
}

- (UIColor *)colorForState:(FTTimerState)state {
    switch (state) {
        case FTTimerIdle:    return [UIColor colorWithRed:1.00 green:0.27 blue:0.23 alpha:1.0];
        case FTTimerRunning: return [UIColor colorWithRed:0.30 green:0.85 blue:0.39 alpha:1.0];
        case FTTimerPaused:  return [UIColor colorWithRed:0.35 green:0.65 blue:1.00 alpha:1.0];
    }
    return UIColor.whiteColor;
}

- (void)updateTimerLabels {
    NSString *rtText = FTFormatTime(_rtTimer.elapsed);
    _rt.text = FTSettings.shared.speedrun ? [@"RT  " stringByAppendingString:rtText] : rtText;
    _rt.textColor = [self colorForState:_rtTimer.state];

    // Dấu ? báo không đọc được trạng thái game: IGT lúc này chạy giống hệt RT.
    NSString *igtPrefix = [FTGameState shared].available ? @"IGT " : @"IGT?";
    _igt.text = [igtPrefix stringByAppendingString:FTFormatTime(_igtTimer.elapsed)];

    // Cam: IGT đang chạy nhưng tự dừng vì game không ở trong trận (pause, cửa hàng, menu...).
    if (_igtTimer.state == FTTimerRunning && !_inMatch) {
        _igt.textColor = [UIColor colorWithRed:1.00 green:0.70 blue:0.20 alpha:1.0];
    } else {
        _igt.textColor = [self colorForState:_igtTimer.state];
    }
}

/// Chạm vào một đồng hồ: chạy từ 00:00.00 hoặc chạy tiếp sau khi dừng, chỉ riêng đồng hồ đó.
/// Đang chạy thì chạm không làm gì, tránh lỡ tay dừng giữa ván.
- (void)timerTapOnItem:(FTItem)item {
    FTTimer *timer = [self timerForItem:item];
    if (timer->state == FTTimerRunning) return;

    BOOL clockWasRunning = [self anyTimerRunning];
    [self clockTick];   // chốt thời gian của đồng hồ còn lại trước khi đổi trạng thái
    timer->state = FTTimerRunning;
    if (!clockWasRunning) {
        _lastTick = CACurrentMediaTime();
        [self startClock];
    }
    [self updateTimerLabels];
}

/// Giữ lâu trên một đồng hồ: đang chạy thì chỉ dừng đồng hồ đó (cái còn lại vẫn chạy);
/// đang dừng thì hỏi có reset đồng hồ đó không.
- (void)timerLongPressOnItem:(FTItem)item {
    FTTimer *timer = [self timerForItem:item];

    if (timer->state == FTTimerRunning) {
        [self clockTick];   // chốt nốt phần thời gian từ nhịp cuối đến lúc dừng
        timer->state = FTTimerPaused;
        if (![self anyTimerRunning]) [self stopClock];
        [self updateTimerLabels];
        [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
    } else if (timer->state == FTTimerPaused) {
        [self askResetOnItem:item];
        [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
    }
}

- (void)askResetOnItem:(FTItem)item {
    if (_confirmWidget) [_confirmWidget hideConfirm];
    _confirmWidget = [self widgetForItem:item];
    _confirmItem = item;
    NSInteger token = ++_confirmToken;

    __weak FTOverlay *weakSelf = self;
    [_confirmWidget showConfirmWithTitle:@"Reset?"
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

/// Chỉ reset đồng hồ đang hỏi; đồng hồ kia giữ nguyên.
- (void)confirmReset {
    FTTimer *timer = [self timerForItem:_confirmItem];
    timer->state = FTTimerIdle;
    timer->elapsed = 0;
    if (![self anyTimerRunning]) [self stopClock];
    [self updateTimerLabels];
    [self cancelReset];
}

@end
