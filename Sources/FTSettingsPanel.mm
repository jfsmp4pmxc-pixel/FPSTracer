#import "FTSettingsPanel.h"
#import "FTGameState.h"
#import "FTWidget.h"

/// Thời gian không chạm vào bảng trước khi nó tự ẩn (giây).
static const NSTimeInterval kIdleHideDelay = 5.0;

static const CGFloat kPanelWidth  = 236.0;
static const CGFloat kPanelHeight = 358.0;
static const CGFloat kInset       = 12.0;

@interface FTSettingsPanel () <UIGestureRecognizerDelegate>
@end

@implementation FTSettingsPanel {
    FTWindow *_window;
    UIView *_pill;

    UISegmentedControl *_segments;
    UISwitch *_showSwitch;
    UILabel *_fontName;
    UILabel *_sizeLabel;
    UISlider *_sizeSlider;
    UILabel *_opacityLabel;
    UISlider *_opacitySlider;
    UISwitch *_speedrunSwitch;
    UILabel *_statusLabel;
    UIButton *_sceneButton;

    FTItem _current;
    NSTimer *_idleTimer;
    NSTimer *_statusTimer;
    BOOL _touching;
    BOOL _shown;

    CGPoint _dragStartTouch;
    CGPoint _dragStartOrigin;
}

- (instancetype)init {
    if ((self = [super init])) {
        _current = FTItemFPS;
        [self build];
    }
    return self;
}

- (BOOL)isShown {
    return _shown;
}

#pragma mark Build

- (UILabel *)makeLabelWithText:(NSString *)text frame:(CGRect)frame {
    UILabel *label = [[UILabel alloc] initWithFrame:frame];
    label.text = text;
    label.textColor = UIColor.whiteColor;
    label.font = [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightMedium];
    label.adjustsFontSizeToFitWidth = YES;
    label.minimumScaleFactor = 0.7;
    [_pill addSubview:label];
    return label;
}

- (UIButton *)makeButtonWithTitle:(NSString *)title frame:(CGRect)frame action:(SEL)action {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    button.frame = frame;
    [button setTitle:title forState:UIControlStateNormal];
    [button setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    button.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightBold];
    button.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.18];
    button.layer.cornerRadius = 6.0;
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [_pill addSubview:button];
    return button;
}

- (UISlider *)makeSliderWithFrame:(CGRect)frame min:(float)min max:(float)max action:(SEL)action {
    UISlider *slider = [[UISlider alloc] initWithFrame:frame];
    slider.minimumValue = min;
    slider.maximumValue = max;
    slider.continuous = YES;
    slider.minimumTrackTintColor = [UIColor colorWithRed:0.35 green:0.65 blue:1.0 alpha:1.0];
    slider.maximumTrackTintColor = [UIColor colorWithWhite:1.0 alpha:0.25];
    [slider addTarget:self action:action forControlEvents:UIControlEventValueChanged];
    [_pill addSubview:slider];
    return slider;
}

- (UISwitch *)makeSwitchAtY:(CGFloat)y action:(SEL)action {
    UISwitch *toggle = [[UISwitch alloc] init];
    CGSize size = toggle.bounds.size;
    toggle.frame = CGRectMake(kPanelWidth - kInset - size.width, y + (30 - size.height) / 2.0, size.width, size.height);
    [toggle addTarget:self action:action forControlEvents:UIControlEventValueChanged];
    [_pill addSubview:toggle];
    return toggle;
}

