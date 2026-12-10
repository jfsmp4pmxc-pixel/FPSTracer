#import "FTWidget.h"

static const CGFloat kMargin = 4.0;

#pragma mark - Window

@implementation FTWindow

- (BOOL)canBecomeKeyWindow {
    return NO;
}

- (void)sendEvent:(UIEvent *)event {
    [super sendEvent:event];
    if (self.onTouchActivity && event.type == UIEventTypeTouches) {
        BOOL touching = NO;
        for (UITouch *touch in event.allTouches) {
            if (touch.phase != UITouchPhaseEnded && touch.phase != UITouchPhaseCancelled) {
                touching = YES;
            }
        }
        self.onTouchActivity(touching);
    }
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

FTWindow *FTCreateWindow(CGRect frame, CGFloat levelOffset) {
    FTWindow *window = nil;
    if (@available(iOS 13.0, *)) {
        UIWindowScene *scene = FTActiveScene();
        if (scene) window = [[FTWindow alloc] initWithWindowScene:scene];
    }
    if (!window) window = [[FTWindow alloc] initWithFrame:frame];

    window.frame = frame;
    window.windowLevel = UIWindowLevelAlert + levelOffset;
    window.backgroundColor = UIColor.clearColor;

    FTRootViewController *controller = [[FTRootViewController alloc] init];
    controller.view.backgroundColor = UIColor.clearColor;
    window.rootViewController = controller;
    window.hidden = YES;
    return window;
}

#pragma mark - Position helpers

static CGPoint FTClampedOrigin(UIWindow *window, CGPoint origin) {
    CGSize screen = window.screen.bounds.size;
    CGSize size = window.frame.size;
    CGFloat x = MIN(MAX(origin.x, kMargin), MAX(kMargin, screen.width - size.width - kMargin));
    CGFloat y = MIN(MAX(origin.y, kMargin), MAX(kMargin, screen.height - size.height - kMargin));
    return CGPointMake(x, y);
}

void FTClampWindow(UIWindow *window) {
    CGRect frame = window.frame;
    frame.origin = FTClampedOrigin(window, frame.origin);
    window.frame = frame;
}

void FTPlaceWindow(UIWindow *window, CGPoint fraction) {
    CGSize screen = window.screen.bounds.size;
    CGSize size = window.frame.size;
    CGPoint origin = CGPointMake(kMargin + fraction.x * (screen.width - size.width - 2 * kMargin),
                                 kMargin + fraction.y * (screen.height - size.height - 2 * kMargin));
    CGRect frame = window.frame;
    frame.origin = FTClampedOrigin(window, origin);
    window.frame = frame;
}

CGPoint FTFractionOfWindow(UIWindow *window) {
    CGSize screen = window.screen.bounds.size;
    CGRect frame = window.frame;
    CGFloat spanX = screen.width - frame.size.width - 2 * kMargin;
    CGFloat spanY = screen.height - frame.size.height - 2 * kMargin;
    CGFloat x = spanX > 1 ? (frame.origin.x - kMargin) / spanX : 0;
    CGFloat y = spanY > 1 ? (frame.origin.y - kMargin) / spanY : 0;
    return CGPointMake(MIN(MAX(x, 0), 1), MIN(MAX(y, 0), 1));
}

#pragma mark - Widget

@interface FTWidget () <UIGestureRecognizerDelegate>
@end

@implementation FTWidget {
    NSString *_sample;
    FTWindow *_window;
    UIView *_pill;
    UILabel *_label;

    UIView *_confirmView;
    UILabel *_confirmLabel;
    UIButton *_yesButton;
    UIButton *_noButton;
    void (^_yesBlock)(void);
    void (^_noBlock)(void);

    BOOL _shown;
    BOOL _confirming;
    CGPoint _dragStartTouch;
    CGPoint _dragStartOrigin;
}

- (instancetype)initWithItem:(FTItem)item sample:(NSString *)sample {
    if ((self = [super init])) {
        _item = item;
        _sample = [sample copy];

        _window = FTCreateWindow(CGRectMake(0, 0, 100, 30), item == FTItemGear ? 1010 : 1000);

        _pill = [[UIView alloc] init];
        _pill.layer.cornerRadius = 8.0;
        _pill.layer.masksToBounds = YES;
        [_window.rootViewController.view addSubview:_pill];

        _label = [[UILabel alloc] init];
        _label.textAlignment = NSTextAlignmentCenter;
        _label.adjustsFontSizeToFitWidth = YES;
        _label.minimumScaleFactor = 0.6;
        // Viền bóng đen để chữ vẫn đọc được khi nền trong suốt.
        _label.layer.shadowColor = UIColor.blackColor.CGColor;
        _label.layer.shadowOffset = CGSizeZero;
        _label.layer.shadowRadius = 1.5;
        _label.layer.shadowOpacity = 1.0;
        _label.textColor = UIColor.whiteColor;
        [_pill addSubview:_label];

        [self buildConfirmView];

        UITapGestureRecognizer *tap =
            [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleTap)];
        UILongPressGestureRecognizer *press =
            [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(handleLongPress:)];
        press.minimumPressDuration = 0.6;
        UIPanGestureRecognizer *pan =
            [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePan:)];
        pan.delegate = self;
        [_pill addGestureRecognizer:tap];
        [_pill addGestureRecognizer:press];
        [_pill addGestureRecognizer:pan];

        [self applyStyle];
        FTPlaceWindow(_window, [FTSettings.shared positionForItem:_item]);
    }
    return self;
}

