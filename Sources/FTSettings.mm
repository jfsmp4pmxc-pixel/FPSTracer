#import "FTSettings.h"

static NSString *const kPrefix = @"FPSTracer.v2.";

static NSString *FTItemName(FTItem item) {
    switch (item) {
        case FTItemFPS:     return @"fps";
        case FTItemDetails: return @"details";
        case FTItemIGT:     return @"igt";
        case FTItemRT:      return @"rt";
        case FTItemGear:    return @"gear";
        default:            return @"unknown";
    }
}

static NSString *FTKey(FTItem item, NSString *prop) {
    return [NSString stringWithFormat:@"%@%@.%@", kPrefix, FTItemName(item), prop];
}

static CGFloat FTClamp(CGFloat value, CGFloat lo, CGFloat hi) {
    return MIN(MAX(value, lo), hi);
}

@implementation FTSettings {
    NSUserDefaults *_defaults;
}

+ (instancetype)shared {
    static FTSettings *settings;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ settings = [[FTSettings alloc] init]; });
    return settings;
}

- (instancetype)init {
    if ((self = [super init])) {
        _defaults = NSUserDefaults.standardUserDefaults;

        // Cỡ chữ và vị trí mặc định: xếp dọc theo cạnh trái, nút cài đặt ở góc phải.
        const CGFloat sizes[FTItemCount]  = { 17, 10, 17, 17, 14 };
        const CGFloat posX[FTItemCount]   = { 0.05, 0.05, 0.05, 0.05, 0.93 };
        const CGFloat posY[FTItemCount]   = { 0.06, 0.14, 0.30, 0.22, 0.06 };

        NSMutableDictionary *defaults = [NSMutableDictionary dictionary];
        for (NSInteger i = 0; i < FTItemCount; i++) {
            FTItem item = (FTItem)i;
            defaults[FTKey(item, @"visible")] = @(item != FTItemDetails);
            defaults[FTKey(item, @"font")]    = @0;
            defaults[FTKey(item, @"size")]    = @(sizes[i]);
            defaults[FTKey(item, @"opacity")] = @0.5;
            defaults[FTKey(item, @"pos")]     = @[@(posX[i]), @(posY[i])];
        }
        defaults[[kPrefix stringByAppendingString:@"speedrun"]] = @NO;
        defaults[[kPrefix stringByAppendingString:@"panelPos"]] = @[@0.5, @0.2];
        [_defaults registerDefaults:defaults];
    }
    return self;
}

#pragma mark Speedrun

- (BOOL)speedrun {
    return [_defaults boolForKey:[kPrefix stringByAppendingString:@"speedrun"]];
}

- (void)setSpeedrun:(BOOL)speedrun {
    [_defaults setBool:speedrun forKey:[kPrefix stringByAppendingString:@"speedrun"]];
}

#pragma mark Match scenes

- (NSArray<NSString *> *)matchScenes {
    NSArray *saved = [_defaults arrayForKey:[kPrefix stringByAppendingString:@"matchScenes"]];
    return saved ?: @[];
}

- (BOOL)isMatchScene:(NSString *)name {
    return [self.matchScenes containsObject:name];
}

- (void)setMatchScene:(NSString *)name marked:(BOOL)marked {
    NSMutableArray<NSString *> *scenes = [self.matchScenes mutableCopy];
    [scenes removeObject:name];
    if (marked) [scenes addObject:name];
    [_defaults setObject:scenes forKey:[kPrefix stringByAppendingString:@"matchScenes"]];
}

#pragma mark Per item

- (BOOL)isVisibleForItem:(FTItem)item {
    return [_defaults boolForKey:FTKey(item, @"visible")];
}

- (void)setVisible:(BOOL)visible forItem:(FTItem)item {
    [_defaults setBool:visible forKey:FTKey(item, @"visible")];
}

- (NSInteger)fontIndexForItem:(FTItem)item {
    NSInteger index = [_defaults integerForKey:FTKey(item, @"font")];
    NSInteger count = (NSInteger)FTSettings.fontNames.count;
    return (index >= 0 && index < count) ? index : 0;
}

- (void)setFontIndex:(NSInteger)index forItem:(FTItem)item {
    [_defaults setInteger:index forKey:FTKey(item, @"font")];
}

- (CGFloat)fontSizeForItem:(FTItem)item {
    return FTClamp([_defaults floatForKey:FTKey(item, @"size")], kFTFontSizeMin, kFTFontSizeMax);
}

- (void)setFontSize:(CGFloat)size forItem:(FTItem)item {
    [_defaults setFloat:(float)FTClamp(size, kFTFontSizeMin, kFTFontSizeMax) forKey:FTKey(item, @"size")];
}

- (CGFloat)opacityForItem:(FTItem)item {
    return FTClamp([_defaults floatForKey:FTKey(item, @"opacity")], 0.0, 1.0);
}

- (void)setOpacity:(CGFloat)opacity forItem:(FTItem)item {
    [_defaults setFloat:(float)FTClamp(opacity, 0.0, 1.0) forKey:FTKey(item, @"opacity")];
}

- (CGPoint)positionForItem:(FTItem)item {
    NSArray *saved = [_defaults arrayForKey:FTKey(item, @"pos")];
    if (saved.count != 2) return CGPointMake(0.05, 0.05);
    return CGPointMake(FTClamp([saved[0] doubleValue], 0, 1), FTClamp([saved[1] doubleValue], 0, 1));
}

- (void)setPosition:(CGPoint)position forItem:(FTItem)item {
    [_defaults setObject:@[@(position.x), @(position.y)] forKey:FTKey(item, @"pos")];
}

- (CGPoint)panelPosition {
    NSArray *saved = [_defaults arrayForKey:[kPrefix stringByAppendingString:@"panelPos"]];
    if (saved.count != 2) return CGPointMake(0.5, 0.2);
    return CGPointMake(FTClamp([saved[0] doubleValue], 0, 1), FTClamp([saved[1] doubleValue], 0, 1));
}

- (void)setPanelPosition:(CGPoint)position {
    [_defaults setObject:@[@(position.x), @(position.y)] forKey:[kPrefix stringByAppendingString:@"panelPos"]];
}

#pragma mark Names and fonts

+ (NSString *)titleForItem:(FTItem)item {
    switch (item) {
        case FTItemFPS:     return @"FPS";
        case FTItemDetails: return @"Details";
        case FTItemIGT:     return @"IGT";
        case FTItemRT:      return @"RT";
        default:            return @"";
    }
}

+ (NSArray<NSString *> *)fontNames {
    return @[@"System", @"SF Mono", @"Menlo", @"Courier", @"Avenir"];
}

+ (UIFont *)fontAtIndex:(NSInteger)index size:(CGFloat)size {
    UIFont *font = nil;
    switch (index) {
        case 1:
            // Font mono của hệ thống (SF Mono); iOS 12 chưa có nên dùng phương án dự phòng bên dưới.
            if (@available(iOS 13.0, *)) {
                font = [UIFont monospacedSystemFontOfSize:size weight:UIFontWeightBold];
            }
            break;
        case 2: font = [UIFont fontWithName:@"Menlo-Bold" size:size]; break;
        case 3: font = [UIFont fontWithName:@"CourierNewPS-BoldMT" size:size]; break;
        case 4: font = [UIFont fontWithName:@"AvenirNext-Bold" size:size]; break;
        default: break;
    }
    return font ?: [UIFont monospacedDigitSystemFontOfSize:size weight:UIFontWeightBold];
}

@end