- (void)build {
    _window = FTCreateWindow(CGRectMake(0, 0, kPanelWidth, kPanelHeight), 1020);
    __weak FTSettingsPanel *weakSelf = self;
    _window.onTouchActivity = ^(BOOL touching) {
        [weakSelf touchActivity:touching];
    };

    _pill = [[UIView alloc] initWithFrame:_window.bounds];
    _pill.backgroundColor = [UIColor colorWithWhite:0.08 alpha:0.92];
    _pill.layer.cornerRadius = 12.0;
    _pill.layer.masksToBounds = YES;
    [_window.rootViewController.view addSubview:_pill];

    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePan:)];
    pan.delegate = self;
    [_pill addGestureRecognizer:pan];

    UILabel *title = [self makeLabelWithText:@"FPSTracer settings" frame:CGRectMake(kInset, 8, 170, 20)];
    title.font = [UIFont monospacedDigitSystemFontOfSize:13 weight:UIFontWeightBold];
    [self makeButtonWithTitle:@"✕" frame:CGRectMake(kPanelWidth - kInset - 26, 6, 26, 24) action:@selector(hide)];

    _segments = [[UISegmentedControl alloc] initWithItems:@[@"FPS", @"Details", @"IGT", @"RT"]];
    _segments.frame = CGRectMake(kInset, 36, kPanelWidth - 2 * kInset, 28);
    [_segments addTarget:self action:@selector(segmentChanged) forControlEvents:UIControlEventValueChanged];
    [_pill addSubview:_segments];

    [self makeLabelWithText:@"Show" frame:CGRectMake(kInset, 74, 120, 30)];
    _showSwitch = [self makeSwitchAtY:74 action:@selector(showChanged)];

    [self makeLabelWithText:@"Font" frame:CGRectMake(kInset, 110, 50, 30)];
    [self makeButtonWithTitle:@"◀" frame:CGRectMake(70, 110, 32, 30) action:@selector(previousFont)];
    _fontName = [self makeLabelWithText:@"" frame:CGRectMake(106, 110, 86, 30)];
    _fontName.textAlignment = NSTextAlignmentCenter;
    [self makeButtonWithTitle:@"▶" frame:CGRectMake(kPanelWidth - kInset - 32, 110, 32, 30) action:@selector(nextFont)];

    _sizeLabel = [self makeLabelWithText:@"" frame:CGRectMake(kInset, 146, 84, 30)];
    _sizeSlider = [self makeSliderWithFrame:CGRectMake(100, 146, kPanelWidth - 100 - kInset, 30)
                                        min:(float)kFTFontSizeMin max:(float)kFTFontSizeMax
                                     action:@selector(sizeChanged)];

    _opacityLabel = [self makeLabelWithText:@"" frame:CGRectMake(kInset, 182, 84, 30)];
    _opacitySlider = [self makeSliderWithFrame:CGRectMake(100, 182, kPanelWidth - 100 - kInset, 30)
                                           min:0.0f max:1.0f action:@selector(opacityChanged)];

    UIView *divider = [[UIView alloc] initWithFrame:CGRectMake(kInset, 222, kPanelWidth - 2 * kInset, 1)];
    divider.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.15];
    [_pill addSubview:divider];

    [self makeLabelWithText:@"Speedrun mode (IGT)" frame:CGRectMake(kInset, 230, 150, 30)];
    _speedrunSwitch = [self makeSwitchAtY:230 action:@selector(speedrunChanged)];

    // Trạng thái game theo thời gian thực, để biết IGT đang dựa vào tín hiệu nào.
    _statusLabel = [self makeLabelWithText:@"" frame:CGRectMake(kInset, 266, kPanelWidth - 2 * kInset, 32)];
    _statusLabel.font = [UIFont monospacedDigitSystemFontOfSize:10 weight:UIFontWeightMedium];
    _statusLabel.numberOfLines = 2;
    _statusLabel.textColor = [UIColor colorWithWhite:1.0 alpha:0.75];

    _sceneButton = [self makeButtonWithTitle:@"Mark this scene as match"
                                       frame:CGRectMake(kInset, 302, kPanelWidth - 2 * kInset, 28)
                                      action:@selector(toggleMatchScene)];
    _sceneButton.titleLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightSemibold];

    UILabel *hint = [self makeLabelWithText:@"Auto-hides after 5 s idle" frame:CGRectMake(kInset, 336, kPanelWidth - 2 * kInset, 16)];
    hint.font = [UIFont systemFontOfSize:10];
    hint.textColor = [UIColor colorWithWhite:1.0 alpha:0.5];
}

#pragma mark Show and hide