- (void)buildConfirmView {
    _confirmView = [[UIView alloc] init];
    _confirmView.hidden = YES;
    [_pill addSubview:_confirmView];

    _confirmLabel = [[UILabel alloc] init];
    _confirmLabel.textColor = UIColor.whiteColor;
    _confirmLabel.textAlignment = NSTextAlignmentCenter;
    _confirmLabel.adjustsFontSizeToFitWidth = YES;
    _confirmLabel.minimumScaleFactor = 0.6;
    [_confirmView addSubview:_confirmLabel];

    _yesButton = [self makeConfirmButtonWithTitle:@"Yes"
                                            color:[UIColor colorWithRed:0.85 green:0.22 blue:0.20 alpha:1.0]
                                           action:@selector(handleYes)];
    _noButton  = [self makeConfirmButtonWithTitle:@"No"
                                            color:[UIColor colorWithWhite:1.0 alpha:0.25]
                                           action:@selector(handleNo)];
}

- (UIButton *)makeConfirmButtonWithTitle:(NSString *)title color:(UIColor *)color action:(SEL)action {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    [button setTitle:title forState:UIControlStateNormal];
    [button setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    button.titleLabel.adjustsFontSizeToFitWidth = YES;
    button.titleLabel.minimumScaleFactor = 0.6;
    button.backgroundColor = color;
    button.layer.cornerRadius = 6.0;
    button.layer.masksToBounds = YES;
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [_confirmView addSubview:button];
    return button;
}

#pragma mark Properties

- (NSString *)text {
    return _label.text ?: @"";
}

- (void)setText:(NSString *)text {
    _label.text = text;
}

- (UIColor *)textColor {
    return _label.textColor;
}

- (void)setTextColor:(UIColor *)textColor {
    _label.textColor = textColor;
}

- (BOOL)shown {
    return _shown;
}

- (void)setShown:(BOOL)shown {
    if (_shown == shown) return;
    _shown = shown;
    if (shown) FTPlaceWindow(_window, [FTSettings.shared positionForItem:_item]);
    _window.hidden = !shown;
}

- (BOOL)confirming {
    return _confirming;
}

#pragma mark Style

- (void)applyStyle {
    FTSettings *settings = FTSettings.shared;
    CGFloat fontSize = [settings fontSizeForItem:_item];
    UIFont *font = [FTSettings fontAtIndex:[settings fontIndexForItem:_item] size:fontSize];
    _label.font = font;

    // Chiều rộng cố định theo chuỗi mẫu dài nhất để số đổi không làm cửa sổ giật.
    CGSize textSize = [_sample sizeWithAttributes:@{ NSFontAttributeName: font }];
    CGFloat padX = 8.0 + fontSize * 0.15;
    CGFloat padY = 3.0 + fontSize * 0.2;
    CGFloat width = ceil(textSize.width) + 2 * padX;
    CGFloat height = ceil(textSize.height) + 2 * padY;
    if (_confirming) width = MAX(width, ceil(fontSize * 8.5));

    _pill.backgroundColor = [UIColor colorWithWhite:0.0 alpha:[settings opacityForItem:_item]];

    CGRect frame = _window.frame;
    frame.size = CGSizeMake(width, height);
    _window.frame = frame;
    FTClampWindow(_window);
    [self layoutContents];
}

- (void)layoutContents {
    CGRect bounds = _window.bounds;
    _pill.frame = bounds;
    _label.frame = CGRectInset(bounds, 2, 0);
    _confirmView.frame = bounds;

    CGFloat fontSize = [FTSettings.shared fontSizeForItem:_item];
    NSInteger fontIndex = [FTSettings.shared fontIndexForItem:_item];
    _confirmLabel.font = [FTSettings fontAtIndex:fontIndex size:fontSize * 0.8];
    _yesButton.titleLabel.font = [FTSettings fontAtIndex:fontIndex size:fontSize * 0.75];
    _noButton.titleLabel.font = [FTSettings fontAtIndex:fontIndex size:fontSize * 0.75];

    CGFloat labelWidth = bounds.size.width * 0.36;
    CGFloat buttonWidth = (bounds.size.width - labelWidth - 12) / 2.0;
    CGFloat buttonHeight = MAX(bounds.size.height - 6, 0);
    _confirmLabel.frame = CGRectMake(4, 0, labelWidth, bounds.size.height);
    _yesButton.frame = CGRectMake(labelWidth + 6, 3, buttonWidth, buttonHeight);
    _noButton.frame = CGRectMake(labelWidth + 6 + buttonWidth + 4, 3, buttonWidth, buttonHeight);
}

- (void)reapplyPosition {
    FTPlaceWindow(_window, [FTSettings.shared positionForItem:_item]);
}

#pragma mark Confirm

- (void)showConfirmWithTitle:(NSString *)title yes:(void (^)(void))yes no:(void (^)(void))no {
    _yesBlock = [yes copy];
    _noBlock = [no copy];
    _confirmLabel.text = title;
    _confirming = YES;
    _label.hidden = YES;
    _confirmView.hidden = NO;
    [self applyStyle];
}

- (void)hideConfirm {
    if (!_confirming) return;
    _confirming = NO;
    _yesBlock = nil;
    _noBlock = nil;
    _label.hidden = NO;
    _confirmView.hidden = YES;
    [self applyStyle];
}

- (void)handleYes {
    void (^block)(void) = _yesBlock;
    if (block) block();
}

- (void)handleNo {
    void (^block)(void) = _noBlock;
    if (block) block();
}

#pragma mark Gestures

- (void)handleTap {
    if (_confirming) return;
    if (self.onTap) self.onTap();
}

- (void)handleLongPress:(UILongPressGestureRecognizer *)gesture {
    if (gesture.state != UIGestureRecognizerStateBegan || _confirming) return;
    if (self.onLongPress) self.onLongPress();
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer shouldReceiveTouch:(UITouch *)touch {
    // Để nút Yes/No tự xử lý thay vì bị kéo cửa sổ chặn mất.
    return ![touch.view isKindOfClass:[UIControl class]];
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
            CGRect frame = _window.frame;
            frame.origin = CGPointMake(_dragStartOrigin.x + touch.x - _dragStartTouch.x,
                                       _dragStartOrigin.y + touch.y - _dragStartTouch.y);
            _window.frame = frame;
            FTClampWindow(_window);
            break;
        }
        case UIGestureRecognizerStateEnded:
        case UIGestureRecognizerStateCancelled:
            [FTSettings.shared setPosition:FTFractionOfWindow(_window) forItem:_item];
            break;
        default:
            break;
    }
}

@end