- (void)show {
    if (_shown) {
        [self restartIdleTimer];
        return;
    }
    _shown = YES;
    [self reload];

    _window.alpha = 0;
    FTPlaceWindow(_window, FTSettings.shared.panelPosition);
    _window.hidden = NO;
    [UIView animateWithDuration:0.15 animations:^{
        self->_window.alpha = 1;
    }];
    [self restartIdleTimer];
    [self startStatusTimer];
}

- (void)hide {
    if (!_shown) return;
    _shown = NO;
    _touching = NO;
    [_idleTimer invalidate];
    _idleTimer = nil;
    [_statusTimer invalidate];
    _statusTimer = nil;
    [UIView animateWithDuration:0.15 animations:^{
        self->_window.alpha = 0;
    } completion:^(BOOL finished) {
        if (!self->_shown) self->_window.hidden = YES;
    }];
}

- (void)toggle {
    if (_shown) {
        [self hide];
    } else {
        [self show];
    }
}

- (void)reapplyPosition {
    FTPlaceWindow(_window, FTSettings.shared.panelPosition);
}

#pragma mark Auto hide

- (void)touchActivity:(BOOL)touching {
    _touching = touching;
    [self restartIdleTimer];
}

- (void)restartIdleTimer {
    [_idleTimer invalidate];
    if (!_shown) return;

    __weak FTSettingsPanel *weakSelf = self;
    _idleTimer = [NSTimer timerWithTimeInterval:kIdleHideDelay repeats:NO block:^(NSTimer *timer) {
        [weakSelf idleTimerFired];
    }];
    [[NSRunLoop mainRunLoop] addTimer:_idleTimer forMode:NSRunLoopCommonModes];
}

- (void)idleTimerFired {
    // Còn ngón tay đặt yên trên bảng (ví dụ giữ thanh trượt) thì chưa tính là bỏ rảnh.
    if (_touching) {
        [self restartIdleTimer];
        return;
    }
    [self hide];
}

#pragma mark Reload

- (void)reload {
    FTSettings *settings = FTSettings.shared;
    BOOL speedrun = settings.speedrun;

    // IGT chỉ dùng được khi bật Speedrun mode.
    [_segments setEnabled:speedrun forSegmentAtIndex:FTItemIGT];
    if (!speedrun && _current == FTItemIGT) _current = FTItemRT;
    _segments.selectedSegmentIndex = _current;

    _showSwitch.on = [settings isVisibleForItem:_current];
    _fontName.text = FTSettings.fontNames[[settings fontIndexForItem:_current]];
    _sizeSlider.value = (float)[settings fontSizeForItem:_current];
    _opacitySlider.value = (float)[settings opacityForItem:_current];
    _speedrunSwitch.on = speedrun;
    [self updateValueLabels];
}

- (void)updateValueLabels {
    FTSettings *settings = FTSettings.shared;
    _sizeLabel.text = [NSString stringWithFormat:@"Size %.0f", [settings fontSizeForItem:_current]];
    _opacityLabel.text = [NSString stringWithFormat:@"Bg %.0f%%", [settings opacityForItem:_current] * 100.0];
}

- (void)notifyChanged {
    if (self.onItemChanged) self.onItemChanged(_current);
}

#pragma mark Game status

- (void)startStatusTimer {
    [_statusTimer invalidate];
    __weak FTSettingsPanel *weakSelf = self;
    _statusTimer = [NSTimer timerWithTimeInterval:0.5 repeats:YES block:^(NSTimer *timer) {
        [weakSelf refreshStatus];
    }];
    [[NSRunLoop mainRunLoop] addTimer:_statusTimer forMode:NSRunLoopCommonModes];
    [self refreshStatus];
}

/// Hiện giá trị mà IGT đang đọc, và nút đánh dấu scene hiện tại là scene trận đấu.
- (void)refreshStatus {
    FTSettings *settings = FTSettings.shared;
    FTGameState *game = [FTGameState shared];
    BOOL enabled = NO;
    NSString *buttonTitle = @"Mark this scene as match";

    if (!settings.speedrun) {
        _statusLabel.text = @"Speedrun mode is off";
    } else {
        float timeScale = [game timeScale];
        if (timeScale < 0) {
            _statusLabel.text = @"Unity runtime not found:\nIGT follows RT";
        } else {
            NSString *scene = [game sceneName];
            BOOL marked = scene && [settings isMatchScene:scene];
            NSString *verdict;
            if (settings.matchScenes.count == 0) {
                verdict = @"no scene marked: every scene counts";
            } else {
                verdict = marked ? @"marked as match" : @"not a match scene";
            }
            _statusLabel.text = [NSString stringWithFormat:@"timeScale %.1f  scene: %@\n%@",
                                 timeScale, scene ?: @"?", verdict];
            if (scene) {
                enabled = YES;
                if (marked) buttonTitle = @"Unmark this scene";
            } else {
                buttonTitle = @"Scene name unreadable";
            }
        }
    }

    [_sceneButton setTitle:buttonTitle forState:UIControlStateNormal];
    _sceneButton.enabled = enabled;
    _sceneButton.alpha = enabled ? 1.0 : 0.4;
}

- (void)toggleMatchScene {
    NSString *scene = [[FTGameState shared] sceneName];
    if (!scene) return;
    FTSettings *settings = FTSettings.shared;
    [settings setMatchScene:scene marked:![settings isMatchScene:scene]];
    [self refreshStatus];
}

#pragma mark Actions

- (void)segmentChanged {
    _current = (FTItem)_segments.selectedSegmentIndex;
    [self reload];
}

- (void)showChanged {
    [FTSettings.shared setVisible:_showSwitch.on forItem:_current];
    [self notifyChanged];
}

- (void)stepFont:(NSInteger)delta {
    NSInteger count = (NSInteger)FTSettings.fontNames.count;
    NSInteger index = ([FTSettings.shared fontIndexForItem:_current] + delta + count) % count;
    [FTSettings.shared setFontIndex:index forItem:_current];
    _fontName.text = FTSettings.fontNames[index];
    [self notifyChanged];
}

- (void)previousFont {
    [self stepFont:-1];
}

- (void)nextFont {
    [self stepFont:1];
}

- (void)sizeChanged {
    [FTSettings.shared setFontSize:_sizeSlider.value forItem:_current];
    [self updateValueLabels];
    [self notifyChanged];
}

- (void)opacityChanged {
    [FTSettings.shared setOpacity:_opacitySlider.value forItem:_current];
    [self updateValueLabels];
    [self notifyChanged];
}

- (void)speedrunChanged {
    FTSettings.shared.speedrun = _speedrunSwitch.on;
    [self reload];
    [self refreshStatus];
    if (self.onSpeedrunChanged) self.onSpeedrunChanged();
}

#pragma mark Drag

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer shouldReceiveTouch:(UITouch *)touch {
    // Chỉ kéo bảng khi chạm vào nền, không phải vào nút, công tắc hay thanh trượt.
    return ![touch.view isKindOfClass:[UIControl class]];
}

- (void)handlePan:(UIPanGestureRecognizer *)gesture {
    CGPoint local = [gesture locationInView:_window];
    CGPoint touch = [_window convertPoint:local toCoordinateSpace:_window.screen.coordinateSpace];

    switch (gesture.state) {
        case UIGestureRecognizerStateBegan:
            _dragStartTouch = touch;
            _dragStartOrigin = _window.frame.origin;
            break;
        case UIGestureRecognizerStateChanged: {
            CGRect frame = _window.frame;
            frame.origin = CGPointMake(_dragStartOrigin.x + touch.x - _dragStartTouch.x,
                                       _dragStartOrigin.y + touch.y - _dragStartTouch.y);
            _window.frame = frame;
            FTClampWindow(_window);
            break;
        }
        case UIGestureRecognizerStateEnded:
        case UIGestureRecognizerStateCancelled:
            FTSettings.shared.panelPosition = FTFractionOfWindow(_window);
            break;
        default:
            break;
    }
}

@end
